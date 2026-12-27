import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'geometry.dart';
import '../widgets/tree_toppers.dart';

// ---- The spiral tree event -------------------------------------------------
//
// A stack of [spiralLayers] paper discs, each smaller than the one under it,
// is folded and cut like a flake: the top one is cut, and every layer under
// it takes the same cut, grown to its size, so each is the same flake. Done,
// each layer turns [spiralStep] on from the one under it, and the stack,
// raised apart, is a spiral tree, shown in 3D (see [SpiralTreeView]).

/// Layers in the stack, bottom up.
const spiralLayers = 15;

/// How far each layer turns on from the one under it: well under the 45°
/// past which a four-fold flake (the same again every 90°) would seem to
/// turn back the other way.
const spiralStep = 12 * math.pi / 180;

/// One of the tree event's hills: the topper a tree on it wears (see
/// [paintTopper]), the paper its tree starts on, and where the tree stands
/// in the event's window ([at], as shares of the hills' area, across and
/// down).
typedef TreeHill = ({String topper, PaperColor color, String pattern, Offset at});

/// The tree event's hills, in order: the left and right of the window by
/// turns, top down.
const treeHills = <TreeHill>[
  (topper: 'bow', color: PaperColor.green, pattern: 'plain', at: Offset(.24, .27)),
  (topper: 'star', color: PaperColor.forest, pattern: 'bubbles', at: Offset(.76, .42)),
  (topper: 'angel', color: PaperColor.sun, pattern: 'glass', at: Offset(.24, .59)),
  (topper: 'spire', color: PaperColor.violet, pattern: 'analogous', at: Offset(.74, .74)),
  (topper: 'star2', color: PaperColor.pink, pattern: 'plain', at: Offset(.26, .90)),
];

/// A topper's height, as a share of the tree's size (its base's diameter).
const spiralTopperShare = .24;

/// How far the topper leans back with the tree as the tree is seen from
/// higher up (see [_TreePainter]'s pitch), in radians: never further, so
/// seen from above it is never edge-on.
const _topperLean = 35 * math.pi / 180;

/// Radius of the top layer, in wedge units (the bottom one's is 1).
const spiralTopRadius = .15;

/// Radius of layer [k] (0 the bottom one), in wedge units: evenly from 1
/// down to [spiralTopRadius].
double spiralRadius(int k) => 1 - (1 - spiralTopRadius) * k / (spiralLayers - 1);

/// How far out from the middle any paper is left of the wedge after [cuts]
/// (with the pieces fallen), in wedge units: 1 if the rim is still there.
double spiralPaperReach(List<Cut> cuts, int folds) {
  // Only the lighting needs this estimate. Sweep from the rim inward on
  // evenly spaced rays, tracking non-zero winding separately for each cut.
  // Unlike polygon subtraction this never builds intermediate contours.
  const samples = 128;
  final half = wedgeHalfAngle(folds);
  final crossings = <(double, int, int)>[];
  final winding = List.filled(cuts.length, 0);
  var reach = .05;
  for (var ray = 0; ray < samples; ray++) {
    final angle = half * (2 * (ray + .5) / samples - 1);
    final x = math.sin(angle), y = -math.cos(angle);
    crossings.clear();
    for (var i = 0; i < cuts.length; i++) {
      final cut = cuts[i];
      if (cut.length < 3) continue;
      var a = cut.last;
      var side = a.dx * y - a.dy * x;
      for (final b in cut) {
        final next = b.dx * y - b.dy * x;
        if ((side > 0) != (next > 0)) {
          final radius = (a.dx * b.dy - a.dy * b.dx) / (side - next);
          if (radius > reach) crossings.add((radius, i, side > 0 ? 1 : -1));
        }
        a = b;
        side = next;
      }
    }
    crossings.sort((a, b) => b.$1.compareTo(a.$1));
    winding.fillRange(0, winding.length, 0);
    var covering = 0;
    var outer = 1.0;
    for (final (radius, index, delta) in crossings) {
      if (radius < outer && covering == 0) break;
      if (winding[index] == 0) covering++;
      winding[index] += delta;
      if (winding[index] == 0) covering--;
      outer = math.min(outer, radius);
    }
    if (covering == 0) reach = outer;
    if (reach == 1) return 1;
  }
  return reach;
}

/// The tree's shadow colour for paper [c]: the colour times itself, so
/// deeper and richer rather than greyer, a little darker still (white, which
/// stays white so, a mid grey).
Color spiralDeep(Color c) => Color.lerp(Color.from(alpha: 1, red: c.r * c.r, green: c.g * c.g, blue: c.b * c.b), const Color(0xFF000000), .35)!;

/// The flake every layer is, as an image [px] across, its rim at the edge,
/// darkening towards the middle, out to the furthest paper left (see
/// [spiralPaperReach]), so what is left is lit at its edge however much is
/// cut away: every segment from its wedge, mirrored in turn, as the paper
/// unfolds. Drawn once, then only drawn again as an image, turned, tilted
/// and sized to each layer.
ui.Image spiralLayerImage(List<Cut> cuts, int folds, Color color, String pattern, int px, {double reach = 1}) {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final u = px / 2 * .98, half = wedgeHalfAngle(folds);
  c.translate(px / 2, px / 2);
  final fill = makePaperFill(color, pattern, u);
  for (var i = 0; i < 2 * folds; i++) {
    c.save();
    c.rotate(i * 2 * half);
    if (i.isOdd) c.scale(-1, 1);
    drawWedge(c, u, cuts, half, fill, pad: .006, pattern: pattern, pos: i, folds: folds, sheen: false, icing: color);
    c.restore();
  }
  // Darker towards the middle, under the layers over it, in the paper's own
  // deep colour (see [spiralDeep]): on the paper only.
  final deep = spiralDeep(color);
  c.drawPaint(Paint()
    ..blendMode = BlendMode.srcATop
    ..shader = ui.Gradient.radial(Offset.zero, u * reach, [deep.withValues(alpha: .85), deep.withValues(alpha: 0)]));
  return rec.endRecording().toImageSync(px, px);
}

/// How the stack shows: [rise] 0 lying flat, seen from straight above (as
/// on the board), 1 raised into a tree and tilted; [twist] how far along
/// the layers have turned, 0 none, [spiralLayers] − 1 all of them (each
/// one's turn passes on to all those over it, a step at a time).
double _layerTurn(int k, double twist) {
  var a = 0.0;
  for (var j = 1; j <= k; j++) {
    a += Curves.easeInOut.transform((twist - (j - 1)).clamp(0.0, 1.0));
  }
  return a * spiralStep;
}

/// The spiral tree made from [cuts] (the player's, on paper folded [folds]
/// times, with the pieces fallen): rises out of the stack, twists layer by
/// layer, then turns slowly. A drag turns it round (across) or tilts it (up
/// and down) when [interactive]. [size] is the base's diameter.
class SpiralTreeView extends StatefulWidget {
  const SpiralTreeView({
    super.key,
    required this.cuts,
    required this.folds,
    required this.color,
    this.pattern = 'plain',
    this.size = 260,
    this.animate = true,
    this.interactive = true,
    this.spin = true,
    this.topper,
    this.shadow = const Color(0x33000000),
  });

  /// Where the middle of the tree's base is in its box (see [build]), for a
  /// tree [size] across, at rest: to stand it on something.
  static Offset baseAt(double size) {
    final box = boxFor(size);
    return Offset(box.width / 2, box.height / 2 + _TreePainter._drop(size * _TreePainter._height, math.pi / 2 - _restPitch));
  }

  /// The box the tree takes, for a tree [size] across.
  static Size boxFor(double size) => Size(size * 1.3, size * 2);

  final List<Cut> cuts;
  final int folds;
  final Color color;
  final String pattern;
  final double size;

  /// Plays rising and twisting first; else shows the tree done at once.
  final bool animate;
  final bool interactive;

  /// Turns slowly by itself once done; else stands still (and costs nothing
  /// once drawn, if not [animate] either).
  final bool spin;

  /// What tops the tree (one of the toppers of [treeHills]), if anything.
  final String? topper;

  /// The colour of its shadow on the ground.
  final Color shadow;

  @override
  State<SpiralTreeView> createState() => _SpiralTreeViewState();
}

/// Seconds the stack takes to rise, and each layer to turn.
const _riseSecs = 1.0, _stepSecs = .22;

/// How far above level the tree is seen at first, in radians.
const _restPitch = 22 * math.pi / 180;

/// How fast the tree turns by itself, in radians a second (18°).
const _spinSpeed = 18 * math.pi / 180;

class _SpiralTreeViewState extends State<SpiralTreeView> with SingleTickerProviderStateMixin {
  ui.Image? _image;

  /// The paper's deep colour (see [spiralDeep]), for the shade, the paper's
  /// edges and the stick.
  Color _deep = const Color(0xFF000000);

  /// How far out the paper left reaches (see [spiralPaperReach]).
  double _reach = 1;
  late final Ticker _ticker;
  final _frame = ValueNotifier(0);

  /// Seconds since the tree started showing.
  double _t = 0;
  Duration _last = Duration.zero;

  /// Turned round by hand on top of its own turning; tilt: how far above
  /// level it is seen, in radians.
  double _yaw = 0, _pitch = _restPitch;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _bake();
    if (!widget.animate) _t = _riseSecs + (spiralLayers - 1) * _stepSecs;
    _ticker = createTicker(_tick);
    if (widget.animate || widget.spin) _ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _t += dt;
    final done = _t > _riseSecs + (spiralLayers - 1) * _stepSecs;
    if (!_dragging && done && widget.spin) _yaw += _spinSpeed * dt;
    _frame.value++;
    // Still, it needs no more frames (a drag repaints it itself).
    if (done && !widget.spin) _ticker.stop();
  }

  /// The flake drawn once, at the size the bottom layer shows at (the
  /// screen's pixels); smaller layers draw it smaller.
  void _bake() {
    _image?.dispose();
    final dpr = WidgetsBinding.instance.platformDispatcher.implicitView?.devicePixelRatio ?? 2;
    _reach = spiralPaperReach(widget.cuts, widget.folds);
    _deep = spiralDeep(widget.color);
    _image = spiralLayerImage(widget.cuts, widget.folds, widget.color, widget.pattern, math.max(8, (widget.size * dpr).round()), reach: _reach);
  }

  @override
  void didUpdateWidget(SpiralTreeView old) {
    super.didUpdateWidget(old);
    if (!identical(old.cuts, widget.cuts) || old.folds != widget.folds || old.color != widget.color || old.pattern != widget.pattern || old.size != widget.size) _bake();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final paint = CustomPaint(
      size: SpiralTreeView.boxFor(s),
      painter: _TreePainter(this, _frame),
    );
    if (!widget.interactive) return paint;
    return GestureDetector(
      onPanStart: (_) => _dragging = true,
      onPanUpdate: (d) {
        _frame.value++;
        _yaw -= d.delta.dx * .012;
        _pitch = (_pitch + d.delta.dy * .006).clamp(_restPitch, 80 * math.pi / 180);
      },
      onPanEnd: (_) => _dragging = false,
      onPanCancel: () => _dragging = false,
      child: paint,
    );
  }
}

/// Seconds the tree takes to rise out of the stack and twist, every layer.
const spiralBuildSecs = _riseSecs + (spiralLayers - 1) * _stepSecs;

/// How far above level the tree is seen, at rest, in radians.
const spiralRestPitch = _restPitch;

/// The tree as [SpiralTreeView] draws it, in a box [size] (see
/// [SpiralTreeView.boxFor]), its base [base] across, [t] seconds into its
/// rising and twisting (see [spiralBuildSecs]), turned round by [yaw] and
/// seen [pitch] above level. [image] is its layer (see [spiralLayerImage]),
/// [deep] its paper's deep colour (see [spiralDeep]), [reach] how far its
/// paper reaches (see [spiralPaperReach]); [shadow] the colour of its shadow
/// on the ground. For drawing it off the screen (to share it).
void paintSpiralTree(Canvas canvas, Size size, {required ui.Image image, required Color deep, required double reach, required double base, required double t, double yaw = 0, double pitch = _restPitch, String? topper, Color shadow = const Color(0x33000000)}) =>
    _TreePainter.paintTree(canvas, size, image: image, deep: deep, reach: reach, base: base, t: t, yaw: yaw, pitch: pitch, topper: topper, shadow: shadow);

class _TreePainter extends CustomPainter {
  _TreePainter(this.state, Listenable frame) : super(repaint: frame);
  final _SpiralTreeViewState state;

  /// The tree's height, as a share of its base's diameter.
  static const _height = 1.5;

  /// Each layer's height up the stick, as a share of the top one's: each gap
  /// the narrower the smaller the layers it parts, but never under [_gapMin]
  /// of a gap as wide as the bottom layer.
  static final _rungs = () {
    double gap(int k) => _gapMin + (1 - _gapMin) * (spiralRadius(k) + spiralRadius(k + 1)) / 2;
    final z = [0.0];
    for (var k = 0; k < spiralLayers - 1; k++) {
      z.add(z.last + gap(k));
    }
    return [for (final v in z) v / z.last];
  }();
  static const _gapMin = .35;

  /// How far below the box's middle the middle of the base of a tree
  /// [height] tall is, tilted [tilt] towards the eye: so the tree, not its
  /// box, is in the middle.
  static double _drop(double height, double tilt) => height * math.sin(tilt) / 2 * .9;

  /// How deep in shade the bottom layer is, under all the others; those over
  /// it less and less, the top one not at all.
  static const _shadeMax = .36;

  @override
  void paint(Canvas canvas, Size size) {
    final st = state;
    paintTree(canvas, size, image: st._image!, deep: st._deep, reach: st._reach, base: st.widget.size, t: st._t, yaw: st._yaw, pitch: st._pitch, topper: st.widget.topper, shadow: st.widget.shadow);
  }

  /// See [paintSpiralTree].
  static void paintTree(Canvas canvas, Size size, {required ui.Image image, required Color deep, required double reach, required double base, required double t, required double yaw, required double pitch, required String? topper, required Color shadow}) {
    final rise = Curves.easeInOutCubic.transform((t / _riseSecs).clamp(0.0, 1.0));
    final twist = ((t - _riseSecs) / _stepSecs).clamp(0.0, spiralLayers - 1.0);
    // From straight above (as on the board) down to the tilt chosen.
    final seen = ui.lerpDouble(math.pi / 2, pitch, rise)!;
    final tilt = math.pi / 2 - seen;
    final height = base * _height * rise;
    // The tree's middle where the box's is, once raised.
    final centre = Offset(size.width / 2, size.height / 2 + _drop(height, tilt));

    final persp = Matrix4.identity()..setEntry(3, 2, -.0004);

    // Its shadow on the ground, as big as the paper left of the base.
    final ground = Matrix4.identity()
      ..translateByDouble(centre.dx, centre.dy, 0, 1)
      ..multiply(persp)
      ..rotateX(tilt)
      ..translateByDouble(0, 0, -base * .04, 1);
    canvas.save();
    canvas.transform(ground.storage);
    canvas.drawCircle(Offset.zero, base * .52 * reach, Paint()
      ..color = shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, base * .05));
    canvas.restore();

    // Each layer's height up the stick: the gaps closing up toward the top.
    double zOf(int k) => height * _rungs[k] * (1 - 1 / spiralLayers);
    // A point [z] up the tree's axis, on the screen.
    Offset axis(double z) => MatrixUtils.transformPoint(
          Matrix4.identity()
            ..translateByDouble(centre.dx, centre.dy, 0, 1)
            ..multiply(persp)
            ..rotateX(tilt)
            ..translateByDouble(0, 0, z, 1),
          Offset.zero);
    // The paper's edge: the deep colour, darker still.
    final edge = ColorFilter.mode(Color.lerp(deep, const Color(0xFF000000), .3)!.withValues(alpha: .7), BlendMode.srcATop);
    // The stick up the middle, a piece at a time between the layers: each
    // piece over the layer under it, under the one over it; the paper's
    // deep colour, darker.
    final wood = Paint()
      ..color = Color.lerp(deep, const Color(0xFF000000), .25)!
      ..strokeWidth = base * .02;
    // Thinning with the height, as the layers shrink: a third as thick at
    // the top as at the foot.
    final zTop = math.max(zOf(spiralLayers - 1), 1e-6);
    void stick(double from, double to, {bool top = false}) {
      final up = ((from + to) / 2 / zTop).clamp(0.0, 1.0);
      canvas.drawLine(axis(from), axis(to), wood
        ..strokeWidth = base * .02 * (1 - up * 2 / 3)
        ..strokeCap = top ? StrokeCap.round : StrokeCap.butt);
    }

    stick(-base * .04, zOf(0));
    for (var k = 0; k < spiralLayers; k++) {
      // Shrinking evenly with the height, so the tree's sides run straight
      // however the gaps close up.
      final r = base / 2 * (1 - (1 - spiralTopRadius) * _rungs[k]);
      final z = zOf(k);
      final turn = yaw + _layerTurn(k, twist);
      Matrix4 at(double lift) => Matrix4.identity()
        ..translateByDouble(centre.dx, centre.dy, 0, 1)
        ..multiply(persp)
        ..rotateX(tilt)
        ..translateByDouble(0, 0, z + lift, 1)
        ..rotateZ(turn);
      final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
      final dst = Rect.fromCircle(center: Offset.zero, radius: r);
      // Lower layers lie in the shade of those over them.
      final shade = (spiralLayers - 1 - k) / (spiralLayers - 1) * _shadeMax * rise;
      // The paper's thickness: the layer again, darker, just under it.
      canvas.save();
      canvas.transform(at(-base * .006).storage);
      canvas.drawImageRect(image, src, dst, Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = edge);
      canvas.restore();
      canvas.save();
      canvas.transform(at(0).storage);
      canvas.drawImageRect(image, src, dst, Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(deep.withValues(alpha: shade), BlendMode.srcATop));
      canvas.restore();
      if (k < spiralLayers - 1) {
        stick(z, zOf(k + 1));
      } else {
        stick(z, z + base * .07, top: true);
        if (topper != null) {
          // A card on top of the tree, always facing the viewer: leaning
          // with the tree as it is seen from higher up, but only so far
          // (see [_topperLean]).
          final foot = axis(z + base * .05);
          canvas.save();
          canvas.transform((Matrix4.identity()
                ..translateByDouble(foot.dx, foot.dy, 0, 1)
                ..multiply(persp)
                ..rotateX(-math.min(seen, _topperLean)))
              .storage);
          paintTopper(canvas, topper, Offset.zero, base * spiralTopperShare);
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(_TreePainter old) => old.state != state;
}

/// How many of the layers under the top one show on the cut board, behind
/// it (see [drawSpiralBehind]); those further down are lost from view.
const spiralBehind = 4;

/// The layers under the top one on the cut board, behind its wedge: the
/// same wedge (cut the same way) again and again, each a step further up,
/// darker and fainter, the board's backdrop showing through. [wedge] draws
/// the wedge as the board does, at the origin; [s] is its radius in px.
void drawSpiralBehind(Canvas canvas, double s, void Function() wedge) {
  for (var i = spiralBehind; i >= 1; i--) {
    canvas.save();
    canvas.translate(0, -i * s * .045);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - .15 * i));
    wedge();
    // In the top one's shade: over this layer's paper only, not its holes.
    canvas.drawPaint(Paint()
      ..blendMode = BlendMode.srcATop
      ..color = Color.fromRGBO(0, 0, 0, .12 + .04 * i));
    canvas.restore();
    canvas.restore();
  }
}
