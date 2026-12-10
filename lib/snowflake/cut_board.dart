import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'detach.dart';
import 'geometry.dart';
import 'snowflake_view.dart';
import 'spiral_tree.dart';

/// Interactive folded wedge: drag a loop to cut a piece out or a line to slit
/// the paper (tool `free`). Any other tool is a stencil shape (see
/// [stencilParts]), put on the paper in a selection box like a paint
/// program's: drag it about, size it by the corner handles, stretch it by the
/// side ones, turn it by the knob above, and cut it out (see [stencilCut]) as
/// many times as you like. Pieces appended to [fallen] drop off the board.
///
/// Fills its constraints with the wedge centred in a [widthFor] × [height] box;
/// a cut can start up to [touchMargin] away from the paper.
/// Where the player left the stencil: its centre on the wedge (null for the
/// middle of the paper), its size each way, and its turn.
typedef StencilPlace = ({Offset? at, double sx, double sy, double turn});

class CutBoard extends StatefulWidget {
  const CutBoard({
    super.key,
    required this.cuts,
    required this.onCut,
    this.fallen = const [],
    this.folds = 6,
    this.height = 440,
    this.touchMargin = 48,
    this.tool = 'free',
    this.color = Colors.white,
    this.pattern = 'plain',
    this.paperOpacity = 1,
    this.hintCuts = const [],
    this.hintOpacity = 0,
    this.demo = false,
    this.shimmer = true,
    this.onTouch,
    this.stencilCut = 0,
    this.stencilReset = 0,
    this.stencilPlace,
    this.onStencilPlace,
    this.topInset = 0,
    this.bottomInset = 0,
    this.stack = false,
  });

  /// The paper is a stack of discs, each cut the same way (the spiral tree
  /// event): those under the top one show behind it (see [drawSpiralBehind]).
  final bool stack;

  final List<Cut> cuts, fallen;
  /// A cut made: one, or a stencil's several parts at once (see
  /// [stencilParts]), as one step.
  final ValueChanged<List<Cut>> onCut;
  final int folds;
  final double height, touchMargin;
  final String tool;
  final Color color;
  final String pattern;

  /// How much of the paper (with its shadow and cut outlines) shows; the
  /// dotted fold edges always do. Below 1 while an event's own wedge lies there.
  final double paperOpacity;

  /// Cuts shown over the paper as a hint (an event's flake to make again),
  /// at [hintOpacity]: not cut, just marked.
  final List<Cut> hintCuts;
  final double hintOpacity;

  /// Shows how to cut, until the player first touches the board: every
  /// [_demoEvery] a phantom stroke draws across the wedge and fades away like
  /// a cut that missed the paper.
  final bool demo;

  /// Glitter and hologram paper shimmer (false pauses it, as when hidden).
  final bool shimmer;

  /// Called when a finger comes down on the board.
  final VoidCallback? onTouch;

  /// Bump to cut the stencil out where it stands (the button for it lives
  /// outside the board).
  final int stencilCut;

  /// Bumped to put the stencil back in the middle, at its first size and turn.
  final int stencilReset;

  /// Where the stencil starts, as last left (see [onStencilPlace]); null for
  /// the middle of the paper at its first size and turn.
  final StencilPlace? stencilPlace;

  /// Told where the stencil is whenever the player lets go of it, or it is
  /// set back: kept by the parent so the board can start from it again.
  final ValueChanged<StencilPlace>? onStencilPlace;

  /// Room at the top and foot taken by controls laid over the board: the
  /// wedge (as drawn: arc to apex) centres in the space between them, while
  /// the board itself, and its clip, runs on underneath.
  final double topInset, bottomInset;

  static double widthFor(double height, int folds) =>
      math.max(2 * math.sin(wedgeHalfAngle(folds)) * height * 0.94 + 40, 160).ceilToDouble();

  @override
  State<CutBoard> createState() => _CutBoardState();
}

/// A scissors stroke in progress.
class _Live {
  const _Live(this.pts);
  final Cut pts;
}

/// What a finger is doing to the stencil.
enum _StencilDrag { move, handle, rotate }

/// Pieces falling off, drawn as the paper was when they let go.
class _Drop {
  _Drop(this.pieces, this.cuts, this.anim);
  final List<Cut> pieces, cuts;
  final AnimationController anim;
}

/// A cut that missed the paper: its outline fades away and nothing is cut.
class _Miss {
  _Miss(this.cut, this.anim);
  final Cut cut;
  final AnimationController anim;
}

class _CutBoardState extends State<CutBoard> with TickerProviderStateMixin {
  _Live? _live;
  final _drops = <_Drop>[];
  final _misses = <_Miss>[];

  // ---- Demo stroke ----------------------------------------------------------

  /// One loop of the demo: a stroke draws from [_demoFrom] to [_demoTo]
  /// seconds in, quick at first and easing off, then fades out, the rest of
  /// the loop quiet. Each loop takes the next of [_demoPaths].
  late final AnimationController _demo = AnimationController(vsync: this, duration: _demoEvery)..addListener(_demoTick);
  static const _demoEvery = Duration(seconds: 5);
  // The first stroke 2 s after the board opens, then one every loop.
  static const _demoFrom = 2.0, _demoTo = 2.2;

  /// The stroke drawn so far; null when none is showing.
  _Live? _demoLive;
  double _demoLast = 0;
  int _demoIndex = 0;

  /// Phantom strokes, each a curve from a past c to b (wedge units, for the
  /// six-fold wedge, starting and ending off the paper): a rise across from
  /// the left, a fall across from the right, a notch in from the right fold,
  /// and a sweep across the top.
  static final List<Cut> _demoPaths = [
    for (final (a, c, b) in const [
      (Offset(-.21, -.35), Offset(-.0625, -.478), Offset(.275, -.574)),
      (Offset(.24, -.42), Offset(.05, -.55), Offset(-.3, -.66)),
      (Offset(.3, -.72), Offset(-.14, -.84), Offset(.3, -.98)),
      (Offset(-.33, -.92), Offset(0, -.7), Offset(.33, -.9)),
    ])
      [for (var i = 0; i <= 24; i++) Offset.lerp(Offset.lerp(a, c, i / 24)!, Offset.lerp(c, b, i / 24)!, i / 24)!],
  ];

  Cut get _demoPath => _demoPaths[_demoIndex % _demoPaths.length];

  void _demoTick() {
    final t = _demo.value * _demoEvery.inMilliseconds / 1000;
    if (t < _demoLast) {
      // A new loop, with the next stroke.
      _demoLast = 0;
      _demoIndex++;
    }
    if (t >= _demoFrom && t < _demoTo) {
      final p = Curves.easeOutCubic.transform((t - _demoFrom) / (_demoTo - _demoFrom));
      final n = (_demoPath.length * p).ceil().clamp(2, _demoPath.length);
      setState(() => _demoLive = _Live(_demoPath.sublist(0, n)));
    } else if (_demoLast < _demoTo && t >= _demoTo) {
      setState(() => _demoLive = null);
      _fadeOut(slit(_demoPath));
    }
    _demoLast = t;
  }

  /// Seconds the paper has shimmered for: glitter's glints twinkling, a
  /// hologram's sheen drifting. Only what shimmers repaints as it ticks (see
  /// [_GlintsPainter], [_BoardPainter.sheen]), nothing rebuilt.
  late final _twinkle = createTicker((elapsed) => _twinkleAt.value = elapsed.inMicroseconds / 1e6);
  final _twinkleAt = ValueNotifier<double>(0);

  void _syncTwinkle() {
    final on = widget.shimmer && shimmers(widget.pattern);
    if (on && !_twinkle.isActive) _twinkle.start();
    if (!on && _twinkle.isActive) _twinkle.stop();
  }

  void _syncDemo() {
    if (widget.demo && !_demo.isAnimating) {
      _demoLast = 0;
      _demo.repeat();
    } else if (!widget.demo && _demo.isAnimating) {
      _demo.stop();
      _demoLive = null;
    }
  }

  @override
  void initState() {
    super.initState();
    final p = widget.stencilPlace;
    if (p != null) {
      _stencilAt = p.at;
      _sx = p.sx;
      _sy = p.sy;
      _stencilTurn = p.turn;
    }
    _syncDemo();
    _syncTwinkle();
  }

  @override
  void didUpdateWidget(CutBoard old) {
    super.didUpdateWidget(old);
    _syncDemo();
    _syncTwinkle();
    // A new shape (or a reshaped wedge) starts again in the middle of the
    // paper, at its first size and turn.
    if (old.tool != widget.tool || old.folds != widget.folds || old.stencilReset != widget.stencilReset) {
      _stencilAt = null;
      _sx = _sy = _stencilR0;
      _stencilTurn = 0;
      _reportStencil();
    }
    if (old.stencilCut != widget.stencilCut) {
      // After this frame: cutting reports back to the parent, which is building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cutStencil();
      });
    }
    final f = widget.fallen, o = old.fallen;
    if (f.length <= o.length || (o.isNotEmpty && !identical(f[o.length - 1], o.last))) return;
    final anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    final drop = _Drop(f.sublist(o.length), [...widget.cuts, ...o], anim);
    _drops.add(drop);
    anim
      ..addListener(() => setState(() {}))
      ..forward().whenComplete(() {
        if (mounted) setState(() => _drops.remove(drop));
        anim.dispose();
      });
  }

  @override
  void dispose() {
    _demo.dispose();
    _twinkle.dispose();
    _twinkleAt.dispose();
    _press.dispose();
    for (final d in _drops) {
      d.anim.dispose();
    }
    for (final m in _misses) {
      m.anim.dispose();
    }
    super.dispose();
  }

  /// Top-left of the [CutBoard.widthFor] × height box, set on layout.
  Offset _origin = Offset.zero;

  /// Pinch zoom: the unzoomed board maps to the view as `p · _zoom + _pan`.
  double _zoom = 1;
  Offset _pan = Offset.zero;
  static const _maxZoom = 4.0;

  /// Fingers on the board, by pointer id.
  final _pointers = <int, Offset>{};

  /// A second finger turned the touch into a pinch; no cutting until every
  /// finger is lifted.
  bool _pinching = false;
  ({double dist, Offset mid, double zoom, Offset pan})? _pinchFrom;

  double get _s => widget.height * 0.94 * _zoom;
  double get _width => CutBoard.widthFor(widget.height, widget.folds);
  Offset get _apex => (_origin + Offset(_width / 2, widget.height - 8)) * _zoom + _pan;

  /// Where a cut may start: the paper's bounds plus [CutBoard.touchMargin].
  Rect get _touchZone {
    final w = _s * math.sin(wedgeHalfAngle(widget.folds));
    return Rect.fromLTRB(_apex.dx - w, _apex.dy - _s, _apex.dx + w, _apex.dy).inflate(widget.touchMargin);
  }

  Offset _toUnit(Offset local) => (local - _apex) / _s;

  // ---- Stencil ------------------------------------------------------------

  bool get _stencilTool => widget.tool != 'free';

  /// Stencil centre in wedge units; null = not placed yet.
  Offset? _stencilAt;
  static const _stencilR0 = 0.12;

  /// The stencil's size across and up: its unit shape scaled by these.
  double _sx = _stencilR0, _sy = _stencilR0;
  static const _maxScale = 0.4;

  /// The smallest the stencil goes, either way: the circle half as small
  /// again as the rest.
  double get _minScale => widget.tool == 'circle' ? 0.013 : 0.03;

  /// Stencil rotation, radians clockwise.
  double _stencilTurn = 0;

  /// Selection box: px between the shape and the box, and from the box's top
  /// to the rotate knob.
  static const _boxPad = 6.0, _knobGap = 34.0;

  /// The tool's shape at radius 1 about the origin, and its bounds: kept for
  /// the tool they were made for, as the box asks for them many times a frame.
  String? _unitTool;
  List<Cut> _unitShapeKept = const [];
  Rect _unitBoxKept = Rect.zero;
  void _syncUnit() {
    if (_unitTool == widget.tool) return;
    _unitTool = widget.tool;
    _unitShapeKept = stencilParts(widget.tool, 0, 0, 1);
    _unitBoxKept = _unitShapeKept.map((c) => cutPath(c, 1).getBounds()).reduce((a, b) => a.expandToInclude(b));
  }

  List<Cut> get _unitShape {
    _syncUnit();
    return _unitShapeKept;
  }

  Rect get _unitBox {
    _syncUnit();
    return _unitBoxKept;
  }

  /// The selection box in the stencil's own (unturned) frame, wedge units.
  Rect get _box {
    final b = _unitBox;
    return Rect.fromLTRB(b.left * _sx, b.top * _sy, b.right * _sx, b.bottom * _sy).inflate(_boxPad / _s);
  }

  /// Where the stencil starts: the middle of the paper, the wedge's centroid
  /// (2·sin h / 3h of the radius up from the apex, for half-angle h).
  Offset get _stencilCentre {
    final h = wedgeHalfAngle(widget.folds);
    return _stencilAt ??= Offset(0, -2 * math.sin(h) / (3 * h));
  }

  /// From the stencil's own frame to the wedge's, and back.
  Offset _fromStencil(Offset q) {
    final c = _stencilCentre, cos = math.cos(_stencilTurn), sin = math.sin(_stencilTurn);
    return c + Offset(q.dx * cos - q.dy * sin, q.dx * sin + q.dy * cos);
  }

  Offset _toStencil(Offset p) {
    final d = p - _stencilCentre, cos = math.cos(_stencilTurn), sin = math.sin(_stencilTurn);
    return Offset(d.dx * cos + d.dy * sin, -d.dx * sin + d.dy * cos);
  }

  List<Cut> get _stencil => [
        for (final part in _unitShape) [for (final q in part) _fromStencil(Offset(q.dx * _sx, q.dy * _sy))],
      ];

  /// The box's handles in its own frame, clockwise from the top-left corner:
  /// corners at even indices, side middles at odd ones.
  List<Offset> get _handles {
    final b = _box;
    return [b.topLeft, b.topCenter, b.topRight, b.centerRight, b.bottomRight, b.bottomCenter, b.bottomLeft, b.centerLeft];
  }

  /// The rotate knob, above the middle of the box's top.
  Offset get _knob => _box.topCenter - Offset(0, _knobGap / _s);

  _StencilDrag? _drag;
  int _dragHandle = 0;
  Offset _dragLast = Offset.zero;

  /// Resizes by handle [h] to follow the finger at [p]: a side handle moves
  /// its side (and the opposite one, keeping the centre), a corner scales both
  /// ways at once.
  void _resizeTo(int h, Offset p) {
    final q = _toStencil(p), b = _unitBox, pad = _boxPad / _s;
    double clamp(double v) => v.clamp(_minScale, _maxScale);
    switch (h) {
      case 1:
        _sy = clamp((q.dy + pad) / b.top);
      case 5:
        _sy = clamp((q.dy - pad) / b.bottom);
      case 3:
        _sx = clamp((q.dx - pad) / b.right);
      case 7:
        _sx = clamp((q.dx + pad) / b.left);
      default:
        // Along the corner's own diagonal, so the shape keeps its proportions.
        final corner = Offset(h == 0 || h == 6 ? b.left * _sx : b.right * _sx, h <= 2 ? b.top * _sy : b.bottom * _sy);
        final t = (q.dx * corner.dx + q.dy * corner.dy) / corner.distanceSquared;
        final lo = math.max(_minScale / _sx, _minScale / _sy), hi = math.min(_maxScale / _sx, _maxScale / _sy);
        final k = t.clamp(lo, hi);
        _sx *= k;
        _sy *= k;
    }
  }

  /// The stencil pressing into the paper as it is applied: 0 at rest, dipping
  /// to 1 mid-way and back.
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))..addListener(() => setState(() {}));
  static const _pressDepth = 0.1;

  void _cutStencil() {
    _press.forward(from: 0);
    // Each part that cuts any paper, as one step; those that cut none fade.
    final kept = <Cut>[];
    for (final cut in _stencil) {
      if (cutsPaper(cut, [...widget.cuts, ...widget.fallen, ...kept], widget.folds)) {
        kept.add(cut);
      } else {
        _fadeOut(cut);
      }
    }
    if (kept.isNotEmpty) widget.onCut(kept);
  }

  void _down(PointerDownEvent e) {
    widget.onTouch?.call();
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length >= 2) {
      // Whatever the first finger started is dropped, not cut.
      setState(() {
        _live = null;
        _drag = null;
      });
      _pinching = true;
      _startPinch();
      return;
    }
    if (_pinching) return;
    final p = _toUnit(e.localPosition);
    if (_stencilTool) {
      // The knob turns and the handles resize; a touch anywhere else drags the
      // stencil along, so even a small one need not be hit exactly.
      double away(Offset q) => (e.localPosition - (_apex + _fromStencil(q) * _s)).distance;
      final handles = _handles;
      var nearest = 0;
      for (var i = 1; i < handles.length; i++) {
        if (away(handles[i]) < away(handles[nearest])) nearest = i;
      }
      if (away(_knob) < 26) {
        setState(() => _drag = _StencilDrag.rotate);
      } else if (away(handles[nearest]) < 22) {
        _drag = _StencilDrag.handle;
        _dragHandle = nearest;
      } else {
        _drag = _StencilDrag.move;
      }
      _dragLast = p;
      return;
    }
    if (!_touchZone.contains(e.localPosition)) return;
    setState(() => _live = _Live([p]));
  }

  void _move(PointerMoveEvent e) {
    if (_pointers.containsKey(e.pointer)) _pointers[e.pointer] = e.localPosition;
    if (_pinching) {
      if (_pointers.length >= 2) _pinchTo();
      return;
    }
    final p = _toUnit(e.localPosition);
    switch (_drag) {
      case _StencilDrag.move:
        setState(() => _stencilAt = _stencilCentre + (p - _dragLast));
        _dragLast = p;
        return;
      case _StencilDrag.handle:
        setState(() => _resizeTo(_dragHandle, p));
        return;
      case _StencilDrag.rotate:
        // Turns by the angle the finger swept round the centre.
        final a = p - _stencilCentre, b = _dragLast - _stencilCentre;
        setState(() => _stencilTurn += math.atan2(a.dy, a.dx) - math.atan2(b.dy, b.dx));
        _dragLast = p;
        return;
      case null:
    }
    final d = _live;
    if (d == null) return;
    if ((p - d.pts.last).distance > cutPointStep / _zoom) setState(() => _live = _Live([...d.pts, p]));
  }

  void _reportStencil() => widget.onStencilPlace?.call((at: _stencilAt, sx: _sx, sy: _sy, turn: _stencilTurn));

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pinching) {
      if (_pointers.isEmpty) {
        _pinching = false;
      } else if (_pointers.length >= 2) {
        _startPinch();
      }
      return;
    }
    if (_drag != null) _reportStencil();
    _drag = null;
    final d = _live;
    // Also hides the degrees shown while turning.
    setState(() => _live = null);
    if (d == null || d.pts.length <= cutMinPoints) return;
    final cut = isLoop(d.pts, maxGap: loopMaxGap / _zoom) ? d.pts : slit(d.pts, overshoot: slitOvershoot / _zoom);
    if (cutsPaper(cut, [...widget.cuts, ...widget.fallen], widget.folds)) {
      widget.onCut([cut]);
    } else {
      _fadeOut(cut);
    }
  }

  (Offset, Offset) get _twoFingers {
    final it = _pointers.values.iterator..moveNext();
    final a = it.current;
    it.moveNext();
    return (a, it.current);
  }

  void _startPinch() {
    final (a, b) = _twoFingers;
    _pinchFrom = (dist: math.max((a - b).distance, 1.0), mid: (a + b) / 2, zoom: _zoom, pan: _pan);
  }

  /// Scales by how far the fingers spread and keeps the point that was under
  /// their midpoint under it, so two fingers also drag the board around.
  void _pinchTo() {
    final from = _pinchFrom;
    if (from == null) return;
    final (a, b) = _twoFingers;
    final zoom = (from.zoom * (a - b).distance / from.dist).clamp(1.0, _maxZoom);
    final anchor = (from.mid - from.pan) / from.zoom;
    setState(() {
      _zoom = zoom;
      _pan = zoom == 1 ? Offset.zero : (a + b) / 2 - anchor * zoom;
    });
  }

  void _fadeOut(Cut cut) {
    final anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    final miss = _Miss(cut, anim);
    _misses.add(miss);
    anim
      ..addListener(() => setState(() {}))
      ..forward().whenComplete(() {
        if (mounted) setState(() => _misses.remove(miss));
        anim.dispose();
      });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      // The drawn wedge spans 0.06·h − 8 … h − 8 of its box; centre that span.
      final mid = (widget.topInset + c.maxHeight - widget.bottomInset) / 2;
      _origin = Offset((c.maxWidth - _width) / 2, mid - 0.53 * widget.height + 8);
      // A hologram's sheen is in its paper itself: that layer drawn again as
      // it drifts.
      final sheen = widget.pattern == 'holo' && widget.shimmer ? _twinkleAt : null;
      _BoardPainter painter(_BoardLayer layer) => _BoardPainter(
            layer: layer,
            sheen: layer == _BoardLayer.paper ? sheen : null,
            sheenAt: _twinkleAt.value,
            cuts: widget.cuts,
            fallen: widget.fallen,
            drops: [for (final d in _drops) (d.pieces, d.cuts, d.anim.value)],
            misses: [for (final m in _misses) (m.cut, m.anim.value)],
            live: _live ?? _demoLive,
            stencil: _stencilTool
                ? (
                    shape: _stencil,
                    box: [for (final q in [_box.topLeft, _box.topRight, _box.bottomRight, _box.bottomLeft]) _fromStencil(q)],
                    handles: [for (final q in _handles) _fromStencil(q)],
                    knob: _fromStencil(_knob),
                    knobBase: _fromStencil(_box.topCenter),
                    turn: _stencilTurn,
                    turning: _drag == _StencilDrag.rotate,
                    centre: _stencilCentre,
                    press: math.sin(_press.value * math.pi),
                  )
                : null,
            half: wedgeHalfAngle(widget.folds),
            folds: widget.folds,
            s: _s,
            apex: _apex,
            color: widget.color,
            pattern: widget.pattern,
            paperOpacity: widget.paperOpacity,
            hint: widget.hintOpacity > 0 ? (cuts: widget.hintCuts, opacity: widget.hintOpacity) : null,
            stack: widget.stack,
            dpr: MediaQuery.devicePixelRatioOf(context),
          );
      final board = Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        // A zoomed-in wedge stays inside the board.
        child: ClipRect(
          child: Stack(children: [
            // The paper, apart: drawn again only when it changes, not as
            // its glints twinkle or a cut is drawn over it.
            RepaintBoundary(child: CustomPaint(size: c.biggest, painter: painter(_BoardLayer.paper))),
            if (sheetGlints(widget.pattern) && widget.shimmer)
              CustomPaint(
                size: c.biggest,
                painter: _GlintsPainter(
                  cuts: widget.cuts,
                  fallen: widget.fallen,
                  half: wedgeHalfAngle(widget.folds),
                  folds: widget.folds,
                  s: _s,
                  apex: _apex,
                  color: widget.color,
                  pattern: widget.pattern,
                  paperOpacity: widget.paperOpacity,
                  time: _twinkleAt,
                ),
              ),
            CustomPaint(size: c.biggest, painter: painter(_BoardLayer.marks)),
          ]),
        ),
      );
      return board;
    });
  }
}

/// The board's layers, bottom up, but for the glints between them (see
/// [_GlintsPainter]): the paper, and what is marked over it (the cuts'
/// outlines, a hint, the stencil, the cut being drawn, pieces falling).
enum _BoardLayer { paper, marks }

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.layer,
    required this.sheen,
    required this.sheenAt,
    required this.cuts,
    required this.fallen,
    required this.drops,
    required this.misses,
    required this.live,
    required this.stencil,
    required this.half,
    required this.folds,
    required this.s,
    required this.apex,
    required this.color,
    required this.pattern,
    required this.paperOpacity,
    required this.hint,
    required this.dpr,
    this.stack = false,
  }) : super(repaint: sheen);

  /// See [CutBoard.stack].
  final bool stack;

  final _BoardLayer layer;

  /// A hologram's sheen's time, its paper drawn again as it drifts; null if
  /// the paper doesn't drift (or this isn't the paper's layer).
  final ValueListenable<double>? sheen;

  /// The sheen's time as the board was built, for the pieces falling.
  final double sheenAt;

  final List<Cut> cuts, fallen;
  final List<(List<Cut> pieces, List<Cut> cuts, double t)> drops;
  final List<(Cut cut, double t)> misses;
  final _Live? live;

  /// The stencil's outline with its selection box (corners), the box's
  /// handles, the rotate knob and where its stalk meets the box, and how far
  /// it is turned (shown while [turning]), while a stencil tool is on.
  final ({List<Cut> shape, List<Offset> box, List<Offset> handles, Offset knob, Offset knobBase, double turn, bool turning, Offset centre, double press})? stencil;
  final double half, s;
  final int folds;
  final Offset apex;
  final Color color;
  final String pattern;
  final double paperOpacity;

  final ({List<Cut> cuts, double opacity})? hint;

  /// The screen's pixels to the logical pixel: the paper's pattern drawn in
  /// them, crisp (see [makePaperFill]).
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(apex.dx, apex.dy);

    final fill = makePaperFill(color, pattern, s, dpr: dpr);
    if (layer == _BoardLayer.paper) {
      _paintPaper(canvas, fill);
      canvas.restore();
      return;
    }
    _paintMarks(canvas, fill);
    canvas.restore();
  }

  /// The paper, as the board shows it.
  void _paintPaper(Canvas canvas, Paint fill) {
    if (paperOpacity > 0) {
      final fading = paperOpacity < 1;
      if (fading) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, paperOpacity));
      // Soft shadow wedge underneath (shows through the holes too).
      final shadow = Path()
        ..moveTo(0, 6)
        ..arcTo(Rect.fromCircle(center: const Offset(0, 6), radius: s), -math.pi / 2 - half, 2 * half, false)
        ..close();
      canvas.drawPath(shadow, Paint()..color = const Color(0x292E4A94));

      // Glass: its thickness (the wedge again in its colour darkened, a little
      // down as its shadow falls) and over it the wedge, both solid, laid down
      // together as see-through as the glass is: the solid glass hides the
      // thickness under it. Its glints go on after, over it, not see-through.
      final glass = isGlass(pattern);
      if (glass) {
        canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, glassOpacity(color)));
        canvas.save();
        canvas.translate(0, s * glassDepth);
        drawWedge(canvas, s, [...cuts, ...fallen], half, Paint()..color = glassShade(color));
        canvas.restore();
      }
      // The folded paper shows its top layer (see [foldedTop]), so the flake
      // opens from just what the board showed.
      // A stack's lower layers, behind the top one.
      if (stack) {
        drawSpiralBehind(canvas, s, C.snow100, () => drawWedge(canvas, s, [...cuts, ...fallen], half, fill, pattern: pattern, sheen: false, pos: foldedTop(folds), folds: folds, icing: color, dpr: dpr));
      }
      drawWedge(canvas, s, [...cuts, ...fallen], half, glass ? (Paint()..color = glassTint(color)) : fill, pattern: pattern, sheen: !glass, sheenTime: sheen?.value ?? 0, pos: foldedTop(folds), folds: folds, icing: color, dpr: dpr);
      if (glass) {
        canvas.restore();
        // Under glass, a string of lights: not see-through with it.
        if (pattern == 'lights') drawWedge(canvas, s, [...cuts, ...fallen], half, makePaperFill(color, lightsLayer, s, dpr: dpr), pos: foldedTop(folds), folds: folds);
        // Nothing but the glints, kept to the wedge and out of its holes.
        drawWedge(canvas, s, [...cuts, ...fallen], half, Paint()..color = const Color(0x00000000), pattern: pattern, pos: foldedTop(folds), folds: folds);
      }
      if (fading) canvas.restore();
    }
  }

  /// What is marked over the paper.
  void _paintMarks(Canvas canvas, Paint fill) {
    // Dashed outlines of removed pieces.
    if (paperOpacity > 0) {
      final ghost = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x73E0405E);
      // All halos first, so one cut's halo never covers another's line.
      for (final c in cuts) {
        drawDashed(canvas, _outline(c), _halo(ghost), 6, 6);
      }
      for (final c in cuts) {
        drawDashed(canvas, _outline(c), ghost, 6, 6);
      }
    }

    // A hint: the cuts to make, tinted and outlined, kept to the wedge.
    final hint = this.hint;
    if (hint != null) {
      canvas.save();
      canvas.clipPath(Path()
        ..moveTo(0, 0)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: s), -math.pi / 2 - half, 2 * half, false)
        ..close());
      final a = hint.opacity;
      final tint = Paint()..color = C.berry600.withValues(alpha: .22 * a);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = C.berry600.withValues(alpha: a);
      for (final c in hint.cuts) {
        canvas.drawPath(cutPath(c, s), tint);
      }
      for (final c in hint.cuts) {
        drawDashed(canvas, cutOutline(c, s), _halo(line, alpha: a), 7, 5);
        drawDashed(canvas, cutOutline(c, s), line, 7, 5);
      }
      canvas.restore();
    }

    // Cuts that missed the paper: shown, then faded out.
    for (final (c, t) in misses) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = C.berry600.withValues(alpha: 1 - t);
      drawDashed(canvas, _outline(c), _halo(paint, alpha: 1 - t), 8, 6);
      drawDashed(canvas, _outline(c), paint, 8, 6);
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = C.berry600;

    final st = stencil;
    if (st != null) {
      // Pressed in about its centre as it is applied.
      canvas.save();
      canvas.translate(st.centre.dx * s, st.centre.dy * s);
      final k = 1 - _CutBoardState._pressDepth * st.press;
      canvas.scale(k);
      canvas.translate(-st.centre.dx * s, -st.centre.dy * s);
      for (final part in st.shape) {
        canvas.drawPath(cutPath(part, s), Paint()..color = const Color(0x2EE0405E));
        final outline = cutOutline(part, s);
        drawDashed(canvas, outline, _halo(stroke), 8, 6);
        drawDashed(canvas, outline, stroke, 8, 6);
      }
      _paintSelection(canvas, st.box, st.handles, st.knob, st.knobBase, st.turn);
      if (st.turning) _paintDegrees(canvas, st.knob * s, st.turn);
      canvas.restore();
    }

    final l = live;
    if (l != null && l.pts.length > 1) {
      final path = cutPath(l.pts, s, close: false);
      canvas.drawPath(path, _halo(stroke));
      canvas.drawPath(path, stroke);
      canvas.drawCircle(l.pts.first * s, 8, Paint()..color = Colors.white);
      canvas.drawCircle(l.pts.first * s, 6, Paint()..color = C.berry600);
    }

    // Loose pieces fall away, tumbling outwards and fading.
    for (final (pieces, dropCuts, t) in drops) {
      for (final piece in pieces) {
        final path = cutPath(piece, s);
        final c = path.getBounds().center;
        final side = c.dx < 0 ? -1.0 : 1.0;
        canvas.save();
        canvas.translate(c.dx + side * 40 * t, c.dy + 520 * t * t);
        canvas.rotate(side * 0.9 * t);
        canvas.translate(-c.dx, -c.dy);
        canvas.clipPath(path);
        canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t * t));
        // As the board draws its paper (the top layer, see there).
        drawWedge(canvas, s, dropCuts, half, fill, pattern: pattern, sheenTime: sheenAt, pos: foldedTop(folds), folds: folds, icing: color, dpr: dpr);
        canvas.restore();
        canvas.restore();
      }
    }
  }

  /// The paint-program selection round the stencil: a thin box, square
  /// handles on its corners and side middles, and the rotate knob on a stalk
  /// above it. Points are in wedge units.
  void _paintSelection(Canvas canvas, List<Offset> box, List<Offset> handles, Offset knob, Offset knobBase, double turn) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = C.night800;
    final outline = Path()..addPolygon([for (final p in box) p * s], true);
    canvas.drawPath(outline, _halo(line));
    canvas.drawPath(outline, line);

    // Stalk up to the knob.
    canvas.drawLine(knobBase * s, knob * s, _halo(line));
    canvas.drawLine(knobBase * s, knob * s, line);

    final fill = Paint()..color = Colors.white;
    for (final h in handles) {
      canvas.save();
      canvas.translate(h.dx * s, h.dy * s);
      canvas.rotate(turn);
      final r = Rect.fromCenter(center: Offset.zero, width: 9, height: 9);
      canvas.drawRect(r, fill);
      canvas.drawRect(r, line);
      canvas.restore();
    }

    // The knob in berry on a white halo, like the cut marks.
    final k = knob * s;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = C.berry600;
    canvas.drawCircle(k, 15, fill);
    canvas.drawCircle(k, 15, _halo(ring));
    canvas.drawCircle(k, 15, ring);
    final glyph = _knobGlyph;
    glyph.paint(canvas, k - Offset(glyph.width / 2, glyph.height / 2));
  }

  /// The knob's arrow, laid out once: it never changes.
  static final _knobGlyph = () {
    const icon = LucideIcons.rotateCw;
    return TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 18, fontWeight: FontWeight.w700, color: C.berry600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }();

  /// The degrees as last laid out (outline and label), for the turn [_degShown]:
  /// laid out again only when the whole number changes, not every frame.
  static int? _degShown;
  static TextPainter? _degOutline, _degLabel;

  /// The turn in whole degrees (clockwise, 0…359), above the knob at [k] px.
  void _paintDegrees(Canvas canvas, Offset k, double turn) {
    final deg = ((turn % (2 * math.pi)) * 180 / math.pi).round() % 360;
    if (deg != _degShown || _degOutline == null || _degLabel == null) {
      TextPainter text(TextStyle style) => TextPainter(text: TextSpan(text: '$deg°', style: style), textDirection: TextDirection.ltr)..layout();
      _degOutline?.dispose();
      _degLabel?.dispose();
      _degOutline = text(display(14).copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      ));
      _degLabel = text(display(14, color: C.berry700));
      _degShown = deg;
    }
    final outline = _degOutline!, label = _degLabel!;
    final at = k + Offset(-label.width / 2, -15 - 6 - label.height);
    outline.paint(canvas, at);
    label.paint(canvas, at);
  }

  /// White underlay a little wider than the red line [p], so cut marks still
  /// read on red (or any dark) paper.
  static Paint _halo(Paint p, {double alpha = 1}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = p.strokeWidth + 3
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = Colors.white.withValues(alpha: alpha);

  /// Dashed-outline path of [c]; a slit, a hairline band, is one line rather than both of its edges.
  Path _outline(Cut c) {
    final line = slitLine(c);
    return line != null ? cutPath(line, s, close: false) : cutOutline(c, s);
  }

  @override
  bool shouldRepaint(_BoardPainter o) {
    // What the paper is drawn from; the marks also from all the rest.
    final paper = o.layer != layer ||
        !identical(o.cuts, cuts) ||
        !identical(o.fallen, fallen) ||
        o.half != half ||
        o.folds != folds ||
        o.apex != apex ||
        o.color != color ||
        o.pattern != pattern ||
        o.paperOpacity != paperOpacity ||
        o.sheen != sheen ||
        o.dpr != dpr ||
        o.stack != stack ||
        o.s != s;
    if (layer == _BoardLayer.paper) return paper;
    return paper ||
        drops.isNotEmpty ||
        o.drops.isNotEmpty ||
        misses.isNotEmpty ||
        o.misses.isNotEmpty ||
        o.live != live ||
        o.stencil != stencil ||
        o.hint != hint;
  }
}

/// The paper's glints over the board's paper (see [drawWedgeGlints]), drawn
/// again as [time] ticks, on their own: the paper under them as it was.
class _GlintsPainter extends CustomPainter {
  _GlintsPainter({
    required this.cuts,
    required this.fallen,
    required this.half,
    required this.folds,
    required this.s,
    required this.apex,
    required this.color,
    required this.pattern,
    required this.paperOpacity,
    required this.time,
  }) : super(repaint: time);

  final List<Cut> cuts, fallen;
  final double half, s, paperOpacity;
  final int folds;
  final Offset apex;
  final Color color;
  final String pattern;
  final ValueListenable<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    if (paperOpacity <= 0) return;
    canvas.save();
    canvas.translate(apex.dx, apex.dy);
    // As see-through as the paper under them, as it fades in.
    final fading = paperOpacity < 1;
    if (fading) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, paperOpacity));
    drawWedgeGlints(canvas, s, [...cuts, ...fallen], half, color, time.value, pos: foldedTop(folds), folds: folds, pattern: pattern);
    if (fading) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlintsPainter o) =>
      !identical(o.cuts, cuts) ||
      !identical(o.fallen, fallen) ||
      o.half != half ||
      o.folds != folds ||
      o.s != s ||
      o.apex != apex ||
      o.color != color ||
      o.pattern != pattern ||
      o.paperOpacity != paperOpacity ||
      o.time != time;
}
