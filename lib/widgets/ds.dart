import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n.dart';
import '../season.dart';
import '../theme/tokens.dart';

// ---- Buttons -------------------------------------------------------------

enum Variant { primary, secondary, reward, success, light, soft, orange, dark, clear }

class _V {
  const _V(this.bg, this.lip, this.fg, {this.shadowText = false});
  final Color bg, lip, fg;
  final bool shadowText;
}

const _variants = {
  Variant.primary: _V(C.berry600, C.berry800, Colors.white, shadowText: true),
  Variant.secondary: _V(C.ice400, C.ice600, C.night800),
  Variant.reward: _V(C.sun500, C.sun700, C.night800),
  Variant.success: _V(C.mint500, C.mint700, C.night800),
  Variant.light: _V(C.paper, C.snow300, C.night800),
  // Pale berry, matching the stencil outline on the cut board.
  Variant.soft: _V(C.berry100, C.berry300, C.berry700),
  // Warm orange (the orange paper's), standing out against the night panels.
  Variant.orange: _V(Color(0xFFFF9A3C), Color(0xFFD26A12), Colors.white, shadowText: true),
  // Dark glass for controls over busy backgrounds: the flakes' shadow's tint.
  Variant.dark: _V(C.shade, Colors.transparent, Colors.white),
  // Just the icon, dark, on whatever lies behind.
  Variant.clear: _V(Colors.transparent, Colors.transparent, C.night800),
};

/// Tracks the pressed state for the “lip” press animation.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.builder, this.onTap, this.enabled = true});
  final Widget Function(bool pressed) builder;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && widget.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTapCancel: on ? () => _set(false) : null,
        onTap: on ? widget.onTap : null,
        child: widget.builder(_down && on),
      ),
    );
  }
}

enum BtnSize { s, m, l }

/// The least a button may be tapped across, in each direction: smaller ones
/// (see [BtnSize.s]) still take taps this far out of their box, without
/// growing or moving (see [_HitSlop]). Each reaches out by half of what it
/// lacks, so two such buttons need a gap of at least that each for their
/// zones not to meet.
const _minTarget = 48.0;

/// Takes taps up to [minSide] across in each direction around its child, though
/// the child (laid out as ever) is smaller: a tap just outside it is passed on
/// as if on its edge. A tap only gets here if it also falls within what the
/// parent lays out around the child, which is so for any button with room round it.
class _HitSlop extends SingleChildRenderObjectWidget {
  const _HitSlop({required this.minSide, required super.child});
  final double minSide;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitSlop(minSide);

  @override
  void updateRenderObject(BuildContext context, _RenderHitSlop renderObject) => renderObject.minSide = minSide;
}

class _RenderHitSlop extends RenderProxyBox {
  _RenderHitSlop(this.minSide);
  double minSide;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    // How far out of its box a tap still counts: half of what it lacks.
    final dx = math.max(0.0, (minSide - size.width) / 2), dy = math.max(0.0, (minSide - size.height) / 2);
    if (position.dx < -dx || position.dx >= size.width + dx || position.dy < -dy || position.dy >= size.height + dy) return false;
    // The child sees the tap brought onto its edge (inside its box, which is
    // open at the far sides).
    final onto = Offset(position.dx.clamp(0.0, size.width - .001), position.dy.clamp(0.0, size.height - .001));
    return result.addWithRawTransform(
      transform: Matrix4.translationValues(onto.dx - position.dx, onto.dy - position.dy, 0),
      position: position,
      hitTest: (r, p) => c.hitTest(r, position: p),
    );
  }
}

class Btn extends StatelessWidget {
  const Btn(
    this.label, {
    super.key,
    this.variant = Variant.primary,
    this.size = BtnSize.m,
    this.icon,
    this.iconRight,
    this.iconColor,
    this.block = false,
    this.disabled = false,
    this.fontSize,
    this.padX,
    this.snow = false,
    this.onTap,
  });

  final String label;

  /// Whether snow lies on its top corners in winter (see [season]): for the
  /// few buttons the eye goes to first.
  final bool snow;

  /// Overrides of [size]'s label size and side padding, for a one-off button.
  final double? fontSize, padX;
  final Variant variant;
  final BtnSize size;
  final IconData? icon, iconRight;

  /// Tint for [icon] instead of the label colour, e.g. a filled heart.
  final Color? iconColor;
  final bool block, disabled;
  final VoidCallback? onTap;

  static const _sizes = {
    BtnSize.s: (h: 40.0, px: 18.0, fs: 16.0, r: 14.0, lip: 4.0, icon: 18.0),
    BtnSize.m: (h: 52.0, px: 24.0, fs: 19.0, r: 18.0, lip: 6.0, icon: 22.0),
    BtnSize.l: (h: 64.0, px: 32.0, fs: 22.0, r: 22.0, lip: 6.0, icon: 26.0),
  };

  @override
  Widget build(BuildContext context) {
    final v = _variants[variant]!;
    final s = _sizes[size]!;
    final fg = disabled ? C.snow500 : v.fg;
    return _HitSlop(
      minSide: _minTarget,
      child: _Pressable(
      enabled: !disabled,
      onTap: onTap,
      builder: (pressed) {
        final lipH = pressed ? 2.0 : s.lip;
        return Padding(
          padding: EdgeInsets.only(bottom: s.lip),
          child: AnimatedContainer(
            duration: Motion.press,
            curve: Motion.out,
            height: s.h,
            width: block ? double.infinity : null,
            transform: Matrix4.translationValues(0, pressed ? s.lip - 2 : 0, 0),
            decoration: BoxDecoration(
              color: disabled ? C.snow200 : v.bg,
              borderRadius: BorderRadius.circular(s.r),
              boxShadow: v.lip == Colors.transparent
                  ? null
                  : [BoxShadow(color: disabled ? C.snow300 : v.lip, offset: Offset(0, lipH))],
            ),
            // In winter, snow lies on its top corners (see [snow]), moving with it.
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: padX ?? s.px),
                  child: Row(
                    mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[Icon(icon, size: s.icon, color: disabled ? fg : iconColor ?? fg), const SizedBox(width: 10)],
                      Flexible(
                        // A label too long for the button shrinks rather than spilling off-centre.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: display(fontSize ?? s.fs, color: fg).copyWith(
                              letterSpacing: (fontSize ?? s.fs) * 0.01,
                              shadows: v.shadowText && !disabled
                                  ? const [Shadow(color: Color(0x2E000000), offset: Offset(0, 2))]
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      if (iconRight != null) ...[const SizedBox(width: 10), Icon(iconRight, size: s.icon, color: fg)],
                    ],
                  ),
                ),
                if (snow && season == Season.winter)
                  Positioned(
                    left: -SnowCapPainter.out,
                    right: -SnowCapPainter.out,
                    top: -SnowCapPainter.out,
                    height: SnowCapPainter.out + s.h * .6,
                    child: IgnorePointer(child: CustomPaint(painter: SnowCapPainter(s.r, label.hashCode))),
                  ),
              ],
            ),
          ),
        );
      },
    ),
    );
  }
}

/// A soft shadow a button casts, under its lip: light, to lift it off a
/// busy picture behind (the home screen's event buttons). First in its box
/// shadows, so the lip lies over it.
const btnDrop = BoxShadow(color: ui.Color.fromARGB(124, 16, 26, 63), offset: Offset(0, 8), blurRadius: 12);

/// Snow lying on a button's two top corners (rounded by [radius]): a cap on
/// each, heaped over the corner's upper part and along the top, thinning out
/// towards the middle, and hanging over the edge in lumps; its own way for
/// each [seed]. Painted from [out] outside the button's
/// left, right and top edges.
class SnowCapPainter extends CustomPainter {
  SnowCapPainter(this.radius, this.seed);
  final double radius;
  final int seed;

  /// How far the snow may reach out of the button.
  static const out = 10.0;

  /// How high the snow heaps, as a part of its full height; and how far from
  /// each end its rounding runs.
  static const _height = .9, _end = 7.0;

  /// How far down the snow is set, sunk into the button's top.
  static const _sink = 3.0;

  /// The snow and its shaded underside.
  static const _snow = Color(0xFFF7FAFF), _shade = Color(0xFFC3D3EE);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - 2 * out;
    final r = math.min(radius, w / 2);
    final rnd = math.Random(seed);
    canvas.translate(out, out + _sink);
    _cap(canvas, r, w, rnd, false);
    _cap(canvas, r, w, rnd, true);
  }

  /// The cap on the left corner, or on the right one ([right], mirrored).
  void _cap(Canvas canvas, double r, double w, math.Random rnd, bool right) {
    final p1 = rnd.nextDouble() * 2 * math.pi, p2 = rnd.nextDouble() * 2 * math.pi, p3 = rnd.nextDouble() * 2 * math.pi;
    // Round the corner and along the top: points on the edge, each with the
    // way out from it. Only the corner's upper part (its lower [start] left
    // bare), so it hangs not far down the side.
    const start = .3;
    final arc = r * math.pi / 2 * (1 - start), top = w * (.16 + .06 * rnd.nextDouble());
    final total = arc + top;
    final edge = <(Offset, Offset)>[];
    for (var u = 0.0; u <= total; u += 1.5) {
      if (u < arc) {
        final a = math.pi * (1 + start / 2) + u / r;
        final n = Offset(math.cos(a), math.sin(a));
        edge.add((Offset(r, r) + n * r, n));
      } else {
        edge.add((Offset(r + u - arc, 0), const Offset(0, -1)));
      }
    }
    // Thickest over the corner, a little thinner along the top, and rounded
    // off at both ends: over about its own thickness, as a quarter circle.
    double thick(double u) => 1 - .35 * ((u - arc) / top).clamp(0.0, 1.0);
    double rounded(double u) {
      final t = (math.min(u, total - u) / _end).clamp(0.0, 1.0);
      return math.sqrt(1 - (1 - t) * (1 - t));
    }

    double taper(double u) => _height * thick(u) * rounded(u);
    double up(double u) => (8 + 1.5 * math.sin(u * .11 + p1) + 1 * math.sin(u * .29 + p2)) * taper(u);
    double down(double u) {
      final lumps = .5 + .5 * math.sin(u * .19 + p3);
      final drip = math.pow(math.max(0, math.sin(u * .07 + p1 * 2)), 8).toDouble();
      return (2.5 + 3 * lumps * lumps + 4 * drip) * taper(u);
    }

    Offset at(Offset p) => right ? Offset(w - p.dx, p.dy) : p;
    final path = Path();
    for (var i = 0; i < edge.length; i++) {
      final (p, n) = edge[i];
      final q = at(p + n * up(i * 1.5));
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    for (var i = edge.length - 1; i >= 0; i--) {
      final (p, n) = edge[i];
      final q = at(p - n * down(i * 1.5));
      path.lineTo(q.dx, q.dy);
    }
    path.close();
    // The shade under it, then the snow, lit from above, edged so it shows
    // on a pale ground too.
    canvas.drawPath(path.shift(const Offset(0, 2)), Paint()..color = _shade);
    canvas.drawPath(path, Paint()..color = _snow);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round
        ..color = _shade,
    );
  }

  @override
  bool shouldRepaint(SnowCapPainter old) => old.radius != radius || old.seed != seed;
}

/// The small round buttons in the screens' top corners (back, share,
/// settings): one look for all of them, set here.
class BarBtn extends StatelessWidget {
  const BarBtn(this.icon, {super.key, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RoundBtn(icon, label: label, variant: Variant.dark, size: BtnSize.s, onTap: onTap);
}

class RoundBtn extends StatelessWidget {
  const RoundBtn(
    IconData this.icon, {
    super.key,
    required this.label,
    this.variant = Variant.light,
    this.size = BtnSize.m,
    this.active = false,
    this.flat = false,
    this.disabled = false,
    this.hitSlop = true,
    this.progress,
    this.fadeTime = Duration.zero,
    this.onTap,
  }) : glyph = null;

  /// A round button showing [glyph] (a character or two) instead of an icon.
  const RoundBtn.text(
    String this.glyph, {
    super.key,
    required this.label,
    this.variant = Variant.light,
    this.size = BtnSize.m,
    this.active = false,
    this.flat = false,
    this.disabled = false,
    this.hitSlop = true,
    this.progress,
    this.fadeTime = Duration.zero,
    this.onTap,
  }) : icon = null;

  /// One of the two is set: what the button shows.
  final IconData? icon;
  final String? glyph;
  final String label;
  final Variant variant;
  final BtnSize size;
  final bool active, flat, disabled;

  /// Whether a tap up to [_minTarget] across counts, as it does for any button
  /// (so a small one is no harder to hit); off for buttons packed closer than
  /// that, like a grid's cells.
  final bool hitSlop;

  /// How far along something the button waits on is (0 to 1), shown on its
  /// face as its own colour coming back over the disabled one, clockwise
  /// from the top; under the icon. Null for none.
  final double? progress;

  /// How long it takes to grey out when [disabled], or to come back to its
  /// colours when not: at once by default.
  final Duration fadeTime;
  final VoidCallback? onTap;

  static const _sizes = {
    BtnSize.s: (d: 44.0, i: 22.0, lip: 4.0),
    BtnSize.m: (d: 56.0, i: 26.0, lip: 5.0),
    BtnSize.l: (d: 72.0, i: 34.0, lip: 6.0),
  };

  @override
  Widget build(BuildContext context) {
    final v = _variants[variant]!;
    final s = _sizes[size]!;
    return _HitSlop(
      minSide: hitSlop ? _minTarget : 0,
      child: Tooltip(
      message: label,
      child: _Pressable(
        enabled: !disabled,
        onTap: onTap,
        builder: (down) => TweenAnimationBuilder<double>(
          // How far greyed out: 1 disabled.
          tween: Tween(end: disabled ? 1 : 0),
          duration: fadeTime,
          curve: Curves.easeInOut,
          builder: (_, off, _) {
            final pressed = down && !disabled;
            // An active (selected) button stands a little larger instead of sinking.
            final grow = active && !disabled ? 1.12 : 1.0;
            final fg = Color.lerp(v.fg, C.snow500, off)!;
            final content = switch (glyph) {
              final g? => Center(child: Text(g, style: display(s.i * 1.15, weight: FontWeight.w400, color: fg, height: 1))),
              null => Icon(icon, size: s.i, color: fg),
            };
            return Padding(
              padding: EdgeInsets.only(bottom: s.lip),
              child: AnimatedContainer(
                duration: Motion.press,
                curve: Motion.out,
                width: s.d,
                height: s.d,
                transformAlignment: Alignment.center,
                transform: Matrix4.translationValues(0, pressed ? s.lip - 1 : 0, 0)..multiply(Matrix4.diagonal3Values(grow, grow, 1)),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // With [progress], its own colour all along, the disabled one
                  // painted over what is still to go: so it doesn't fade from that
                  // to its own once done, flashing grey.
                  color: progress == null ? Color.lerp(v.bg, C.snow200, off) : v.bg,
                  boxShadow: [
                    if (v.lip != Colors.transparent && !flat)
                      BoxShadow(color: Color.lerp(v.lip, C.snow300, off)!, offset: Offset(0, pressed ? 1 : s.lip)),
                  ],
                ),
                child: progress == null
                    ? content
                    : CustomPaint(painter: _ConePainter(progress!, C.snow200), child: SizedBox.expand(child: content)),
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}

/// A [RoundBtn]'s progress on its face: the part still to go in [color]
/// (the disabled one), [done] of the way round clockwise from the top left
/// showing the face's own.
class _ConePainter extends CustomPainter {
  _ConePainter(this.done, this.color);
  final double done;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(Offset.zero & size, -math.pi / 2 + 2 * math.pi * done, 2 * math.pi * (1 - done), true, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ConePainter o) => o.done != done || o.color != color;
}

// ---- Dialog --------------------------------------------------------------

/// Pale ice card (the cut board's table colour) with an ice title ribbon and a berry close button.
class DsDialog extends StatelessWidget {
  const DsDialog({super.key, this.title, this.child, this.actions = const [], this.onClose, this.scrolls = true});

  final String? title;

  /// What it says, above the actions. None, and the actions come right under
  /// the title, without the gap that parts them from it.
  final Widget? child;
  final List<Widget> actions;
  final VoidCallback? onClose;

  /// Whether the [child] scrolls as a whole when the screen is too short for
  /// it; if not, it is given the room there is and scrolls what it will
  /// itself.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: double.infinity,
              // Less at the sides than the content's 24: the rest is inside the
              // scrolling, so selection rings at its edges aren't clipped.
              padding: const EdgeInsets.fromLTRB(16, 44, 16, 24),
              decoration: BoxDecoration(
                color: C.surfaceTable,
                borderRadius: BorderRadius.circular(R.xl),
                boxShadow: const [
                  BoxShadow(color: Color(0x59101A3F), offset: Offset(0, 18), blurRadius: 40),
                  BoxShadow(color: C.snow300, offset: Offset(0, 8)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Given the room the actions leave below, which stay in view:
                  // the child scrolling in it as a whole if the screen is too
                  // short, or, if not [scrolls], scrolling what it will itself.
                  if (child case final child?)
                    Flexible(
                      child: DefaultTextStyle(
                        style: body(17, height: 1.4),
                        textAlign: TextAlign.center,
                        child: scrolls
                            ? SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 8), child: child)
                            : Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: child),
                      ),
                    ),
                  if (actions.isNotEmpty) ...[
                    if (child != null) const SizedBox(height: 20),
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: actions[i]),
                    ],
                  ],
                ],
              ),
            ),
            if (title case final title?) Positioned(top: -26, child: DsDialogTitle(title)),
            if (onClose != null)
              Positioned(
                top: -18,
                right: -10,
                child: RoundBtn(LucideIcons.x, label: tr('close'), variant: Variant.primary, size: BtnSize.s, onTap: onClose),
              ),
          ],
        ),
      ),
    );
  }
}

/// A dialog's title: white on an ice-blue pill, 52 tall (see [DsDialog]).
class DsDialogTitle extends StatelessWidget {
  const DsDialogTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: BoxDecoration(
          color: C.ice500,
          borderRadius: BorderRadius.circular(26),
        ),
        // As wide as the title, whatever room it is given.
        child: Center(
          widthFactor: 1,
          child: Text(
            title,
            style: display(22, height: 1, shadows: const [Shadow(color: Color(0x26000000), offset: Offset(0, 2))]),
          ),
        ),
      );
}

/// Modal dialog over a night-900/60% blurred scrim, popping in with a bounce.
/// A tap on the scrim closes it unless [dismissible] is false.
Future<T?> showDsDialog<T>(BuildContext context, {required Widget Function(BuildContext) builder, bool dismissible = true, EdgeInsets padding = const EdgeInsets.all(24)}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: tr('close'),
    barrierColor: Colors.transparent,
    transitionDuration: Motion.pop,
    pageBuilder: (ctx, _, _) => builder(ctx),
    transitionBuilder: (ctx, anim, _, child) {
      final pop = CurvedAnimation(parent: anim, curve: Motion.bounce, reverseCurve: Curves.easeIn);
      return Stack(children: [
        // The scrim only paints: taps beside the card fall through to the
        // route's barrier, which closes the dialog.
        Positioned.fill(
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 2 * anim.value, sigmaY: 2 * anim.value),
              child: ColoredBox(color: Color.fromRGBO(16, 26, 63, .6 * anim.value)),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: Padding(
              padding: padding,
              child: FadeTransition(
                opacity: anim,
                child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(pop), child: Material(type: MaterialType.transparency, child: child)),
              ),
            ),
          ),
        ),
      ]);
    },
  );
}

// ---- Forms ---------------------------------------------------------------

class DsSwitch extends StatelessWidget {
  const DsSwitch({super.key, required this.label, required this.checked, required this.onChanged});
  final String label;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: checked,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!checked),
        child: Row(children: [
          Expanded(child: Text(label, textAlign: TextAlign.left, style: body(17, weight: FontWeight.w800, color: C.textStrong))),
          const SizedBox(width: 16),
          AnimatedContainer(
            duration: Motion.pop,
            curve: Motion.out,
            width: 64,
            height: 36,
            decoration: BoxDecoration(color: checked ? C.mint500 : C.snow300, borderRadius: BorderRadius.circular(18)),
            child: Stack(children: [
              // inset top shadow
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 18,
                child: Container(
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                    border: Border(top: BorderSide(color: Color(0x1F101A3F), width: 3)),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: Motion.pop,
                curve: Motion.bounce,
                top: 3,
                left: checked ? 31 : 3,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: C.paper,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: checked ? C.mint700 : C.snow500, offset: const Offset(0, 3))],
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class SegOption<T> {
  const SegOption(this.value, this.label, [this.icon]);
  final T value;
  final String label;
  final IconData? icon;
}

class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, this.onChanged, this.dark = false, this.fontSize = 16});
  final List<SegOption<T>> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool dark;

  /// Label size; the segments keep their height whatever it is.
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // Without [onChanged], disabled: greyed as a disabled button is.
    final disabled = onChanged == null;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0x73101A3F) : C.snow200,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, o) in options.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onChanged == null ? null : () => onChanged!(o.value),
                child: AnimatedContainer(
                  duration: Motion.press,
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: o.value == value && !disabled ? C.paper : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: o.value == value && !disabled ? const [BoxShadow(color: C.snow300, offset: Offset(0, 3))] : null,
                  ),
                  child: Builder(builder: (_) {
                    final fg = disabled ? C.snow500 : o.value == value ? C.night800 : (dark ? C.ice200 : C.snow700);
                    return Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (o.icon != null) ...[Icon(o.icon, size: 20, color: fg), const SizedBox(width: 8)],
                      Text(o.label, style: display(fontSize, weight: FontWeight.w700, color: fg)),
                    ]);
                  }),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---- Game ----------------------------------------------------------------

enum Tone { sun, mint, ice, berry }

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.tone = Tone.sun, this.height = 20, this.label, this.dark = false});
  final double value, height;
  final Tone tone;
  final String? label;
  final bool dark;

  static const _tones = {
    Tone.sun: (C.sun500, C.sun700),
    Tone.mint: (C.mint500, C.mint700),
    Tone.ice: (C.ice400, C.ice600),
    Tone.berry: (C.berry500, C.berry700),
  };

  @override
  Widget build(BuildContext context) {
    final p = value.clamp(0.0, 1.0);
    final (fill, edge) = _tones[tone]!;
    final r = BorderRadius.circular(height / 2);
    return ClipRRect(
      borderRadius: r,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (_, c) {
          final w = p == 0 ? 0.0 : math.max(p * c.maxWidth, height);
          return Stack(children: [
            Positioned.fill(child: ColoredBox(color: dark ? const Color(0x80101A3F) : C.snow200)),
            const Positioned(left: 0, right: 0, top: 0, height: 3, child: ColoredBox(color: Color(0x26101A3F))),
            AnimatedPositioned(
              duration: Motion.pop,
              curve: Motion.out,
              left: 0,
              top: 0,
              bottom: 0,
              width: w,
              child: ClipRRect(
                borderRadius: r,
                child: Column(children: [
                  Container(height: 3, color: Color.lerp(fill, Colors.white, .45)),
                  Expanded(child: ColoredBox(color: fill, child: const SizedBox.expand())),
                  Container(height: math.min(4, height / 3), color: edge),
                ]),
              ),
            ),
            if (label != null)
              Center(
                child: Text(label!, style: display(math.max(11, height * 0.6), height: 1, color: dark ? Colors.white : C.night800)),
              ),
          ]);
        }),
      ),
    );
  }
}

String formatRu(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

class CurrencyPill extends StatelessWidget {
  const CurrencyPill({super.key, required this.amount, this.icon = LucideIcons.snowflake, this.iconColor = C.ice400});
  final int amount;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
      decoration: BoxDecoration(
        color: const Color(0x8C101A3F),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x40C4ECFF), width: 2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(color: C.night900, shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Text(
            formatRu(amount),
            style: display(18, height: 1).copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]),
          ),
        ),
      ]),
    );
  }
}

// ---- Layout --------------------------------------------------------------

/// Night sky gradient with the repeating snow-dot pattern.
class SkyBackground extends StatelessWidget {
  const SkyBackground({super.key, required this.child, this.softDots = false, this.colors = night});
  final Widget child;

  /// The night sky, top to bottom.
  static const night = [C.night800, C.night600, C.night500];

  /// Sky colours, at the stops of [night]; darker ones for a sky seen through
  /// hazy glass, so it comes out as dark as [night].
  final List<Color> colors;

  /// Blurs the snow dots, as when the sky is seen through frosted glass.
  final bool softDots;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: const [0, .7, 1],
        ),
      ),
      child: CustomPaint(painter: _SnowDotsPainter(soft: softDots), child: child),
    );
  }
}

/// The night sky's snow dots over [size], as [SkyBackground] shows them:
/// blurred when [soft].
void paintSnowDots(Canvas canvas, Size size, {bool soft = false}) {
  for (final l in _SnowDotsPainter._layers) {
    final p = Paint()..color = Color.fromRGBO(255, 255, 255, l.a);
    if (soft) p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (var y = 0.0; y < size.height; y += l.tile) {
      for (var x = 0.0; x < size.width; x += l.tile) {
        canvas.drawCircle(Offset(x + l.tile * l.fx, y + l.tile * l.fy), l.r, p);
      }
    }
  }
}

class _SnowDotsPainter extends CustomPainter {
  _SnowDotsPainter({required this.soft});
  final bool soft;

  static const _layers = [
    (tile: 120.0, fx: .20, fy: .30, r: 1.75, a: .55),
    (tile: 80.0, fx: .70, fy: .60, r: 1.25, a: .35),
    (tile: 160.0, fx: .45, fy: .85, r: 2.25, a: .45),
  ];

  @override
  void paint(Canvas canvas, Size size) => paintSnowDots(canvas, size, soft: soft);

  @override
  bool shouldRepaint(_SnowDotsPainter oldDelegate) => oldDelegate.soft != soft;
}

class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.left, required this.title, required this.right, this.titleLines = 1, this.heading});
  final Widget left, right;
  final String title;

  /// Shown in place of the [title]'s usual text, when given.
  final Widget? heading;

  /// Lines the title may wrap onto before it is cut short.
  final int titleLines;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(screenPad, 6, screenPad, 0),
        child: Row(children: [
          left,
          const SizedBox(width: 12),
          Expanded(
            child: heading ?? Text(
              title,
              textAlign: TextAlign.center,
              maxLines: titleLines,
              overflow: TextOverflow.ellipsis,
              style: display(22, height: 1.1, shadows: drop(3)),
            ),
          ),
          const SizedBox(width: 12),
          right,
        ]),
      ),
    );
  }
}
