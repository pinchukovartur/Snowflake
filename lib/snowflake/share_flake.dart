import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n.dart';
import '../theme/tokens.dart';
import '../widgets/ds.dart';
import 'geometry.dart';
import 'gif_encoder.dart';
import 'snowflake_view.dart';
import 'spiral_tree.dart';

/// Side of the shared picture, in pixels.
const _side = 1080;

/// Side of the shared animation, in pixels: GIF grows fast with it.
const _gifSide = 480;

/// Hundredths of a second each frame of the GIF shows for.
const _gifDelay = 6;

/// Side of the shared video, in pixels (a multiple of 16, as encoders like),
/// its frames a second and bits a second.
const _videoSide = 720, _videoFps = 30, _videoBitrate = 4000000;

/// Asks whether to share a picture of the flake or its unfolding animated,
/// and shares that. No [color] is white paper, as [SnowflakeView] has it.
/// [context] is the button tapped, which the share sheet points from where
/// that matters (tablets).
Future<void> shareFlake(BuildContext context, {required List<Cut> cuts, required int folds, required Color? color, required String pattern}) =>
    _share(context, _FlakeSubject((cuts: cuts, folds: folds, color: color ?? const Color(0xFFFFFFFF), pattern: pattern)));

/// As [shareFlake], for a spiral tree (see [SpiralTreeView]): a picture of
/// it, or it turning, animated. [topper] is what tops it, if anything.
Future<void> shareTree(BuildContext context, {required List<Cut> cuts, required int folds, required Color color, required String pattern, String? topper}) =>
    _share(context, _TreeSubject(cuts: cuts, folds: folds, color: color, pattern: pattern, topper: topper));

Future<void> _share(BuildContext context, _Subject subject) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  try {
    final file = await showDsDialog<_File>(context, builder: (_) => _ShareDialog(subject));
    if (file == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(file.bytes, mimeType: file.type)],
      fileNameOverrides: [file.name],
      sharePositionOrigin: origin,
    ));
  } finally {
    subject.dispose();
  }
}

typedef _Flake = ({List<Cut> cuts, int folds, Color color, String pattern});
typedef _File = ({Uint8List bytes, String type, String name});

/// What is shared: drawn still, for the picture, and as a loop, for the
/// animation, each on the night sky (see [_paintScene]).
abstract class _Subject {
  /// The shared file's name, without its extension.
  String get name;

  /// What the dialog says is to share (see [_ShareDialog]).
  String get hint;

  /// Seconds the loop takes, once round.
  double get total;

  /// The scene [t] seconds into the loop, [side] across: it starts in full,
  /// not faded, as the first frame is all a share sheet's preview or a
  /// chat's thumbnail shows.
  void paint(Canvas canvas, double side, double t, {double dpr = 1});

  /// The scene as the picture shares it, [side] pixels across.
  void paintStill(Canvas canvas, double side);

  /// Lets go of what it made to draw itself.
  void dispose() {}

  /// Its frames, [fps] a second, [side] pixels across, as raw RGBA, handed to
  /// [take] one by one as drawn.
  Future<void> frames(int side, double fps, Future<void> Function(ByteData rgba) take) async {
    for (var n = 0; n < (total * fps).round(); n++) {
      final rec = ui.PictureRecorder();
      paint(Canvas(rec), side * 1.0, n / fps);
      final img = await rec.endRecording().toImage(side, side);
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      await take(data!);
    }
  }
}

/// Picture or animation. The picture closes it, once made, to be shared.
/// The animation first plays in it (drawn live, as the file will be), then
/// closes it, once made, from its own button.
class _ShareDialog extends StatefulWidget {
  const _ShareDialog(this.subject);
  final _Subject subject;

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  bool _previewing = false;

  /// Whether the file to share is being made.
  bool _making = false;

  Future<void> _make(Future<_File> Function(_Subject) make) async {
    setState(() => _making = true);
    final file = await make(widget.subject);
    if (mounted) Navigator.pop(context, file);
  }

  @override
  Widget build(BuildContext context) {
    if (_previewing) {
      return DsDialog(
        title: tr('share'),
        onClose: () => Navigator.pop(context),
        actions: [Btn(_making ? tr('share_making') : tr('share'), icon: LucideIcons.share2, block: true, disabled: _making, onTap: () => _make(_animation))],
        child: ClipRRect(borderRadius: BorderRadius.circular(R.m), child: _LoopPreview(widget.subject)),
      );
    }
    return DsDialog(
      title: tr('share'),
      onClose: () => Navigator.pop(context),
      actions: [
        Btn(_making ? tr('share_making') : tr('share_picture'), icon: LucideIcons.image, block: true, disabled: _making, onTap: () => _make(_picture)),
        Btn(tr('share_animation'), icon: LucideIcons.film, variant: Variant.secondary, block: true, disabled: _making, onTap: () => setState(() => _previewing = true)),
      ],
      child: Text(widget.subject.hint),
    );
  }
}

/// The animation, 240 across, looping for as long as it shows.
class _LoopPreview extends StatefulWidget {
  const _LoopPreview(this.subject);
  final _Subject subject;

  @override
  State<_LoopPreview> createState() => _LoopPreviewState();
}

class _LoopPreviewState extends State<_LoopPreview> with SingleTickerProviderStateMixin {
  double _t = 0;
  late final _ticker = createTicker((elapsed) => setState(() => _t = elapsed.inMicroseconds / 1e6 % widget.subject.total));

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(240), painter: _LoopPainter(widget.subject, _t, MediaQuery.devicePixelRatioOf(context)));
}

class _LoopPainter extends CustomPainter {
  _LoopPainter(this.subject, this.t, this.dpr);
  final _Subject subject;
  final double t, dpr;

  @override
  void paint(Canvas canvas, Size size) => subject.paint(canvas, size.width, t, dpr: dpr);

  @override
  bool shouldRepaint(_LoopPainter old) => old.t != t || old.dpr != dpr;
}

/// The flake: folded, unfolding as on the reveal screen, lying open a while
/// (its glints twinkling, if it has them), fading out and back in folded to
/// loop.
class _FlakeSubject extends _Subject {
  _FlakeSubject(this.flake) : _unfolding = Motion.unfold.inMilliseconds / 1000 * unfoldSpan(flake.folds);

  static const _fadeIn = .3, _rest = .3, _open = 1.6, _fadeOut = .3;
  final _Flake flake;
  final double _unfolding;

  @override
  String get name => 'snowflake';

  @override
  String get hint => tr('share_hint');

  @override
  double get total => _fadeIn + _rest + _unfolding + _open + _fadeOut;

  @override
  void paint(Canvas canvas, double side, double t, {double dpr = 1}) {
    // From its fading in folded, which comes last, to loop back to the start.
    final since = (t + _fadeIn) % total;
    final unfold = ((since - _fadeIn - _rest) / _unfolding).clamp(0.0, 1.0);
    final f = flake;
    final painter = SnowflakePainter(
      cuts: f.cuts,
      folds: f.folds,
      color: f.color,
      pattern: f.pattern,
      unfold: unfold,
      // As on the reveal screen: a hologram's sheen drifts all along, glints
      // twinkle once it lies open.
      twinkle: shimmers(f.pattern) && (unfold == 1 || f.pattern == 'holo') ? t : null,
      spin: unfold * 2 * math.pi / f.folds,
      // Turning to rest itself, its pattern with it.
      turns: 0,
      shading: true,
      dpr: dpr,
    );
    _paintScene(canvas, side, _flakeDrawing(painter), opacity: math.min(1.0, math.min(since / _fadeIn, (total - since) / _fadeOut)));
  }

  @override
  void paintStill(Canvas canvas, double side) => _paintScene(
      canvas, side, _flakeDrawing(SnowflakePainter(cuts: flake.cuts, folds: flake.folds, color: flake.color, pattern: flake.pattern, unfold: 1, spin: 0, shading: true, dpr: 1)));

  /// [flake], 80% across the scene, over its shadow (as [FlakeShadow] casts it).
  static void Function(Canvas, double) _flakeDrawing(SnowflakePainter flake) => (c, side) {
        final s = side * .8;
        c.translate((side - s) / 2, (side - s) / 2);
        c.saveLayer(null, Paint()..colorFilter = const ColorFilter.mode(FlakeShadow.color, BlendMode.srcIn));
        c.translate(0, s * .05);
        flake.paint(c, Size.square(s));
        c.restore();
        flake.paint(c, Size.square(s));
      };
}

/// The spiral tree, built, turning round once in [_turn] seconds: a whole
/// turn, so it loops with no seam whatever its paper (some, as the hues,
/// are not the same again a fold on).
class _TreeSubject extends _Subject {
  _TreeSubject({required this.cuts, required this.folds, required this.color, required this.pattern, this.topper})
      : _deep = spiralDeep(color),
        _reach = spiralPaperReach(cuts, folds);

  static const _turn = 6.0;

  /// How far above level it is seen: higher than on the screen (see
  /// [spiralRestPitch]), to see more of its layers' cuts.
  static const _pitch = spiralRestPitch + 20 * math.pi / 180;
  final List<Cut> cuts;
  final int folds;
  final Color color;
  final String pattern;
  final String? topper;
  final Color _deep;
  final double _reach;

  /// Its layer (see [spiralLayerImage]), by how many pixels across: made
  /// once for each size it is drawn at.
  final _layers = <int, ui.Image>{};

  @override
  String get name => 'tree';

  @override
  String get hint => tr('share_tree_hint');

  @override
  double get total => _turn;

  @override
  void paint(Canvas canvas, double side, double t, {double dpr = 1}) =>
      _paintScene(canvas, side, _drawing(2 * math.pi * (t % _turn) / _turn, dpr));

  @override
  void paintStill(Canvas canvas, double side) => _paintScene(canvas, side, _drawing(0, 1));

  /// The tree, built, turned [yaw]: its box (see [SpiralTreeView.boxFor])
  /// most of the scene's height, in its middle.
  void Function(Canvas, double) _drawing(double yaw, double dpr) => (c, side) {
        final base = side * .42, box = SpiralTreeView.boxFor(base);
        final px = math.max(8, (base * dpr).round());
        final layer = _layers[px] ??= spiralLayerImage(cuts, folds, color, pattern, px, reach: _reach);
        c.translate((side - box.width) / 2, (side - box.height) / 2);
        paintSpiralTree(c, box, image: layer, deep: _deep, reach: _reach, base: base, t: spiralBuildSecs, yaw: yaw, pitch: _pitch, topper: topper);
      };

  @override
  void dispose() {
    for (final l in _layers.values) {
      l.dispose();
    }
    _layers.clear();
  }
}

Future<_File> _picture(_Subject subject) async {
  final rec = ui.PictureRecorder();
  subject.paintStill(Canvas(rec), _side * 1.0);
  final img = await rec.endRecording().toImage(_side, _side);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return (bytes: data!.buffer.asUint8List(), type: 'image/png', name: '${subject.name}.png');
}

/// The animation as a file: on Android a video, which chat apps play as an
/// animation (a GIF from the share sheet they often send as a still); a GIF
/// elsewhere, or where the video can't be made.
Future<_File> _animation(_Subject subject) async {
  if (Platform.isAndroid) {
    try {
      return await _video(subject);
    } on PlatformException catch (e) {
      debugPrint('Video not made: $e');
    }
  }
  return _gif(subject);
}

/// Served by MainActivity's VideoWriter.
const _videoChannel = MethodChannel('snowflake/video');

Future<_File> _video(_Subject subject) async {
  final path = '${Directory.systemTemp.path}/${subject.name}.mp4';
  await _videoChannel.invokeMethod('start', {'path': path, 'width': _videoSide, 'height': _videoSide, 'fps': _videoFps, 'bitrate': _videoBitrate});
  // Each frame drawn while the one before is encoded: one at a time sent on.
  Future<void>? sending;
  await subject.frames(_videoSide, _videoFps * 1.0, (rgba) async {
    await sending;
    sending = _videoChannel.invokeMethod('frame', rgba.buffer.asUint8List());
  });
  await sending;
  await _videoChannel.invokeMethod('finish');
  return (bytes: await File(path).readAsBytes(), type: 'video/mp4', name: '${subject.name}.mp4');
}

Future<_File> _gif(_Subject subject) async {
  final frames = <TransferableTypedData>[];
  await subject.frames(_gifSide, 100 / _gifDelay, (rgba) async => frames.add(TransferableTypedData.fromList([rgba])));
  final gif = await Isolate.run(() => encodeGif([for (final d in frames) d.materialize().asUint8List()], _gifSide, _gifSide, _gifDelay));
  return (bytes: gif, type: 'image/gif', name: '${subject.name}.gif');
}

/// The night sky the game shows its flakes on, square, [side] across, and
/// over it what [draw] draws there (given the canvas and [side]), as
/// see-through over the sky as [opacity].
void _paintScene(Canvas c, double side, void Function(Canvas, double side) draw, {double opacity = 1}) {
  // The sky, top to bottom, its dots as big as on a phone of 360 points across.
  c.drawRect(
    Rect.fromLTWH(0, 0, side, side),
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, side), SkyBackground.night, const [0, .7, 1]),
  );
  c.save();
  c.scale(side / 360);
  paintSnowDots(c, const Size.square(360));
  c.restore();
  c.save();
  if (opacity < 1) c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
  draw(c, side);
  if (opacity < 1) c.restore();
  c.restore();
}
