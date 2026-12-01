import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A paper's or stencil's [name] under its picture, at [size]: wrapping onto
/// a second line when it is too long for one, and only shrinking (as far as
/// [minSize]) when two lines are not enough or a single word is too wide; no
/// word is ever broken.
///
/// With [spill], it takes one line's room, a second line spilling down past
/// it (into the gap before what is below), so its cell is no taller for a
/// longer name; without, two lines' room, the name at its top (one line
/// as high as anyone else's, a second below it). Either way a name shrunk
/// onto one line sits in the middle of a full-size line, level with the rest.
/// It may take [widen] times the width it is given, out past it evenly either
/// side, into the gaps between neighbours.
class ItemName extends StatelessWidget {
  const ItemName(this.name, {super.key, required this.size, this.spill = false, this.minSize = 8, this.color = C.night800, this.widen = 1});
  final String name;
  final Color color;
  final double size, minSize, widen;
  final bool spill;

  /// A line's height, as a share of its size.
  static const lineHeight = 1.1;

  /// As it is set: bold, its letters as the face spaces them.
  static const _bold = (tight: 0.0, weight: FontWeight.w800);

  /// What a word too wide at [minSize] tries, in turn: letters closer, then
  /// a lighter face as well.
  static const _squeezes = [
    (tight: .3, weight: FontWeight.w800),
    (tight: .5, weight: FontWeight.w800),
    (tight: .3, weight: FontWeight.w600),
    (tight: .5, weight: FontWeight.w500),
  ];

  /// What [_fit] found lately, by text, room and style, the latest last;
  /// how many are kept (the paper window's and the shop's names, and more).
  static final _fits = <Object, ({double s, ({double tight, FontWeight weight}) look, bool oneLine})>{};
  static const _fitsKept = 200;

  /// The size [name] is set at in [width] (styled by [at]), the look it
  /// takes, and whether it then takes one line: the biggest size from [size]
  /// down to [minSize] at which its words all fit and it takes two lines at
  /// most, found in halves of a point by halving the range; if none, at
  /// [minSize], its letters closer and then a lighter face too, before a
  /// word would be broken.
  ({double s, ({double tight, FontWeight weight}) look, bool oneLine}) _fit(String name, double width, TextScaler scaler, TextStyle Function(double, [({double tight, FontWeight weight})]) at) {
    // Every painter laid out here let go of as soon as it has been read.
    bool fits(double s, [({double tight, FontWeight weight}) look = _bold]) {
      final style = at(s, look);
      for (final word in name.split(' ')) {
        final p = TextPainter(text: TextSpan(text: word, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
        final w = p.width;
        p.dispose();
        // A little to spare: the text laid out for real may break a word
        // measured just to fit.
        if (w > width - 2) return false;
      }
      final all = TextPainter(text: TextSpan(text: name, style: style), textDirection: TextDirection.ltr, maxLines: 2, textScaler: scaler)..layout(maxWidth: width);
      final over = all.didExceedMaxLines;
      all.dispose();
      return !over;
    }

    // Steps of half a point from [minSize] (0) up to [size] (top): the
    // highest that fits, by halving, as smaller always fits if bigger does.
    final top = ((size - minSize) * 2).floor();
    var lo = 0, hi = top;
    if (fits(size)) {
      lo = top;
    } else {
      hi = top - 1;
      while (lo < hi) {
        final mid = (lo + hi + 1) ~/ 2;
        if (fits(minSize + mid / 2)) {
          lo = mid;
        } else {
          hi = mid - 1;
        }
      }
    }
    final s = lo == top ? size : minSize + lo / 2;
    var look = _bold;
    if (!fits(s)) look = _squeezes.firstWhere((l) => fits(s, l), orElse: () => _squeezes.last);
    final p = TextPainter(text: TextSpan(text: name, style: at(s, look)), textDirection: TextDirection.ltr, maxLines: 2, textScaler: scaler)..layout(maxWidth: width);
    final oneLine = p.computeLineMetrics().length == 1;
    p.dispose();
    return (s: s, look: look, oneLine: oneLine);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // Over the style around it, as the text will be drawn: what it doesn't
    // set itself (letter spacing) comes from there, and measured without it
    // a word that only just fitted came out wider and broke.
    final around = DefaultTextStyle.of(context).style;
    // At size [s], its letters [tight] closer and in [weight].
    TextStyle at(double s, [({double tight, FontWeight weight}) look = _bold]) =>
        around.merge(display(s, color: color, height: lineHeight, weight: look.weight).copyWith(letterSpacing: -look.tight));
    // A line's room: a full-size line as ever with [spill], a wrapped one's
    // without.
    final line = size * (spill ? 1.2 : lineHeight);
    return LayoutBuilder(builder: (_, box) {
      final width = box.maxWidth * widen;
      // Found once for its text, room and style, then kept: the same names
      // are built again and again (every colour picked in the paper
      // window, every set in the shop), always coming out the same.
      final key = (name, width, size, minSize, scaler.scale(size), around);
      final fit = _fits.remove(key) ?? _fit(name, width, scaler, at);
      _fits[key] = fit;
      if (_fits.length > _fitsKept) _fits.remove(_fits.keys.first);
      final (:s, :look, :oneLine) = fit;
      Widget text = Text(name, textAlign: TextAlign.center, maxLines: 2, style: at(s, look));
      // Shrunk, but on one line: in the middle of where a full-size line
      // would be, not at its top, so it sits level with its neighbours'
      // names rather than a little above them.
      if (s < size && oneLine) text = SizedBox(height: scaler.scale(size) * lineHeight, child: Center(child: text));
      // Out past its room either side, if it may be wider.
      if (widen != 1) text = OverflowBox(minWidth: 0, maxWidth: width, alignment: Alignment.topCenter, child: text);
      return spill
          ? SizedBox(height: line, child: OverflowBox(maxHeight: line * 2, maxWidth: width, alignment: Alignment.topCenter, child: text))
          : SizedBox(height: line * 2, child: Align(alignment: Alignment.topCenter, child: text));
    });
  }
}
