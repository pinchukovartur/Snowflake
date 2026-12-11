import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../snowflake/spiral_tree.dart';
import '../theme/tokens.dart';
import '../widgets/ds.dart';
import '../widgets/event_title.dart';
import '../widgets/snowfall.dart';
import '../widgets/tree_toppers.dart';

/// The colour the hills shade down to, and the trees' shadows on them.
const hillFoot = Color(0xFF9AA6C4);

/// The hills' warm crests, shading down to [hillFoot]; the spiral tree
/// event's panel shades the same way (see the cut screen's).
const hillCrest = Color(0xFFFFDFD1);

/// The title's size, and its green, running down it.
const _titleSize = 30.0, treesTitleFade = (Color(0xFFB6F2A8), Color(0xFF1E8C3A));

/// A tree on a hill, as a share of the window's width across its base.
const _treeShare = .3;

/// A tree in the collection's grid, across its base, before it is fitted
/// to its cell.
const _gridTree = 110.0;

/// The tree event's window: the player's trees on hills that overlap, each
/// hill with its own topper (see [treeHills]), a plus where none stands
/// yet. Tapping one, bare or not, cuts a tree for it ([onSlot]); the endless
/// button cuts trees for none ([onEndless]); the collection holds them all.
class TreesScreen extends StatelessWidget {
  const TreesScreen({super.key, required this.game, required this.onBack, required this.onSlot, required this.onEndless});
  final GameState game;
  final VoidCallback onBack, onEndless;
  final ValueChanged<int> onSlot;

  @override
  Widget build(BuildContext context) {
    return _Backdrop(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TopBar(
              left: BarBtn(LucideIcons.arrowLeft, label: tr('back'), onTap: onBack),
              title: tr('event_spiral'),
              // Lettered as the advent calendar's title, but in green; a
              // long one made smaller to fit on one line.
              heading: FittedBox(fit: BoxFit.scaleDown, child: EventTitle(tr('event_spiral'), loud: true, size: _titleSize, fade: treesTitleFade)),
              // Testing: the event afresh (see [GameState.resetTrees]), as
              // for the duels (see [duelReset]).
              right: duelReset ? BarBtn(LucideIcons.rotateCcw, label: tr('debug_reset'), onTap: game.resetTrees) : const SizedBox(width: 44),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth, h = c.maxHeight, size = w * _treeShare;
                  final slots = game.treeSlotsFilled;
                  // Back to front: those lower down stand before those higher up.
                  final order = [for (var i = 0; i < slots.length; i++) i]..sort((a, b) => treeHills[a].at.dy.compareTo(treeHills[b].at.dy));
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(child: CustomPaint(painter: _HillsPainter())),
                      for (final i in order) _slot(i, slots[i], Offset(treeHills[i].at.dx * w, treeHills[i].at.dy * h), size),
                      const Positioned.fill(child: _Snow()),
                      // The endless button over the collection, at the bottom right.
                      Positioned(
                        right: screenPad,
                        bottom: MediaQuery.paddingOf(context).bottom + 20,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            RoundBtn(LucideIcons.infinity, label: tr('trees_endless'), onTap: onEndless),
                            const SizedBox(height: 12),
                            Btn(tr('trees_collection'), variant: Variant.light, icon: LucideIcons.image, size: BtnSize.s, onTap: () => _openCollection(context)),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Hill [i]'s place, its foot at [at]: its tree, or a plus, under its topper.
  Widget _slot(int i, SavedFlake? tree, Offset at, double size) {
    final topper = treeHills[i].topper;
    final box = SpiralTreeView.boxFor(size), base = SpiralTreeView.baseAt(size);
    if (tree != null) {
      return Positioned(
        left: at.dx - base.dx,
        top: at.dy - base.dy,
        width: box.width,
        height: box.height,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => onSlot(i),
          child: _SetDown(
            key: ObjectKey(tree),
            // Just put on its hill: it lands with a bounce, once.
            on: game.freshTreeSlot == i,
            onDone: () => game.freshTreeSlot = null,
            // About its foot.
            alignment: Alignment(base.dx / box.width * 2 - 1, base.dy / box.height * 2 - 1),
            child: SpiralTreeView(
              cuts: tree.cuts,
              folds: tree.folds,
              color: tree.color ?? Colors.white,
              pattern: tree.pattern,
              size: size,
              animate: false,
              interactive: false,
              topper: topper,
              shadow: hillFoot,
            ),
          ),
        ),
      );
    }
    return Positioned(
      left: at.dx - base.dx,
      top: at.dy - base.dy,
      width: box.width,
      height: box.height,
      child: Semantics(
        button: true,
        label: tr('tree_make'),
        child: _TreeOutline(topper: topper, size: size, base: base, phase: i * 1.3, onTap: () => onSlot(i)),
      ),
    );
  }

  /// Leaving it, a tree deleted there can no more be put back.
  Future<void> _openCollection(BuildContext context) async {
    await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => Material(
          type: MaterialType.transparency,
          child: TreesCollection(game: game),
        ),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
    game.forgetDeletedTree();
  }
}

/// A tree set down on its hill: squashed a little at its foot as it lands,
/// and springing back, when [on]; else just [child].
class _SetDown extends StatefulWidget {
  const _SetDown({super.key, required this.on, required this.onDone, required this.alignment, required this.child});
  final bool on;
  final VoidCallback onDone;
  final Alignment alignment;
  final Widget child;

  @override
  State<_SetDown> createState() => _SetDownState();
}

class _SetDownState extends State<_SetDown> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    if (widget.on) {
      widget.onDone();
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      // Dropping in over the first fifth, then a light squash that rings out.
      final t = _c.value;
      final drop = t < .2 ? 1 - Curves.easeIn.transform(t / .2) : 0.0;
      final ring = t < .2 ? 0.0 : math.sin((t - .2) / .8 * 3 * math.pi) * math.pow(1 - (t - .2) / .8, 2) * .1;
      return Transform.translate(
        offset: Offset(0, -24 * drop),
        child: Transform(alignment: widget.alignment, transform: Matrix4.diagonal3Values(1 + ring * .6, 1 - ring, 1), child: child),
      );
    },
    child: widget.child,
  );
}

/// A hill still bare: a dashed cone where a tree will stand, a plus in it,
/// and its topper (see [treeHills]) on top, swaying; tapped within.
class _TreeOutline extends StatefulWidget {
  const _TreeOutline({required this.topper, required this.size, required this.base, required this.phase, required this.onTap});
  final String topper;

  /// As [SpiralTreeView.size], the tree's foot at [base] in the box.
  final double size;
  final Offset base;

  /// Where in its sway it starts, so the hills' toppers don't sway as one.
  final double phase;
  final VoidCallback onTap;

  @override
  State<_TreeOutline> createState() => _TreeOutlineState();
}

class _TreeOutlineState extends State<_TreeOutline> with SingleTickerProviderStateMixin {
  late final _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size, b = widget.base;
    final outline = _OutlinePainter.outline(s, b);
    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onTap: widget.onTap,
      child: CustomPaint(
        size: Size.infinite,
        painter: _OutlinePainter(outline, _OutlinePainter.dashed(_OutlinePainter.sides(s, b)), s, b, widget.topper, _sway, widget.phase),
      ),
    );
  }
}

/// A cone where a tree will stand, as tall as a cut tree, and its topper
/// swaying on the tip.
class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.path, this.dashes, this.s, this.base, this.topper, this.sway, this.phase) : super(repaint: sway);
  final Path path, dashes;
  final double s, phase;
  final Offset base;
  final String topper;
  final Animation<double> sway;

  /// Its tip, up from the foot, as a share of the tree's size.
  static const _tip = 1.48;

  /// The cone's foot: half as wide as its size, seen from a little above,
  /// so a flat ellipse.
  static const _footWidth = .5, _footDepth = .17;

  /// The plus: how far up the cone its middle is, as a share of the tree's
  /// size, and how long each of its arms, in px.
  static const _plusAt = .55, _plusArm = 18.0;

  static Rect _foot(double s, Offset base) => Rect.fromCenter(center: base, width: 2 * _footWidth * s, height: 2 * _footDepth * s);

  /// The cone's sides, each a path on its own: up the right to the tip, down
  /// the left, and round the front of its foot.
  static List<Path> sides(double s, Offset base) {
    final tip = base + Offset(0, -_tip * s), r = base + Offset(_footWidth * s, 0), l = base + Offset(-_footWidth * s, 0);
    return [
      Path()
        ..moveTo(r.dx, r.dy)
        ..lineTo(tip.dx, tip.dy),
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(l.dx, l.dy),
      Path()..addArc(_foot(s, base), math.pi, -math.pi),
    ];
  }

  /// The cone filled: to tint, and to be tapped within.
  static Path outline(double s, Offset base) {
    return Path()
      ..moveTo(base.dx + _footWidth * s, base.dy)
      ..lineTo(base.dx, base.dy - _tip * s)
      ..lineTo(base.dx - _footWidth * s, base.dy)
      ..arcTo(_foot(s, base), math.pi, -math.pi, false)
      ..close();
  }

  /// [sides] in dashes, about 14 long with 9 between, each side on its own:
  /// a dash at each of its ends, so every corner is one.
  static Path dashed(List<Path> sides) {
    const dash = 14.0, gap = 9.0;
    final out = Path();
    for (final side in sides) {
      for (final m in side.computeMetrics()) {
        // Dashes to fit, stretched or squeezed a little to end on the corner.
        final n = math.max(1, ((m.length + gap) / (dash + gap)).round());
        final k = m.length / (n * dash + (n - 1) * gap);
        for (var j = 0; j < n; j++) {
          final from = j * (dash + gap) * k;
          out.addPath(m.extractPath(from, from + dash * k), Offset.zero);
        }
      }
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(path, Paint()..color = hillFoot.withValues(alpha: .25));
    // The dashes and the plus in white, each edged in the hills' shade.
    final mid = base + Offset(0, -s * _plusAt);
    final plus = Path()
      ..moveTo(mid.dx - _plusArm, mid.dy)
      ..lineTo(mid.dx + _plusArm, mid.dy)
      ..moveTo(mid.dx, mid.dy - _plusArm)
      ..lineTo(mid.dx, mid.dy + _plusArm);
    for (final (width, colour) in const [(7.0, hillFoot), (3.5, Color(0xFFFFFFFF))]) {
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = colour;
      canvas
        ..drawPath(dashes, pen)
        ..drawPath(plus, pen..strokeWidth = width + 1);
    }
    // Rocking about its foot on the tip.
    final foot = base + Offset(0, -_tip * s);
    final a = math.sin((sway.value + phase) * 2 * math.pi) * 7 * math.pi / 180;
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(a)
      ..translate(-foot.dx, -foot.dy);
    paintTopper(canvas, topper, foot, s * spiralTopperShare);
    canvas.restore();
  }

  @override
  bool? hitTest(Offset position) => path.contains(position);

  @override
  bool shouldRepaint(_OutlinePainter old) => old.path != path || old.topper != topper;
}

/// The event's night sky (see [_bg]) behind [child], as the home screen's
/// view outside its windows: a fifth taller than the screen, so its edges
/// are left out, and raised (see [_raise]).
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});
  final Widget child;

  static const _bg = 'assets/SpiralTree/SpiralTree_Bg.png';

  /// How far up it is moved, as a share of the screen's height, and to the
  /// left, of its width: the edge of the forest on the right over the hills.
  static const _raise = .44, _aside = .18;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: C.night800,
        child: Stack(children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (_, c) => ClipRect(
                child: OverflowBox(
                  maxWidth: c.maxHeight * 1.2,
                  maxHeight: c.maxHeight * 1.2,
                  // Raised and moved aside, so the forest shows over the hills
                  // (which hide its foot).
                  child: Transform.translate(
                    offset: Offset(-c.maxWidth * _aside, -c.maxHeight * _raise),
                    child: const RepaintBoundary(child: Image(image: AssetImage(_bg), fit: BoxFit.cover)),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ]),
      );
}

/// Snow falling over the hills, on a clock of its own.
class _Snow extends StatefulWidget {
  const _Snow();

  @override
  State<_Snow> createState() => _SnowState();
}

class _SnowState extends State<_Snow> with SingleTickerProviderStateMixin {
  late final _ticker = AnimationController(vsync: this, duration: const Duration(hours: 1))..forward();

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Snowfall(ticker: _ticker, hazeHeight: 0, hazeFade: 1, drift: () => Offset.zero),
  );
}

/// The hills the trees stand on, back to front, each over the one behind:
/// warm at the crest (see [hillCrest]), shading down the slope to [hillFoot].
class _HillsPainter extends CustomPainter {
  // Each: its top edge from the right side to the left (a start and a curve,
  // as shares of the area, across measured from the right), the hill filled
  // down from it.
  static const _hills = [
    (Offset(0, .33), Offset(.45, .24), Offset(.7, .14), Offset(1, .17)),
    (Offset(0, .30), Offset(.3, .29), Offset(.6, .40), Offset(1, .48)),
    (Offset(0, .62), Offset(.3, .50), Offset(.6, .46), Offset(1, .55)),
    (Offset(0, .58), Offset(.4, .62), Offset(.7, .74), Offset(1, .80)),
    (Offset(0, .96), Offset(.4, .86), Offset(.7, .84), Offset(1, .90)),
  ];

  /// How far below the area each hill is filled: past the screen's foot,
  /// under the system bar.
  static const _below = 400.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Mirrored: drawn from the right side to the left.
    canvas
      ..translate(size.width, 0)
      ..scale(-1, 1);
    Offset at(Offset o) => Offset(o.dx * size.width, o.dy * size.height);
    for (final (a, b, c, d) in _hills) {
      final p = Path()
        ..moveTo(at(a).dx, at(a).dy)
        ..cubicTo(at(b).dx, at(b).dy, at(c).dx, at(c).dy, at(d).dx, at(d).dy)
        ..lineTo(size.width, size.height + _below)
        ..lineTo(0, size.height + _below)
        ..close();
      final top = [a, b, c, d].map((o) => o.dy).reduce((x, y) => x < y ? x : y) * size.height;
      canvas.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: const [hillCrest, hillFoot]).createShader(Rect.fromLTRB(0, top, size.width, top + size.height * .35)),
      );
    }
  }

  @override
  bool shouldRepaint(_HillsPainter old) => false;
}

/// Every tree the player made in the event, standing still; one tapped opens
/// on its own, to turn and look at, or delete.
class TreesCollection extends StatelessWidget {
  const TreesCollection({super.key, required this.game});
  final GameState game;

  @override
  Widget build(BuildContext context) {
    return SkyBackground(
      child: SafeArea(
        child: Stack(
          children: [
            _grid(context),
            // A tree just deleted, to put back.
            Positioned(
              right: 20,
              bottom: 20,
              child: ListenableBuilder(
                listenable: game,
                builder: (context, _) => game.deletedTree == null ? const SizedBox.shrink() : Btn(tr('undo_delete'), icon: LucideIcons.undo2, size: BtnSize.s, onTap: game.undoDeleteTree),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(BuildContext context) {
    return Column(
      children: [
        TopBar(
          left: BarBtn(LucideIcons.arrowLeft, label: tr('back'), onTap: () => Navigator.pop(context)),
          title: tr('trees_collection'),
          right: const SizedBox(width: 44),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: game,
            builder: (context, _) {
              final trees = game.trees.reversed.toList();
              if (trees.isEmpty) {
                return Center(
                  child: Text(tr('trees_empty'), style: display(20, color: C.snow200)),
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.all(screenPad),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: 1.3 / 2, mainAxisSpacing: 8, crossAxisSpacing: 8),
                itemCount: trees.length,
                itemBuilder: (context, i) {
                  final t = trees[i];
                  return GestureDetector(
                    onTap: () => _open(context, t),
                    child: FittedBox(
                      child: SpiralTreeView(
                        key: ObjectKey(t),
                        cuts: t.cuts,
                        folds: t.folds,
                        color: t.color ?? Colors.white,
                        pattern: t.pattern,
                        size: _gridTree,
                        animate: false,
                        interactive: false,
                        spin: false,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _open(BuildContext context, SavedFlake t) => Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (context, _, _) => Material(
        type: MaterialType.transparency,
        child: SkyBackground(
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SpiralTreeView(cuts: t.cuts, folds: t.folds, color: t.color ?? Colors.white, pattern: t.pattern, size: MediaQuery.sizeOf(context).width * .62, animate: false),
                ),
                Positioned(
                  left: screenPad,
                  top: 12,
                  child: Btn(tr('back'), icon: LucideIcons.arrowLeft, variant: Variant.light, size: BtnSize.l, onTap: () => Navigator.pop(context)),
                ),
                Positioned(
                  left: screenPad,
                  right: screenPad,
                  bottom: 24,
                  child: Btn(
                    tr('delete'),
                    icon: LucideIcons.trash2,
                    variant: Variant.light,
                    block: true,
                    onTap: () {
                      game.deleteTree(t);
                      Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}
