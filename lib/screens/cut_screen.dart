import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n.dart';
import '../app_state.dart';
import '../season.dart';
import '../snowflake/cut_board.dart';
import '../snowflake/detach.dart';
import '../snowflake/geometry.dart';
import '../snowflake/share_flake.dart';
import '../snowflake/snowflake_view.dart';
import '../snowflake/spiral_tree.dart';
import '../sound.dart';
import '../theme/tokens.dart';
import 'trees_screen.dart' show hillCrest, hillFoot, treesTitleFade;
import '../widgets/design_scale.dart';
import '../widgets/ds.dart';
import '../widgets/event_title.dart';
import '../widgets/paper_dialog.dart';
import '../widgets/shop_dialog.dart';
import '../widgets/where_to_get.dart';
import '../widgets/snowfall.dart';
import '../widgets/sparks.dart';
import '../widgets/tutorial.dart';

/// Height of the tool row laid over the foot of the board (a small round
/// button, as in the stencil list, and its lip, plus the gap below): all the
/// board keeps clear under the wedge. The stencil list (left) and the cut
/// button (right) rise higher, but beside the wedge's narrow foot.
const _toolsH = 44 + 4 + 12.0;

/// Where the board starts: just below the home button (row padding 12, the
/// button 64 + lip 6, and a 12 gap), so a cut can start among the fold and
/// cut counters, which let touches through to it (all but the fold toggle).
const _boardTop = 12 + 70 + 12.0;

/// Foot of the fold toggle under the home button: the folds mark 18 + 4 and
/// the 52-tall toggle below [_boardTop].
const _countersFoot = _boardTop + 22 + 52;

/// The event panel: square, 38% of a screen [width] dp wide (156 on a
/// 411-wide phone), 32 px in from the right of a 1125-px-wide mock-up.
double _eventSide(double width) => width * .38;
double _eventRight(double width) => width * 32 / 1125;

/// Room kept above the wedge on the board: the rest of the top row (to the
/// foot of the event panel, [_eventSide] tall, or of the counters, whichever
/// is lower) and 12 clear.
double _topRowFoot(double width) => math.max(12 + _eventSide(width), _countersFoot) - _boardTop + 12;

/// Room round the small 44 buttons in the stencil list.
const _stencilsPad = 2.0;

/// The open stencil list: two columns of 44 cells side by side, five and a
/// half rows in view with 2 between, padded (the half row shows it scrolls).
const _stencilsListW = 2 * 44 + 2 * _stencilsPad;
const _stencilsListH = 5.5 * 44 + 5 * 2 + 2 * _stencilsPad;

/// Gap between the tools in a row [width] wide: 20, or less (down to 6) when
/// the stencil list beside them needs the room. The stencils button, grown
/// ×1.12 when on, keeps 6 clear of the list, which keeps 8 from the edge.
double _toolsGap(double width) => (width / 2 - 66 - (8 + _stencilsListW + 6 + 3)).clamp(6.0, 20.0);

/// Stencil shapes, picked from the list the stencil button opens.
const _stencils = [
  ('star', LucideIcons.star, 'stencil_star'),
  ('circle', LucideIcons.circle, 'stencil_circle'),
  ('triangle', LucideIcons.triangle, 'stencil_triangle'),
  ('square', LucideIcons.square, 'stencil_square'),
  ('heart', LucideIcons.heart, 'stencil_heart'),
  ('drop', LucideIcons.droplet, 'stencil_drop'),
  ('diamond', LucideIcons.diamond, 'stencil_diamond'),
  ('hexagon', LucideIcons.hexagon, 'stencil_hexagon'),
  // Halloween; stand-in icons for now.
  ('bone', LucideIcons.bone, 'stencil_bone'),
  ('hat', LucideIcons.wandSparkles, 'stencil_hat'),
  ('bat', LucideIcons.moon, 'stencil_bat'),
  ('jack', LucideIcons.smile, 'stencil_jack'),
  // Christmas.
  ('tree', LucideIcons.treePine, 'stencil_tree'),
  ('xstar', LucideIcons.sparkle, 'stencil_xstar'),
  ('gift', LucideIcons.gift, 'stencil_gift'),
  ('bell', LucideIcons.bell, 'stencil_bell'),
  ('mitten', LucideIcons.hand, 'stencil_mitten'),
  // To be bought or found in the advent calendar (see [offers] and
  // [adventRewards]), in the shop's order, the calendar's alone last;
  // stand-in icons but for the cane.
  ('gingerman', LucideIcons.cookie, 'stencil_gingerman'),
  ('cane', LucideIcons.candyCane, 'stencil_cane'),
  ('snowman', LucideIcons.snowflake, 'stencil_snowman'),
  ('ornament', LucideIcons.circleDot, 'stencil_ornament'),
  ('skate', LucideIcons.footprints, 'stencil_skate'),
  ('elfhat', LucideIcons.cone, 'stencil_elfhat'),
  ('angel', LucideIcons.feather, 'stencil_angel'),
  ('deer', LucideIcons.rabbit, 'stencil_deer'),
];

/// Stencils switched off for now: kept in [_stencils], but not in the list.
const _stencilsOff = {'gift'};

/// The Halloween stencils, set apart in the list.
const _halloween = {'bone', 'hat', 'bat', 'jack'};

/// The Christmas and New Year stencils, set apart in the list too: the
/// free ones, and those of the shop and the advent calendar.
const _christmas = {'tree', 'xstar', 'gift', 'bell', 'gingerman', 'cane', 'skate', 'snowman', 'mitten', 'ornament', 'elfhat', 'angel', 'deer'};

/// The seasonal stencil groups after the everyday ones, each on its own ground.
const _stencilGroups = [(_halloween, Color(0xFFFF7A1A)), (_christmas, Color(0xFF2FB37E))];

/// Cuts on the board and the pieces each one dropped, in step, on paper
/// folded [folds] times.
typedef CutState = ({List<Cut> cuts, List<List<Cut>> drops, int folds});

/// The flake being cut, kept outside the screen so coming back from the
/// reveal finds it as it was.
class CutSession {
  List<Cut> cuts = const [];

  /// Pieces that fell off after each cut, in step with [cuts].
  List<List<Cut>> drops = const [];
  List<Cut> fallen = const [];

  /// How many times the paper is folded: 6 or 4 (a six- or eight-pointed flake).
  int folds = 6;

  /// Earlier states, for undo, and undone ones, for redo. A cut or a reset is
  /// one step, and so is refolding paper that has cuts; a new step forgets
  /// what was undone (no branches). Paper and tool choices aren't steps. An
  /// event starts with none, so undo never reaches back past its start.
  final past = <CutState>[], future = <CutState>[];
  String tool = 'free';

  /// The stencil last picked, shown on the stencil button.
  String stencil = 'star';

  /// Where the player left it on the paper, so it is still there after a
  /// trip home; null for the middle, at its first size and turn.
  StencilPlace? stencilPlace;
  Paper paper = const Paper();

  /// The event being played, if any: kept here, not on the screen, so it
  /// outlasts leaving the screen and coming back.
  _EventRun? _event;

  /// Set to start the spiral tree event as the cut screen opens (from the
  /// tree event's window), for hill [spiralSlot], or for none (endless).
  bool spiralPending = false;
  int? spiralSlot;

  /// Set to open the Christmas duel's window as the cut screen opens (from
  /// its button on the home screen).
  bool santaPending = false;
}

/// How long a help shows the event flake's cuts, and how long from asking
/// for one till the next can be (as many as the player likes, one at a time).
const _helpLength = Duration(seconds: 3);
const _helpCooldown = Duration(seconds: 6);

/// An event under way: its [flake], and the paper as it was before (cuts,
/// folds, look and undo history), which leaving the event brings back.
typedef _EventRun = ({String event, _EventFlake flake, CutState before, Paper paper, List<CutState> past, List<CutState> future});

class CutScreen extends StatefulWidget {
  const CutScreen({super.key, required this.game, required this.session, required this.onHome, required this.onUnfold, required this.onTrees, required this.onTreesBack});
  final GameState game;
  final CutSession session;
  final VoidCallback onHome;

  /// Opens the tree event's window (see [TreesScreen]).
  final VoidCallback onTrees;

  /// Back to the tree event's window, a tree cut (or not) for it.
  final VoidCallback onTreesBack;

  /// [shape] is the player's cuts plus the pieces that fell off; [duelFlake]
  /// the duel's flake being cut, if it is one (its blow lands only once the
  /// flake is done, see [GameState.duelHit]).
  final void Function(List<Cut> shape, int folds, Paper paper, DuelHit? duelFlake) onUnfold;

  @override
  State<CutScreen> createState() => CutScreenState();
}

class CutScreenState extends State<CutScreen> with TickerProviderStateMixin {
  CutSession get _s => widget.session;
  List<Cut> get _cuts => _s.cuts;
  List<List<Cut>> get _drops => _s.drops;
  List<Cut> get _fallen => _s.fallen;
  int get _folds => _s.folds;
  String get _tool => _s.tool;
  set _tool(String t) => _s.tool = t;

  /// The list of stencils is open above the toolbar.
  bool _stencilsOpen = false;

  /// Bumped by the scissors button to cut the stencil out.
  int _stencilCut = 0;

  /// Bumped by the button beside the scissors to set the stencil back.
  int _stencilReset = 0;

  /// The event shown in the top-right panel: the seasonal one at first.
  // The first event, should [_seasonalEvent] name none of them.
  int _event = math.max(0, _events.indexWhere((e) => e.id == _seasonalEvent));

  /// An event is on: its flake was picked from the panel, which gives way to
  /// a button out of the event.
  bool get _eventOn => _s._event != null;

  /// The event's intro: its flake, big, folds back into a wedge that settles
  /// on the paper; its cuts fade, then the wedge itself. No input meanwhile.
  AnimationController? _intro;
  bool get _introRunning => _intro?.isAnimating ?? false;

  /// The intro's beats, in seconds from its start: the flake fades in, folds
  /// (for [_foldSecs], longer where flaps fold one after the other), settles
  /// on the paper, shows its cuts a while, loses them, and fades away.
  late double _foldSecs;
  double get _foldedAt => .4 + _foldSecs;
  double get _settledAt => _foldedAt + 1;
  double get _cutsFadeAt => _settledAt + 1.4;
  double get _cutsGoneAt => _cutsFadeAt + 1;
  double get _paperInAt => _cutsGoneAt + .4;
  double get _introSecs => _paperInAt + .4;

  /// Seconds into the intro.
  double get _introAt => (_intro?.value ?? 1) * _introSecs;

  /// How far the board's paper has faded in, once the event's wedge has lost
  /// its cuts: over that wedge, still solid, so nothing shows through midway
  /// (fading both at once let the table show through, a flash on dark paper).
  double get _paperShown => _intro == null ? 1 : ((_introAt - _cutsGoneAt) / (_paperInAt - _cutsGoneAt)).clamp(0.0, 1.0);

  /// How far the board's fold edges have faded in: over the wedge's landing.
  double get _edgesShown => _intro == null ? 1 : ((_introAt - _foldedAt) / (_settledAt - _foldedAt)).clamp(0.0, 1.0);

  /// Bumped to give the board a fresh start (unzoomed) when an event begins.
  int _boardKey = 0;

  /// The spiral tree event's paper, fresh (ending the event under way, if any).
  void _startSpiral() {
    if (_eventOn) _endEvent();
    final f = _allEvents.firstWhere((e) => e.id == _spiralEvent).flakes.first;
    final slot = _s.spiralSlot;
    // A hill's tree on its hill's paper (see [treeHills]); an endless one
    // on the event's.
    _startEvent(_spiralEvent, slot == null ? f : (preset: f.preset, folds: f.folds, color: treeHills[slot].color, pattern: treeHills[slot].pattern));
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    // Come from the tree event's window: a tree to cut.
    if (_s.spiralPending) {
      _s.spiralPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startSpiral();
      });
    }
    // Come from the Christmas duel's button at home: its window, and home
    // again if it is left without a flake picked.
    if (_s.santaPending) {
      _s.santaPending = false;
      final i = _events.indexWhere((e) => e.id == _christmasEvent);
      if (i >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _event = i);
          _chooseEventFlake(fromHome: true);
        });
      }
    }
    // On to a fresh flake after a duel's flake was done for the first time:
    // its window opens, to show the blow land.
    if (widget.game.duelFresh != null) {
      final duel = _events.indexWhere((e) => e.id == widget.game.duelFresh!.duel);
      if (duel >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _event = duel);
          _chooseEventFlake();
        });
      }
    }
  }

  /// Shows the event's flakes full screen; the one picked starts it (ending
  /// the one under way, if any). Left without one picked, home again when
  /// [fromHome].
  Future<void> _chooseEventFlake({bool fromHome = false}) async {
    final e = _events[_event];
    // Its own window, with the hills to make trees for.
    if (e.id == _spiralEvent) return widget.onTrees();
    final f = await Navigator.of(context).push<_EventFlake>(
      PageRouteBuilder(
        // On a Material of its own, for the text styles a route of its own lacks.
        pageBuilder: (_, _, _) => Material(type: MaterialType.transparency, child: _eventWindow(e, widget.game)),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
    if (!mounted) return;
    if (f == null) {
      if (fromHome) widget.onHome();
      return;
    }
    if (_eventOn) _endEvent();
    _startEvent(e.id, f);
  }

  void _startEvent(String event, _EventFlake f) {
    _s._event = (event: event, flake: f, before: _state, paper: _paper, past: [..._s.past], future: [..._s.future]);
    _s.past.clear();
    _s.future.clear();
    _stencilsOpen = false;
    _tool = 'free';
    _s.stencilPlace = null;
    _paper = Paper(color: f.color.rgb, pattern: f.pattern);
    _boardKey++;
    // Fresh paper, folded like the event's flake.
    _show((cuts: const [], drops: const [], folds: f.folds));
    _intro?.dispose();
    // No flake to show coming in: the stack is there at once.
    if (event == _spiralEvent) {
      _intro = null;
      return;
    }
    _foldSecs = 2 * unfoldSpan(f.folds);
    _intro = AnimationController(vsync: this, duration: Duration(milliseconds: (_introSecs * 1000).round()))
      ..addListener(_onTick)
      ..addStatusListener((_) => setState(() {}))
      ..forward();
  }

  /// Bumped on every frame of the intro or a help: only the board redraws.
  final _frame = ValueNotifier(0);
  bool _wasArriving = false;

  void _onTick() {
    _frame.value++;
    // The rest of the screen only when the flake has come in (the skip tap
    // goes).
    if (_introArriving != _wasArriving) setState(() => _wasArriving = _introArriving);
  }

  /// Whether the intro is still bringing its flake in: until its wedge has
  /// settled on the paper.
  bool get _introArriving => _introRunning && _introAt < _settledAt;

  /// A tap while the flake comes in skips to the moment its wedge lies on
  /// the paper; the rest plays on from there.
  void _skipIntro() {
    final i = _intro;
    if (i == null || !_introArriving) return;
    i.forward(from: _settledAt / _introSecs);
  }

  /// Leaves the event: the paper goes back to how it was before it.
  void _endEvent() {
    final e = _s._event;
    if (e == null) return;
    _s._event = null;
    _intro?.dispose();
    _intro = null;
    _help?.dispose();
    _help = null;
    _cooldown.reset();
    _paper = e.paper;
    _s.past
      ..clear()
      ..addAll(e.past);
    _s.future
      ..clear()
      ..addAll(e.future);
    _boardKey++;
    _show(e.before);
  }

  @override
  void dispose() {
    _intro?.dispose();
    _help?.dispose();
    _cooldown.dispose();
    _frame.dispose();
    _tutorialTimer?.cancel();
    // A step left in its pause still counts as done (marked after this frame).
    if (_pendingStep case final id?) {
      final g = widget.game;
      Future.microtask(() => g.markTutorialSeen(id));
    }
    super.dispose();
  }

  /// A help showing: the event flake's cuts fade in over the paper, stay, and
  /// fade out again.
  AnimationController? _help;
  bool get _helping => _help?.isAnimating ?? false;
  double get _hintOpacity {
    final h = _help;
    if (h == null || !h.isAnimating) return 0;
    final end = _helpLength.inMilliseconds / 1000, t = h.value * end;
    return math.min(t / .3, (end - t) / .4).clamp(0.0, 1.0);
  }

  /// From asking for a help till the next can be, shown as the help button's own
  /// white coming back over its face; the button is back once it has.
  late final _cooldown = AnimationController(vsync: this, duration: _helpCooldown)..addStatusListener((_) => setState(() {}));

  bool get _helpReady => !_cooldown.isAnimating && !_helping && !_introRunning;

  void _useHelp() {
    if (!_helpReady) return;
    _cooldown.forward(from: 0);
    _help?.dispose();
    _help = AnimationController(vsync: this, duration: _helpLength)
      ..addListener(_onTick)
      ..addStatusListener((_) => setState(() {}))
      ..forward();
  }

  /// The intro's layer over the board, [w] wide with the screen's middle
  /// [midY] down it: the event's flake, at the reveal's size, folding and
  /// settling onto the wedge whose apex is at [apex], [radius] long.
  Widget _introLayer(double w, double midY, Offset apex, double radius) {
    final f = _s._event!.flake;
    final t = _introAt;
    double phase(double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);
    final appear = Curves.easeOut.transform(phase(0, .4));
    final fold = 1 - phase(.4, _foldedAt);
    final settle = Curves.easeInOutCubic.transform(phase(_foldedAt, _settledAt));
    // Gone only under the board's paper, which hides all but its padded rim.
    final cutsGone = phase(_cutsFadeAt, _cutsGoneAt), gone = phase(_paperInAt, _introSecs);
    const size = 320.0;
    // The flake's wedge reaches 0.48 of its box from the middle.
    final scale = (1 - settle) * (.9 + .1 * appear) + settle * radius / (size * .48);
    final at = Offset.lerp(Offset(w / 2, midY), apex, settle)!;
    // Folding down to the board's paper as it lies there (see [SnowflakePainter.turns]).
    Widget view(List<Cut>? cuts) => SnowflakeView(cuts: cuts, preset: f.preset, folds: f.folds, color: f.color.rgb, pattern: f.pattern, unfold: fold, size: size, turns: 0);
    return Stack(children: [
      Positioned(
        left: at.dx - size / 2,
        top: at.dy - size / 2,
        width: size,
        height: size,
        child: Opacity(
          opacity: appear * (1 - gone),
          child: Transform.scale(
            scale: scale,
            child: Stack(children: [
              view(null),
              // Plain paper fading in over the cuts, filling them in. (Under them it
              // would fill every hole at once, the cut paper being opaque elsewhere.)
              if (cutsGone > 0) Opacity(opacity: cutsGone, child: view(const [])),
            ]),
          ),
        ),
      ),
    ]);
  }

  void _pickStencil(String id) => setState(() {
    if (_tool == id) {
      // The stencil already out: the list has done its job and closes.
      _stencilsOpen = false;
    } else {
      _tool = id;
      _s.stencil = id;
    }
  });
  Paper get _paper => _s.paper;

  set _paper(Paper p) => _s.paper = p;

  CutState get _state => (cuts: _cuts, drops: _drops, folds: _folds);

  void _show(CutState st) => setState(() {
    _s
      ..cuts = st.cuts
      ..drops = st.drops
      ..fallen = [for (final d in st.drops) ...d]
      ..folds = st.folds;
  });

  /// A new step: remembered for undo, and whatever was undone is dropped.
  void _step(CutState next) {
    _s.past.add(_state);
    _s.future.clear();
    _show(next);
  }

  /// The spiral tree event is on: the paper is a stack of discs.
  bool get _spiralOn => _s._event?.event == _spiralEvent;

  /// Out of the tree being cut, back to the tree event's window.
  void _leaveSpiral() {
    _endEvent();
    widget.onTreesBack();
  }

  /// The Christmas duel's id (see [_allEvents]).
  static const _christmasEvent = 'christmas';

  /// Out of the event under way: of the tree event or the Christmas duel,
  /// back to its window; of any other, to the board as it was.
  void _leaveEvent() {
    final id = _s._event?.event;
    if (id == _spiralEvent) return _leaveSpiral();
    _endEvent();
    if (id != _christmasEvent) return;
    final i = _events.indexWhere((e) => e.id == id);
    if (i < 0) return;
    setState(() => _event = i);
    _chooseEventFlake();
  }

  /// The system's back: out of a tree being cut, or a Christmas flake, to
  /// its event's window. False when it is not this screen's to handle.
  bool handleBack() {
    final id = _s._event?.event;
    if (id != _spiralEvent && id != _christmasEvent) return false;
    _leaveEvent();
    return true;
  }

  /// The stack as cut, raised and twisted into its tree.
  ///
  /// Every tree made goes in the event's collection. One cut for a hill is
  /// put on it, and the event's window opens again; an endless one is
  /// followed by a fresh stack.
  void _showTree() {
    final tree = SavedFlake(cuts: [..._cuts, ..._fallen], folds: _folds, color: _paper.color, pattern: _paper.pattern);
    widget.game.addTree(tree);
    final slot = _s.spiralSlot;
    Navigator.of(context).push(PageRouteBuilder(
      // On a Material of its own, for the text styles a route of its own lacks.
      pageBuilder: (context, _, _) => Material(
        type: MaterialType.transparency,
        child: _SpiralTreeScreen(
          game: widget.game,
          tree: tree,
          paper: _paper,
          topper: slot == null ? null : treeHills[slot].topper,
          action: tr(slot == null ? 'tree_new' : 'tree_place'),
          onAction: () {
            Navigator.of(context).pop();
            if (slot == null) return _startSpiral();
            widget.game.placeTree(slot, tree);
            _leaveSpiral();
          },
        ),
      ),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ));
  }

  /// Unfolds the flake as cut, saying whether it is a duel's.
  void _unfold() {
    if (_tutorialUnfold) widget.game.markTutorialSeen(firstUnfoldTutorial);
    final run = _s._event;
    widget.onUnfold([..._cuts, ..._fallen], _folds, _paper, run != null && _duels.contains(run.event) ? (duel: run.event, preset: run.flake.preset) : null);
  }

  /// The first launch's tutorial under way: home and the events give way to
  /// what to do, and of the tools only those it asks for are on.
  bool get _tutorial => !widget.game.tutorialSeen(firstUnfoldTutorial);

  /// Skips the whole tutorial (see [tutorialSkip]): its pause, if any,
  /// dropped, and every step marked seen.
  void _skipTutorial() {
    _tutorialTimer?.cancel();
    setState(() {
      _pendingStep = null;
      _pauseBubble = null;
    });
    widget.game.skipTutorials();
  }

  /// Its step 1 (see [firstCutTutorial]): any cut with the scissors.
  bool get _tutorialCut => !_seen(firstCutTutorial);

  /// Its step 2 (see [firstStencilTutorial]).
  bool get _tutorialStencilStep => !_tutorialCut && !_seen(firstStencilTutorial);

  /// Step 2 before the stencils are out: an arrow to their button, the only
  /// thing to be tapped.
  bool get _tutorialStencilArrow => _tutorialStencilStep && _tool == 'free';

  /// Step 2 with a stencil out: to move, turn and cut it out.
  bool get _tutorialStencil => _tutorialStencilStep && _tool != 'free';

  /// Its step 3 (see [firstPaperTutorial]): an arrow to the paper button, the
  /// only thing to be tapped, till its dialog closes.
  bool get _tutorialPaper => _seen(firstStencilTutorial) && !_seen(firstPaperTutorial);

  /// Its end (see [firstUnfoldTutorial]): all on again, and the unfold button
  /// beckons.
  bool get _tutorialUnfold => _seen(firstPaperTutorial) && _tutorial;

  /// The tutorial keeps the tools it is not about off: all of its steps but
  /// the end.
  bool get _tutorialLocks => _tutorial && !_tutorialUnfold;

  /// An arrow points at a button: the cut demo keeps away meanwhile.
  bool get _tutorialPointing => _tutorialStencilArrow || _tutorialPaper;

  /// The step done, its pause (see [_tutorialDelays]) still running: it
  /// counts as done already, the next step's tools free, but its arrows wait,
  /// and the done step's bubble ([_pauseBubble]) stays meanwhile.
  String? _pendingStep;
  String? _pauseBubble;
  Timer? _tutorialTimer;

  /// A step's pause is running (see [_pendingStep]).
  bool get _tutorialPause => _pendingStep != null;

  /// Whether the tutorial's step [id] is done, if only just (see [_pendingStep]).
  bool _seen(String id) => id == _pendingStep || widget.game.tutorialSeen(id);

  /// Ends the tutorial's step [id]: marked done at once, or, with a pause in
  /// [_tutorialDelays], at its end, the next step's arrows and bubble waiting
  /// till then. A step done during another's pause ends that pause.
  void _finishTutorialStep(String id) {
    _flushTutorialStep();
    final wait = _tutorialDelays[id] ?? Duration.zero;
    if (wait == Duration.zero) return widget.game.markTutorialSeen(id);
    _pauseBubble = _tutorialBubble;
    _pendingStep = id;
    _tutorialTimer = Timer(wait, () {
      if (mounted) setState(_flushTutorialStep);
    });
  }

  /// Marks the step in its pause, if any, done now.
  void _flushTutorialStep() {
    _tutorialTimer?.cancel();
    final id = _pendingStep;
    if (id == null) return;
    _pendingStep = null;
    widget.game.markTutorialSeen(id);
  }

  /// What the tutorial's bubble says now, by its key; null for none.
  String? get _tutorialBubble => _tutorialCut
      ? 'tutorial_first_cut'
      : _tutorialStencil
      ? 'tutorial_first_stencil'
      : _tutorialStencilArrow
      ? 'tutorial_stencil_arrow'
      : _tutorialPaper
      ? 'tutorial_paper_arrow'
      : _tutorialUnfold
      ? 'tutorial_unfold'
      : null;

  void _addCut(List<Cut> c) {
    if (_tutorialCut) {
      _finishTutorialStep(firstCutTutorial);
    } else if (_tutorialStencil) {
      // The stencil left in hand: the paper's arrow comes up over it.
      _finishTutorialStep(firstStencilTutorial);
    }
    if (widget.game.vibration) HapticFeedback.lightImpact();
    if (widget.game.sfx) Sfx.cut(stencil: _tool != 'free');
    final cuts = [..._cuts, ...c];
    _step((cuts: cuts, drops: [..._drops, detachedPieces(cuts, _fallen, _folds)], folds: _folds));
  }

  /// Cuts the event's flake out just as it is (see [eventCheat]), as one
  /// step, on fresh paper folded as it is.
  void _cheatCut() {
    final f = _s._event!.flake;
    final cuts = snowflakePresets[f.preset] ?? const <Cut>[];
    _step((cuts: cuts, drops: [detachedPieces(cuts, const [], f.folds)], folds: f.folds));
  }

  void _reset() => _step((cuts: const [], drops: const [], folds: _folds));

  /// Cuts made for one wedge don't fit another, so refolding starts the paper
  /// afresh, as an undoable step when there was something to lose.
  void _refold(int folds) {
    if (folds == _folds) return;
    final blank = (cuts: const <Cut>[], drops: const <List<Cut>>[], folds: folds);
    _cuts.isEmpty ? _show(blank) : _step(blank);
  }

  void _undo() {
    _s.future.add(_state);
    _show(_s.past.removeLast());
  }

  void _redo() {
    _s.past.add(_state);
    _show(_s.future.removeLast());
  }

  /// The paper dialog is up; the palette tool shows as on meanwhile.
  bool _paperOpen = false;

  /// Where locked stencil [id] is to be had (see [showWhereToGet]): the shop,
  /// on its demo flake from the start, or the advent calendar; anything
  /// bought or opened there shows at once on coming back.
  void _openWhereToGet(String id) => showWhereToGet(context, widget.game, (paper: false, id: id)).then((_) {
        if (mounted) setState(() {});
      });

  void _openPaper() {
    setState(() {
      _stencilsOpen = false;
      _paperOpen = true;
    });
    showDsDialog(
      context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            void set(Paper p) {
              setState(() => _paper = p);
              setLocal(() {});
            }

            return PaperDialog(
              paper: _paper,
              // In the tutorial only those already open: nothing to buy yet.
              patterns: [for (final id in paperPatterns) if ((!_tutorial && !storeShots) || widget.game.unlocked(id)) id],
              locked: {for (final id in paperPatterns) if (!widget.game.unlocked(id)) id},
              // Back from the shop or the calendar, what was got there shows open.
              onLocked: (id) => showWhereToGet(ctx, widget.game, (paper: true, id: id), colour: _paper.color).then((_) => setLocal(() {})),
              onChanged: set,
              preview: (p) => SnowflakeView(preset: 'classic', size: PaperDialog.previewSize, color: p.color, pattern: p.pattern),
              onClose: () => Navigator.pop(ctx),
            );
          },
        );
      },
    ).then((_) {
      if (!mounted) return;
      setState(() {
        _paperOpen = false;
        if (_tutorialPaper) _finishTutorialStep(firstPaperTutorial);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final bubble = _tutorialPause ? _pauseBubble : _tutorialBubble;
    return Stack(
      children: [
        // The view out of the window this season (see [outsideView]),
        // blurred, behind the board.
        Positioned.fill(
          child: RepaintBoundary(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10, tileMode: TileMode.clamp),
              child: Image.asset(outsideView, fit: BoxFit.cover),
            ),
          ),
        ),
        Column(
          children: [
            // Room for the status bar, the view showing on under it.
            SizedBox(height: pad.top),
            // The board runs up under the top row to just below the home button,
            // so a cut can start that high; the row's own controls (and the
            // event panel) sit over it and keep their touches.
            Expanded(
              child: Stack(
                children: [
                  // No input while an event's intro plays, but for the way out of it.
                  Positioned.fill(
                    top: _boardTop,
                    child: ValueListenableBuilder(
                      valueListenable: _frame,
                      builder: (_, _, _) => AbsorbPointer(
                        absorbing: _introRunning,
                        child: LayoutBuilder(
                          builder: (_, c) {
                            // The wedge sits midway between the top row and the tool row, with
                            // at least 12 clear above and below, as big as that room allows, short
                            // of the screen's width for the wider (four-fold) wedge less 16 a side:
                            // the same size whichever way the paper is folded.
                            final topRowFoot = _topRowFoot(c.maxWidth);
                            final widest = (c.maxWidth - 32) / (2 * math.sin(wedgeHalfAngle(4)) * 0.94);
                            // 95% of that, for a little air round it.
                            final h = .95 * math.min(widest, (c.maxHeight - topRowFoot - _toolsH - 24) / 0.94);
                            final apexY = (topRowFoot + c.maxHeight - _toolsH) / 2 + 0.47 * h;
                            return SizedBox.fromSize(
                              size: c.biggest,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Under the board, so the board's fold edges show over the event's
                                  // wedge as it lands, before the board's own paper comes back.
                                  if (_intro != null && _intro!.value < 1)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: _introLayer(c.maxWidth, (c.maxHeight + _boardTop) / 2 - _boardTop, Offset(c.maxWidth / 2, apexY), h * 0.94),
                                      ),
                                    ),
                                  Positioned.fill(
                                    // Only its fold edges under the intro, fading in as the event's wedge
                                    // lands; its paper waits until that wedge has lost its cuts (it would
                                    // show white through them).
                                    child: Opacity(
                                      opacity: _edgesShown,
                                      child: CutBoard(
                                        key: ValueKey(_boardKey),
                                        paperOpacity: _paperShown,
                                        stack: _spiralOn,
                                        hintCuts: _eventOn && !_spiralOn ? snowflakePresets[_s._event!.flake.preset] ?? const [] : const [],
                                        hintOpacity: _hintOpacity,
                                        height: h,
                                        topInset: topRowFoot,
                                        bottomInset: _toolsH,
                                        // Cuts may start well off the paper, so a slit can run in from outside.
                                        touchMargin: 120,
                                        folds: _folds,
                                        cuts: _cuts,
                                        fallen: _fallen,
                                        tool: _tool,
                                        stencilCut: _stencilCut,
                                        stencilReset: _stencilReset,
                                        stencilPlace: _s.stencilPlace,
                                        onStencilPlace: (p) => _s.stencilPlace = p,
                                        color: _paper.color,
                                        pattern: _paper.pattern,
                                        onCut: _addCut,
                                        // Until the first touch on the board since launch, a phantom
                                        // stroke shows how to cut.
                                        demo: !widget.game.cutDemoTouched && _tool == 'free' && !_eventOn && !_paperOpen && !_tutorialPointing,
                                      // Still under the paper dialog: no shimmer ticking unseen.
                                      shimmer: !_paperOpen,
                                        onTouch: () {
                                          if (!widget.game.cutDemoTouched) setState(() => widget.game.cutDemoTouched = true);
                                        },
                                      ),
                                    ),
                                  ),
                                  // For testing (see [detachReadout]): how the cut that made the
                                  // paper as it is weighed its pieces, at the bottom left; none
                                  // once a step is undone past it.
                                  if (detachReadout && identical(lastWeighing?.cuts, _cuts))
                                    Positioned(
                                      left: 16,
                                      bottom: _toolsH + 8,
                                      child: IgnorePointer(child: _WeighingReadout(lastWeighing!)),
                                    ),
                                  // With a stencil out: the scissors that cut it, at the right, and
                                  // left of them (level with their middle) the stencil set back.
                                  if (_tool != 'free' && !_paperOpen) ...[
                                    Positioned(
                                      right: 16,
                                      bottom: _toolsH - 8,
                                      child: RoundBtn(LucideIcons.scissorsLineDashed, label: tr('cut'), variant: Variant.soft, size: BtnSize.l, onTap: () => setState(() => _stencilCut++)),
                                    ),
                                    Positioned(
                                      right: 16 + 72 + 8,
                                      bottom: _toolsH - 8 + (72 + 6 - 44 - 4) / 2,
                                      child: RoundBtn(LucideIcons.rotateCcw, label: tr('reset_stencil'), variant: Variant.soft, size: BtnSize.s, onTap: () => setState(() => _stencilReset++)),
                                    ),
                                  ],
                                  // The stencil list, when open: a two-column grid left of the
                                  // stencils button, level with the tools.
                                  if (_tool != 'free' && !_paperOpen && _stencilsOpen)
                                    Positioned(
                                      // Just left of the stencils button (the tool row is centred), but
                                      // never off the screen's edge.
                                      left: math.max(8, c.maxWidth / 2 - 66 - _toolsGap(c.maxWidth) - 9 - _stencilsListW),
                                      bottom: 12,
                                      width: _stencilsListW,
                                      height: _stencilsListH,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: C.paper,
                                          borderRadius: BorderRadius.circular(26),
                                          boxShadow: const [BoxShadow(color: C.snow300, offset: Offset(0, 4))],
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        // Two to a row; each seasonal group together on its own ground (see [_stencilGroups]).
                                        child: SingleChildScrollView(
                                          padding: const EdgeInsets.all(_stencilsPad),
                                          child: Column(children: [
                                            for (final (i, group) in [
                                              [for (final t in _stencils) if (!_stencilsOff.contains(t.$1) && !_stencilGroups.any((g) => g.$1.contains(t.$1)) && ((!_tutorial && !storeShots) || widget.game.unlocked(t.$1))) t],
                                              // Those still to be bought too, locked (see [GameState.unlocked]),
                                              // after the rest of their group; not in the tutorial, where there
                                              // is nothing to buy yet.
                                              for (final (ids, _) in _stencilGroups) [
                                                for (final t in _stencils) if (ids.contains(t.$1) && !_stencilsOff.contains(t.$1) && widget.game.unlocked(t.$1)) t,
                                                if (!_tutorial && !storeShots)
                                                  for (final t in _stencils) if (ids.contains(t.$1) && !_stencilsOff.contains(t.$1) && !widget.game.unlocked(t.$1)) t,
                                              ],
                                            ].indexed)
                                              if (group.isNotEmpty)
                                                Container(
                                                  margin: EdgeInsets.only(top: i > 0 ? 2 : 0),
                                                  decoration: i > 0 ? BoxDecoration(color: _stencilGroups[i - 1].$2, borderRadius: BorderRadius.circular(22)) : null,
                                                  child: Column(children: [
                                                    for (var r = 0; r * 2 < group.length; r++)
                                                      Padding(
                                                        padding: EdgeInsets.only(top: r > 0 ? 2 : 0),
                                                        child: Row(children: [
                                                          for (final (id, icon, label) in group.skip(r * 2).take(2))
                                                            SizedBox.square(
                                                              dimension: 44,
                                                              // Just the 44 circle in the layout: the button's
                                                              // lip room (flat here anyway) hangs below it.
                                                              child: OverflowBox(
                                                                alignment: Alignment.topCenter,
                                                                maxHeight: 48,
                                                                child: Locked(
                                                                  locked: !widget.game.unlocked(id),
                                                                  lockSize: 21.6,
                                                                  advent: adventOnly(id),
                                                                  child: RoundBtn(
                                                                  icon,
                                                                  label: tr(label),
                                                                  size: BtnSize.s,
                                                                  // The cells are only 2 apart: no room for a bigger tap zone.
                                                                  hitSlop: false,
                                                                  // Flat and full size even when picked: the colour
                                                                  // alone marks it, inside its cell.
                                                                  variant: _tool == id
                                                                      ? Variant.secondary
                                                                      : i > 0
                                                                          ? Variant.clear
                                                                          : Variant.light,
                                                                  flat: true,
                                                                  // A locked one opens the shop, to be bought there.
                                                                  onTap: widget.game.unlocked(id) ? () => _pickStencil(id) : () => _openWhereToGet(id),
                                                                ),
                                                                ),
                                                              ),
                                                            ),
                                                        ]),
                                                      ),
                                                  ]),
                                                ),
                                          ]),
                                        ),
                                      ),
                                    ),
                                  // Tools float over the board's foot, so nothing hides the paper
                                  // between them and the action row.
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 12,
                                    child: Builder(
                                      builder: (_) {
                                        // The paper dialog takes over: neither cutting tool shows as on meanwhile.
                                        final stencilOn = _tool != 'free' && !_paperOpen;
                                        final scissorsOn = _tool == 'free' && !_paperOpen;
                                        final (_, stencilIcon, _) = _stencils.firstWhere((t) => t.$1 == _s.stencil);
                                        // Centred: stencils, scissors in the middle, paper.
                                        return Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            // Shows the last stencil; opens the list of all of them. The
                                            // tutorial's arrow, when it points here, hangs above it.
                                            Stack(
                                              clipBehavior: Clip.none,
                                              alignment: Alignment.center,
                                              children: [
                                                RoundBtn(
                                                  stencilIcon,
                                                  label: tr('stencils'),
                                                  size: BtnSize.s,
                                                  variant: stencilOn || _stencilsOpen ? Variant.secondary : Variant.light,
                                                  active: stencilOn,
                                                  disabled: _tutorialCut,
                                                  fadeTime: _toolFade,
                                                  // From the scissors it takes out the last stencil (a star at
                                                  // first) along with the list; after that it only opens and
                                                  // closes the list.
                                                  onTap: () => setState(() {
                                                    if (_tool != 'free') {
                                                      _stencilsOpen = !_stencilsOpen;
                                                    } else {
                                                      _tool = _s.stencil;
                                                      _stencilsOpen = true;
                                                    }
                                                  }),
                                                ),
                                                if (_tutorialStencilArrow && !_tutorialPause) const Positioned(bottom: 64, child: IgnorePointer(child: TutorialArrow())),
                                              ],
                                            ),
                                            SizedBox(width: _toolsGap(c.maxWidth)),
                                            RoundBtn(
                                              LucideIcons.scissors,
                                              label: tr('scissors'),
                                              size: BtnSize.s,
                                              variant: scissorsOn ? Variant.secondary : Variant.light,
                                              active: scissorsOn,
                                              // Not to be gone back to with a stencil out in the tutorial's
                                              // step 2. Under its arrows they are the tool in hand, so stay
                                              // as they are: a tap on them then changes nothing.
                                              disabled: _tutorialStencil,
                                              fadeTime: _toolFade,
                                              onTap: () => setState(() {
                                                _tool = 'free';
                                                _stencilsOpen = false;
                                              }),
                                            ),
                                            SizedBox(width: _toolsGap(c.maxWidth)),
                                            // The tutorial's arrow, when it points here, hangs above it.
                                            Stack(
                                              clipBehavior: Clip.none,
                                              alignment: Alignment.center,
                                              children: [
                                                RoundBtn(
                                                  LucideIcons.palette,
                                                  label: tr('paper'),
                                                  size: BtnSize.s,
                                                  variant: _paperOpen ? Variant.secondary : Variant.light,
                                                  active: _paperOpen,
                                                  disabled: _tutorialCut || _tutorialStencilStep,
                                                  fadeTime: _toolFade,
                                                  onTap: _openPaper,
                                                ),
                                                if (_tutorialPaper && !_paperOpen && !_tutorialPause) const Positioned(bottom: 64, child: IgnorePointer(child: TutorialArrow())),
                                              ],
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  // Over the board while the event's flake comes in: a tap skips ahead.
                  if (_introArriving) Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _skipIntro)),
                  Padding(
                    padding: EdgeInsets.fromLTRB(screenPad, 12, _eventRight(MediaQuery.sizeOf(context).width), 0),
                    // The first launch: in place of home and the events, what to do.
                    // Lets touches through to the board beneath.
                    child: _tutorial
                        ? IgnorePointer(
                            child: bubble != null
                                ? TutorialBubble(tr(bubble))
                                // Still the row's full width: the board's own width is taken from it.
                                : const SizedBox(width: double.infinity),
                          )
                        : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Home, and below it this flake's folds and cut count.
                        Expanded(
                          child: AbsorbPointer(
                            absorbing: _introRunning,
                            // Only as tall as it needs: below it the board keeps its touches.
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Btn(tr('home'), icon: LucideIcons.house, variant: Variant.orange, size: BtnSize.l, fontSize: 26, padX: 12, block: true, snow: true, onTap: widget.onHome),
                                const SizedBox(height: 12),
                                // Folds and cuts of this flake, each under its mark, centred
                                // under the home button. Repeating an event's flake, its folds
                                // are the flake's own, not to change: the cuts alone, in the
                                // middle.
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (!_eventOn) ...[
                                      Column(
                                        children: [
                                          // Lets touches through to the board beneath.
                                          IgnorePointer(child: Icon(_foldsIcon, size: 18, color: Colors.white, shadows: drop(2))),
                                          const SizedBox(height: 4),
                                          Segmented<int>(options: const [SegOption(4, '4'), SegOption(6, '6')], value: _folds, onChanged: _tutorialLocks ? null : _refold, fontSize: 14),
                                        ],
                                      ),
                                      const SizedBox(width: 14),
                                    ],
                                    // Lets touches through to the board. Fixed width, so the
                                    // scissors stay put however many digits the count has.
                                    IgnorePointer(
                                      child: SizedBox(
                                        width: 40,
                                        child: Column(
                                          children: [
                                            Icon(LucideIcons.scissors, size: 18, color: Colors.white, shadows: drop(2)),
                                            const SizedBox(height: 4),
                                            SizedBox(
                                              height: 52,
                                              child: Center(
                                                child: _Bounce(
                                                  value: _cuts.length,
                                                  child: Text(
                                                    '${_cuts.length}',
                                                    style: display(15, weight: FontWeight.w700, color: Colors.white, shadows: drop(2)),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // During an event its panel gives way, in the same room, to the way
                        // out of it and, under that, a help, its white face coming back till the
                        // next can be. The panel stays alive meanwhile, so it picks up where
                        // it was.
                        if (_eventOn)
                          SizedBox(
                            width: _eventSide(MediaQuery.sizeOf(context).width),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Out of the event; out of a tree, back to its window.
                                Btn(tr('back'), icon: LucideIcons.arrowLeft, variant: Variant.light, size: BtnSize.l, padX: 8, block: true, onTap: _leaveEvent),
                                // Nothing to give away in the spiral tree.
                                if (!_spiralOn) const SizedBox(height: 12),
                                if (!_spiralOn) Center(
                                  child: AnimatedBuilder(
                                    animation: _cooldown,
                                    builder: (_, _) => RoundBtn.text(
                                      '?',
                                      label: tr('hint'),
                                      disabled: !_helpReady,
                                      progress: _cooldown.isAnimating ? _cooldown.value : null,
                                      onTap: _useHelp,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Visibility(
                          visible: !_eventOn,
                          maintainState: true,
                          child: _EventPanel(
                            paused: _eventOn,
                            side: _eventSide(MediaQuery.sizeOf(context).width),
                            index: _event,
                            onStep: (d) => setState(() => _event = (_event + d) % _events.length),
                            onOpen: _chooseEventFlake,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Testing: straight past the tutorial (see [tutorialSkip]), right
                  // of the tool row.
                  if (tutorialSkip && _tutorial)
                    Positioned(
                      right: screenPad,
                      bottom: 12,
                      // Only the room right of the palette button: a long
                      // translation («Überspringen») shrinks instead of covering it.
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .22),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Btn(tr('debug_skip'), size: BtnSize.s, variant: Variant.orange, onTap: _skipTutorial),
                        ),
                      ),
                    ),
                  // Testing: the event's flake cut out perfectly (see [eventCheat]),
                  // right of the tool row.
                  if (eventCheat && _eventOn && !_spiralOn)
                    Positioned(
                      right: screenPad,
                      bottom: 12,
                      child: RoundBtn(LucideIcons.wandSparkles, label: tr('debug_cheat'), size: BtnSize.s, variant: Variant.orange, onTap: _cheatCut),
                    ),
                ],
              ),
            ),
            AbsorbPointer(
              absorbing: _introRunning,
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, pad.bottom + 14),
                child: Row(
                  children: [
                    // All off through the tutorial, cuts made or not, till its end.
                    RoundBtn(LucideIcons.rotateCcw, label: tr('restart'), size: BtnSize.s, disabled: _cuts.isEmpty || _tutorialLocks, onTap: _reset),
                    const SizedBox(width: 10),
                    RoundBtn(LucideIcons.undo2, label: tr('undo'), size: BtnSize.s, disabled: _s.past.isEmpty || _tutorialLocks, onTap: _undo),
                    const SizedBox(width: 10),
                    RoundBtn(LucideIcons.redo2, label: tr('redo'), size: BtnSize.s, disabled: _s.future.isEmpty || _tutorialLocks, onTap: _redo),
                    const SizedBox(width: 10),
                    Expanded(
                      // At the tutorial's end it beckons, bouncing gently, an arrow
                      // over it, till tapped.
                      child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
                        Beckon(
                          on: _tutorialUnfold && _cuts.isNotEmpty,
                          child: Btn(
                            tr(_spiralOn ? 'done' : 'unfold'),
                            snow: true,
                            // No icon: with three round buttons beside it, the word needs the room.
                            size: BtnSize.l,
                            block: true,
                            disabled: _cuts.isEmpty || _tutorialLocks,
                            onTap: _spiralOn ? _showTree : _unfold,
                          ),
                        ),
                        // Right of centre, clear of the paper button above.
                        if (_tutorialUnfold && _cuts.isNotEmpty && !_tutorialPause)
                          const Positioned(left: 0, right: 0, bottom: 72, child: Align(alignment: Alignment(.5, 1), child: IgnorePointer(child: TutorialArrow()))),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// How long the tools take to come on (or go off) in the tutorial.
const _toolFade = Duration(milliseconds: 400);

/// How long the tutorial waits after each step (by its id) before the next
/// one's arrows and bubble show, so what the step did plays out: after the
/// stencil, its cut and the pieces falling. The player may go on meanwhile.
const _tutorialDelays = {
  firstCutTutorial: Duration(milliseconds: 200),
  firstStencilTutorial: Duration(milliseconds: 200),
  firstPaperTutorial: Duration.zero,
};

/// The seasonal event's [id] in [_events]: the panel opens on it.
const _seasonalEvent = 'christmas';

/// A flake an event shows, and sets out to be made again: in one of the
/// paper colours, so the player can make it.
typedef _EventFlake = ({String preset, int folds, PaperColor color, String pattern});

/// Events whose panel, with no picture, shades from a top colour to a bottom
/// one instead of the night blue, with their title's fade to go on it: the
/// spiral tree's as the hills and title in its window (see [hillCrest]),
/// repeating a flake's white to blue; and whether a round shade of the bottom
/// colour lies under the flake, so a pale one shows on the pale top.
const Map<String, (Color, Color, (Color, Color), bool)> _panelShades = {
  'repeat': (Color(0xFFF4F9FF), Color(0xFF7FB8EE), (Color(0xFF3F9BEA), Color(0xFF1A4AA6)), true),
  _spiralEvent: (hillCrest, hillFoot, treesTitleFade, false),
};

/// Events on offer, one at a time in the event panel, each showing its
/// [flakes] in turn over its [title]: on the panel's night blue, or its own
/// shade (see [_panelShades]), or on its [image] across the whole panel. A
/// [loud] title is heavier, outlined in white, purple unless its shade or
/// art gives its own fade. Tapping the panel opens the event's window to
/// pick a flake in.
///
/// An event with a [boss] is a duel (see [_DuelWindow]): each of its flakes
/// cut takes a cone off the boss's flake, or, one drawn in steps (see
/// [snowflakeStages]), cuts it a step further.
const List<_Event> _allEvents = [
  (
    id: 'repeat',
    title: 'event_repeat',
    image: null,
    // Lettered in blue, on its pale panel (see [_panelShades]).
    loud: true,
    boss: null,
    art: null,
    flakes: [
      (preset: 'default_6_1', folds: 6, color: PaperColor.ice, pattern: 'plain'),
      (preset: 'default_6_2', folds: 6, color: PaperColor.lilac, pattern: 'plain'),
      (preset: 'fern', folds: 6, color: PaperColor.white, pattern: 'plain'),
      (preset: 'leafy', folds: 6, color: PaperColor.sun, pattern: 'plain'),
      (preset: 'spiky', folds: 6, color: PaperColor.lilac, pattern: 'plain'),
      (preset: 'forked', folds: 6, color: PaperColor.mint, pattern: 'plain'),
      (preset: 'chevrons', folds: 6, color: PaperColor.pink, pattern: 'plain'),
      (preset: 'rhombi', folds: 6, color: PaperColor.mint, pattern: 'plain'),
    ],
  ),
  // A stack of discs cut at once and twisted into a spiral tree (see
  // [SpiralTreeView]), in a window of its own (see [TreesScreen]). Nothing
  // to make again: its one flake is only the paper to start on, and the
  // panel's picture.
  (
    id: _spiralEvent,
    title: 'event_spiral',
    image: null,
    // Lettered as its window's title, green (see [_panelShades]).
    loud: true,
    boss: null,
    art: null,
    flakes: [(preset: 'spiral_star', folds: 4, color: PaperColor.green, pattern: 'plain')],
  ),
  (
    id: 'halloween',
    title: 'event_halloween',
    image: 'assets/Halloween/Halloween_Event_Ico.png',
    loud: true,
    boss: (preset: 'halloween_boss', folds: 6, color: PaperColor.white, pattern: 'plain'),
    art: (title: 'duel_title', player: 'assets/Halloween/Halloween_Event_Fight_Player.png', hand: 'assets/Halloween/Halloween_Event_Fight_Player_Hand.png', boss: 'assets/Halloween/Halloween_Event_Fight_Boss.png', bg: Color(0xFFEECDFF), ink: Color(0xFF7B3FD1), glow: Color(0xFF3DFF6E), bossGlow: Color(0xFF5A1FA8), table: null, still: false, santa: false, inkFade: null, barFade: null, room: null, roomSky: null),
    // One for each of the boss flake's twelve cones.
    flakes: [
      (preset: 'halloween_1', folds: 6, color: PaperColor.orange, pattern: 'plain'),
      (preset: 'halloween_2', folds: 6, color: PaperColor.black, pattern: 'plain'),
      (preset: 'spiders', folds: 6, color: PaperColor.plum, pattern: 'plain'),
      (preset: 'bats', folds: 6, color: PaperColor.violet, pattern: 'plain'),
      (preset: 'ghosts', folds: 6, color: PaperColor.white, pattern: 'plain'),
      (preset: 'hats', folds: 6, color: PaperColor.forest, pattern: 'plain'),
      (preset: 'cats', folds: 6, color: PaperColor.navy, pattern: 'plain'),
      (preset: 'zombies', folds: 6, color: PaperColor.mint, pattern: 'plain'),
      (preset: 'halloween_3', folds: 4, color: PaperColor.red, pattern: 'plain'),
      (preset: 'halloween_4', folds: 6, color: PaperColor.brown, pattern: 'plain'),
      (preset: 'halloween_5', folds: 6, color: PaperColor.green, pattern: 'plain'),
      // A stand-in, till its own is drawn.
      (preset: 'rhombi', folds: 6, color: PaperColor.grey, pattern: 'plain'),
    ],
  ),
  // The Christmas duel: stand-ins all through (pictures, flakes, words), till
  // its own are made.
  (
    id: 'christmas',
    title: 'event_christmas',
    image: 'assets/Christmas/Christmas_Event_Ico.png',
    loud: true,
    boss: (preset: 'christmass_boss', folds: 4, color: PaperColor.red, pattern: 'plain'),
    art: (title: 'duel_christmas_title', player: 'assets/Christmas/Christmas_Event_Fight_Player.png', hand: 'assets/Christmas/Christmas_Event_Fight_Player_Hand.png', boss: null, bg: Color(0xFF513C5E), ink: Color(0xFFC70F0E), glow: Color(0xFFFFD34D), bossGlow: Color(0xFFFFF2A6), table: Color(0xFFBC723E), still: true, santa: true, inkFade: (Color.fromARGB(255, 255, 164, 154), Color(0xFFD11011)), barFade: (Color(0xFFFFE36B), Color(0xFFF7A600)), room: 'assets/Christmas/Christmas_Event_Main_Bg.png', roomSky: 'assets/Christmas/Christmas_Event_Main_Bg_Window.png'),
    // One for each of the boss flake's twelve cones.
    flakes: [
      (preset: 'christmass_2', folds: 4, color: PaperColor.white, pattern: 'analogous'),
      (preset: 'christmass_3', folds: 6, color: PaperColor.brown, pattern: 'plain'),
      (preset: 'christmass_1', folds: 6, color: PaperColor.white, pattern: 'plain'),
      (preset: 'christmass_4', folds: 6, color: PaperColor.green, pattern: 'crystal'),
      (preset: 'christmass_5', folds: 6, color: PaperColor.ice, pattern: 'knit'),
      (preset: 'christmass_6', folds: 4, color: PaperColor.wine, pattern: 'glass'),
      (preset: 'christmass_7', folds: 6, color: PaperColor.sun, pattern: 'sparkle'),
      (preset: 'christmass_8', folds: 6, color: PaperColor.green, pattern: 'plain'),
      (preset: 'christmass_9', folds: 6, color: PaperColor.white, pattern: 'gingerbread'),
      (preset: 'christmass_10', folds: 4, color: PaperColor.violet, pattern: 'stripes'),
      (preset: 'christmass_11', folds: 6, color: PaperColor.grey, pattern: 'analogous'),
      (preset: 'christmass_12', folds: 6, color: PaperColor.pink, pattern: 'knit'),
    ],
  ),
];

/// How many of the Christmas duel's flakes [g] has still to cut: for its
/// button on the home screen.
int christmasFlakesLeft(GameState g) {
  final duel = _allEvents.firstWhere((e) => e.id == 'christmas');
  return duel.flakes.where((f) => !g.duelHits(duel.id).contains(f.preset)).length;
}

/// The spiral tree event's id (see [_allEvents]).
const _spiralEvent = 'spiral';

/// Duels with the player's witch switched off for now: her pictures kept
/// (see [_DuelArt]), but not shown.
const _witchOff = {'christmas'};

/// The event prize [preset] (an event's boss flake, see [SavedFlake.prize])
/// as the game has it now, or null if no event has it.
SavedFlake? eventPrize(String preset) {
  for (final e in _allEvents) {
    final b = e.boss;
    if (b == null || b.preset != preset) continue;
    final cuts = snowflakePresets[preset];
    if (cuts == null) return null;
    return SavedFlake(cuts: cuts, folds: b.folds, color: b.color.rgb, pattern: b.pattern, prize: preset);
  }
  return null;
}

/// Events switched off for now: kept in [_allEvents], but not on offer.
const _eventsOff = {'halloween'};

/// The events on offer: [_allEvents] less those [_eventsOff].
final _events = [
  for (final e in _allEvents)
    if (!_eventsOff.contains(e.id)) e,
];

/// A duel's pictures, words and colours: the [title] over it (a string id),
/// the player's figure and hand at the foot, the [boss] above; the window's
/// [bg], the [ink] of its titles and progress bar, the [glow] round flakes
/// already cut and the [bossGlow] round the boss's flake (no [boss]
/// picture, none drawn). With [santa], Santa (see [_Santa]) holds the flake
/// before him; with a [table], a table of that colour across the window,
/// the boss's flake and the player's to pick on it. [still]: the boss's flake
/// doesn't bob, nor its glow swell, and the flake just cut doesn't fly at it,
/// its blow landing all the same, the flake staying in its place.
typedef _DuelArt = ({String title, String player, String hand, String? boss, Color bg, Color ink, Color glow, Color bossGlow, Color? table, bool still, bool santa, (Color, Color)? inkFade, (Color, Color)? barFade, String? room, String? roomSky});

/// Event [e]'s window to pick a flake in: a duel's, if it has a boss.
Widget _eventWindow(_Event e, GameState game) => switch ((e.boss, e.art)) {
      (final boss?, final art?) => _DuelWindow(id: e.id, flakes: e.flakes, boss: boss, art: art, game: game),
      _ => _RepeatWindow(title: tr('pick_flake'), flakes: e.flakes),
    };

/// One of [_allEvents].
typedef _Event = ({String id, String title, String? image, bool loud, _EventFlake? boss, _DuelArt? art, List<_EventFlake> flakes});

/// The duels (by id): cutting one of their flakes is a blow to its boss.
final _duels = {
  for (final e in _events)
    if (e.boss != null) e.id,
};

/// Mark for the number of folds, wherever it is shown.
const _foldsIcon = LucideIcons.layers2;

/// One event at a time, stepped through with the arrows or a swipe; its flakes take
/// turns every [_flakeEvery], the next rising in from below.
class _EventPanel extends StatefulWidget {
  const _EventPanel({required this.side, required this.index, required this.onStep, required this.onOpen, this.paused = false});

  /// Hidden behind an event: its flakes stop taking turns meanwhile.
  final bool paused;

  /// The panel is square, this many dp across.
  final double side;
  final int index;
  final ValueChanged<int> onStep;

  /// A tap on the panel opens the event's flakes to choose one from.
  final VoidCallback onOpen;

  @override
  State<_EventPanel> createState() => _EventPanelState();
}

const _flakeEvery = Duration(seconds: 5);

class _EventPanelState extends State<_EventPanel> {
  int _flake = 0;
  Timer? _timer;

  /// How far a finger has dragged across the panel, in dp.
  double _dragged = 0;

  /// Swiped across: to the left, on to the next event (as the right arrow);
  /// to the right, back to the one before. Taken when flicked, or dragged
  /// past a fifth of the panel.
  void _swiped(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0, dx = _dragged;
    _dragged = 0;
    final way = v.abs() > 300 ? v : (dx.abs() > widget.side * .2 ? dx : 0.0);
    if (way != 0) widget.onStep(way < 0 ? 1 : -1);
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = widget.paused ? null : _tick();
  }

  Timer _tick() => Timer.periodic(_flakeEvery, (_) => setState(() => _flake++));

  @override
  void initState() {
    super.initState();
    _startTimer();
    // The title is fitted to the display face; measured again once it has
    // loaded (asking for both weights here starts them loading).
    GoogleFonts.pendingFonts([eventTitleStyle(true), eventTitleStyle(false)]).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(_EventPanel old) {
    super.didUpdateWidget(old);
    // Stepping to an event opens on one of its flakes at random, given its full turn.
    if (old.index != widget.index) {
      _flake = math.Random().nextInt(_events[widget.index].flakes.length);
      _startTimer();
    } else if (old.paused != widget.paused) {
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.side;
    final e = _events[widget.index];
    final f = e.flakes[_flake % e.flakes.length];
    Widget arrow(int step) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onStep(step),
      child: SizedBox(width: 26, height: 44, child: CustomPaint(painter: _ChevronPainter(step))),
    );
    // A switcher of its own per event: stepping to another event swaps the
    // flake at once, only the timed turns rise in from below.
    Widget flake(double size) => AnimatedSwitcher(
      key: ValueKey(widget.index),
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      // The next flake rises in from below as the last one rises out.
      transitionBuilder: (child, anim) {
        final incoming = child.key == ValueKey('${widget.index}/$_flake');
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween(begin: Offset(0, incoming ? .6 : -.6), end: Offset.zero).animate(anim),
            child: child,
          ),
        );
      },
      // Tilted 10° clockwise, only here: a playful touch for events. Turned as
      // a whole, so the flake keeps its baked image.
      child: e.id == _spiralEvent
          ? SizedBox.square(
              // One picture, never turned for another.
              key: const ValueKey('spiral'),
              dimension: size,
              // A tenth bigger than a flake would be, filling the panel's top.
              child: Transform.scale(
                scale: 1.1,
                child: FittedBox(child: SpiralTreeView(cuts: snowflakePresets[f.preset]!, folds: f.folds, color: f.color.rgb, size: size, animate: false, interactive: false)),
              ),
            )
          : _ShadowedFlake(f, size: size, angle: 10 * math.pi / 180, key: ValueKey('${widget.index}/$_flake')),
    );
    final image = e.image;
    // The flake 66% of the panel; under it, what the panel has left (the gap
    // and the title's drop taken, [_titleMargin] kept clear) for the title.
    final flakeSize = side * .66;
    final titleRoom = side - flakeSize - 6 - _titleDrop - 2 * _titleMargin;
    // A title on two lines may reach up to the panel's middle, over the
    // flake's foot, sitting on the panel's foot.
    final wrapRoom = side / 2 - _titleMargin;
    return Semantics(
      label: tr(e.title),
      button: true,
      child: GestureDetector(
        onTap: widget.onOpen,
        onHorizontalDragStart: (_) => _dragged = 0,
        onHorizontalDragUpdate: (d) => _dragged += d.delta.dx,
        onHorizontalDragEnd: _swiped,
        child: Container(
          width: side,
          height: side,
          decoration: BoxDecoration(
            color: C.night800,
            gradient: switch (_panelShades[e.id]) {
              (final top, final bottom, _, _)? => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
              null => null,
            },
            borderRadius: BorderRadius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (image != null) Positioned.fill(child: Image.asset(image, fit: BoxFit.cover)),
              // The round shade under the flake, centred where the column
              // below puts it.
              if (_panelShades[e.id] case (_, final bottom, _, true))
                Positioned(
                  left: (side - flakeSize * 1.3) / 2,
                  top: side / 2 - (6 + titleRoom + _titleDrop) / 2 - flakeSize * 1.3 / 2,
                  width: flakeSize * 1.3,
                  height: flakeSize * 1.3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [bottom.withValues(alpha: .85), bottom.withValues(alpha: .45), bottom.withValues(alpha: 0)], stops: const [0, .5, 1]),
                    ),
                  ),
                ),
              // The title runs under the arrows, so it gets nearly the whole width.
              // Raised by half the title's drop below, to centre what is drawn.
              Transform.translate(
                offset: const Offset(0, -_titleDrop / 2),
                child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    flake(flakeSize),
                    const SizedBox(height: 6),
                    // The same room in every event's panel, its title at the top: so
                    // the column, and the flake in it, sits the same in them all.
                    SizedBox(
                      height: titleRoom,
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          // On one line as big as the panel's width and the room under
                          // the flake allow, if that is no smaller than its usual size;
                          // else wrapping between words, up to [_wrapGrow] times its
                          // usual size, made smaller if the longest word would not fit
                          // on a line (never broken inside a word), or if two lines
                          // would not fit between the panel's middle and its foot.
                          // Over the style around it, as [EventTitle] draws it, so
                          // what it doesn't set (letter spacing) is measured too.
                          final style = DefaultTextStyle.of(ctx).style.merge(eventTitleStyle(e.loud)), scaler = MediaQuery.textScalerOf(ctx);
                          final line = _lineFit(tr(e.title), style, c.maxWidth, titleRoom, scaler);
                          final wraps = line < style.fontSize!;
                          final big = style.copyWith(fontSize: style.fontSize! * _wrapGrow);
                          final size = wraps ? math.min(_wordsFit(tr(e.title), big, c.maxWidth, scaler), _twoLinesFit(big, wrapRoom, scaler)) : line;
                          // One line at the top of its room under the flake; two
                          // sitting on its foot, reaching up over the flake. Should
                          // the smallest size still not fit, it runs on past the
                          // room rather than being cut off.
                          return OverflowBox(
                            alignment: wraps ? Alignment.bottomCenter : Alignment.topCenter,
                            maxHeight: double.infinity,
                            // Set a little lower than its place in the column, the flake left where it is.
                            child: Transform.translate(
                              offset: const Offset(0, _titleDrop),
                              child: EventTitle(tr(e.title), loud: e.loud, size: size, ink: e.art?.ink ?? EventTitle.defaultInk, fade: _panelShades[e.id]?.$3 ?? e.art?.inkFade),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                ),
              ),
              if (_events.length > 1) ...[
                Positioned(left: 0, child: arrow(-1)),
                Positioned(right: 0, child: arrow(1)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// In an event panel, how far the title is set below its place under the
/// flake, and the room kept clear between it and the panel's edge.
const _titleDrop = 4.0, _titleMargin = 3.0;

/// How much bigger than its usual size an event's title on two lines may be,
/// room allowing.
const _wrapGrow = 1.3;

/// The font size, at most [style]'s, at which two lines of it, as the
/// system's text [scaler] enlarges them, are no taller than [height].
double _twoLinesFit(TextStyle style, double height, TextScaler scaler) {
  var size = style.fontSize!;
  while (size > 8 && 2 * style.height! * scaler.scale(size) > height) {
    size -= .5;
  }
  return size;
}

/// The font size at which [text] in [style], set as [EventTitle] sets it
/// (its words spaced out, a white outline round it), fits on one line in
/// [width] and [height], as the system's text [scaler] will enlarge it.
/// Found in a few steps, Android scaling sizes unevenly.
double _lineFit(String text, TextStyle style, double width, double height, TextScaler scaler) {
  double wide(double size) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style.copyWith(fontSize: size, wordSpacing: size * EventTitle.wordGap)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    // With room for the outline either side.
    final w = p.width + size * EventTitle.outline;
    p.dispose();
    return w;
  }

  final room = width - 6;
  var size = style.fontSize! * 2;
  for (var i = 0; i < 8; i++) {
    final w = wide(size), h = style.height! * scaler.scale(size);
    if (w <= room && h <= height) break;
    size *= math.min(room / w, height / h);
  }
  return size;
}

/// The font size, at most [style]'s, at which every word of [text] fits in
/// [width] (with room for an outline), as the system's text [scaler] will
/// enlarge it. Android scales small text up more than large, so it is found
/// in a few steps rather than by one ratio. Measured in the real face only
/// once it has loaded (see [_EventPanelState.initState]).
double _wordsFit(String text, TextStyle style, double width, TextScaler scaler) {
  double widest(double size) {
    var w = 0.0;
    for (final word in text.split(' ')) {
      final p = TextPainter(text: TextSpan(text: word, style: style.copyWith(fontSize: size)), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
      w = math.max(w, p.width);
      p.dispose();
    }
    return w;
  }

  final room = width - 6;
  var size = style.fontSize!;
  for (var i = 0; i < 8; i++) {
    final w = widest(size);
    if (w <= room) break;
    size *= room / w;
  }
  return size;
}

/// An event's window: its flakes full screen on the event's own [backdrop],
/// two to a row, each over its shadow. Tapping one picks it (popped as the
/// route's result), the button at the top goes back.
abstract class _EventWindow extends StatelessWidget {
  const _EventWindow({required this.title, required this.flakes});
  final String title;
  final List<_EventFlake> flakes;

  /// What the window lies on, filling the screen.
  Widget backdrop(Widget child);

  /// The title, if not the top bar's usual one.
  Widget? heading() => null;

  @override
  Widget build(BuildContext context) {
    return backdrop(SafeArea(
        bottom: false,
        child: Column(children: [
          TopBar(
            left: BarBtn(LucideIcons.arrowLeft, label: tr('back'), onTap: () => Navigator.pop(context)),
            title: title,
            titleLines: 2,
            heading: heading(),
            // As wide as the back button, so the title centres on the screen.
            right: const SizedBox(width: 44),
          ),
          Expanded(
            // Flakes scrolling up fade out under the top bar, rather than being
            // cut off sharp at the list's edge.
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Color(0x00000000), Color(0xFF000000)],
                stops: [0, (_fade / r.height).clamp(0.0, 1.0)],
              ).createShader(r),
              child: GridView.builder(
              padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 14),
              itemCount: flakes.length,
              itemBuilder: (_, i) {
                final f = flakes[i];
                return Semantics(
                  button: true,
                  label: tr('flake_n', {'n': i + 1}),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(context, f),
                    child: LayoutBuilder(
                      builder: (_, c) => Center(child: _ShadowedFlake(f, size: (c.maxWidth * .944).clamp(0, 169.4))),
                    ),
                  ),
                );
              },
            ),
            ),
          ),
        ]),
      ),
    );
  }

  /// How far down from the list's top edge flakes fade in over.
  static const _fade = 24.0;
}

/// An event's flake [size] px across, turned by [angle], over its shadow
/// (cast straight down on the screen, whatever the turn); the player's own
/// for it in its place, if [made].
class _ShadowedFlake extends StatelessWidget {
  const _ShadowedFlake(this.f, {super.key, required this.size, this.angle = 0, this.made});
  final _EventFlake f;
  final double size;
  final double angle;
  final SavedFlake? made;

  @override
  Widget build(BuildContext context) {
    return FlakeShadow(
      size: size,
      child: Transform.rotate(
        angle: angle,
        child: switch (made) {
          final m? => SnowflakeView(cuts: m.cuts, folds: m.folds, color: m.color ?? f.color.rgb, pattern: m.pattern, size: size),
          null => SnowflakeView(preset: f.preset, folds: f.folds, color: f.color.rgb, pattern: f.pattern, size: size),
        },
      ),
    );
  }
}

/// The repeat event's window, on the night sky.
class _RepeatWindow extends _EventWindow {
  const _RepeatWindow({required super.title, required super.flakes});

  @override
  Widget backdrop(Widget child) => SkyBackground(child: child);
}

/// A duel's window (the Halloween event's), on plain lilac: the boss and
/// its flake at the top, a cone gone for each of the event's flakes cut (or,
/// a flake cut in steps, see [snowflakeStages], cut a step further);
/// below, the flakes in a carousel (those cut glowing), the one in the middle
/// picked with a tap; the player's witch at the foot. Cones knocked off since
/// it was last open fade away as it opens, the boss's flake over a dark
/// purple glow that goes with the last of them; then the duel is won (see
/// [_DuelWindowState._showVictory]).
class _DuelWindow extends StatefulWidget {
  const _DuelWindow({required this.id, required this.flakes, required this.boss, required this.art, required this.game});

  /// Its event's id, which its progress is kept under.
  final String id;
  final List<_EventFlake> flakes;
  final _DuelArt art;

  /// The boss's flake, a cone of it for each of [flakes].
  final _EventFlake boss;
  final GameState game;

  @override
  State<_DuelWindow> createState() => _DuelWindowState();
}

class _DuelWindowState extends State<_DuelWindow> with TickerProviderStateMixin {
  /// The flake just done for the first time, by its place among them (see
  /// [GameState.duelFresh]), or −1: it flies at the boss's flake as the window
  /// opens, knocks its cone off, and comes back to its place, glowing.
  late int _fresh;

  /// Opening on the flake just cut, or else the first not cut yet (or the
  /// first, every one cut).
  late final _carousel = PageController(
    viewportFraction: .5,
    initialPage: _fresh >= 0 ? _fresh : math.max(0, widget.flakes.indexWhere((f) => !widget.game.duelHits(widget.id).contains(f.preset))),
  );

  /// The fresh flake's flight: out to the boss's flake, a moment there, back,
  /// and its glow coming up.
  /// 348 ms out, 160 at the flake, 768 back, 192 for the glow.
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 1468));
  static const _arrive = 348 / 1468, _leave = 508 / 1468, _home = 1276 / 1468;

  /// Where the flight runs between: the carousel's middle and the boss's flake.
  final _rootKey = GlobalKey(), _carouselKey = GlobalKey(), _bossKey = GlobalKey();

  /// The cones knocked off since the window was last open, fading away.
  late final _blow = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// The witch's hands swaying gently to and fro, round and round.
  late final _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));

  /// The boss's flake bobbing up and down, round and round, [_bobHeight]
  /// either way; kept at rest, still at its middle, for a still duel (see
  /// [_DuelArt]).
  late final _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  static const _bobHeight = 6.0;

  /// Drives the snow falling past the room's window, for a duel with a sky
  /// behind it (see [_DuelArt]).
  AnimationController? _snow;

  /// How much lower than its place Santa holds the duel's flake.
  static const _santaFlakeDrop = 40.0;

  /// How far up the table's shadow reaches over what is behind it.
  static const _tableShadow = 28.0;

  /// How far above the screen's foot (less its inset) a duel's table ends:
  /// the player's figure's head up over its near edge.
  static const _tableFoot = 120.0;

  /// How far below the safe area's top the table starts.
  static const _tableTop = 250.0;

  /// How far the room behind (see [_DuelArt]) runs on under the table's top.
  static const _roomBelowTable = 30.0;

  /// The screen the window was laid out on, all of it in its units (see
  /// [DesignScale]): its device pixels to the logical pixel (425 dpi), and
  /// its width (1080 device pixels).
  static const _designDpr = 425 / 160, _designWidth = 1080 / _designDpr;

  /// How tall the scene (the table, Santa and the boss's flake across it,
  /// the player's witch and the flakes before her) is on the design screen,
  /// besides its insets: the whole of it, nothing stretching. A shorter
  /// screen gets the window smaller till it fits (see [DesignScale]); a
  /// taller one gets the scene in its middle, the room showing more above
  /// and the floor more below.
  static const _sceneHeight = 840.0;

  /// How wide the player's witch is: most of the design screen's width, a
  /// little less at Christmas, with Santa across the table.
  static const _witch = .9 * _designWidth, _witchAtChristmas = .7 * _designWidth;

  /// The size of the witch's pictures (her and her hand), and of the room's
  /// (see [_DuelArt]), in their own pixels.
  static const _playerSize = Size(801, 544), _roomSize = Size(1345, 974);

  /// The glow behind the flakes cut growing and shrinking, round and round,
  /// by [_pulseScale] of its size either way.
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000))..repeat();
  static const _pulseScale = .06;

  /// How many cones were gone before, and are now.
  late int _before, _hits;

  @override
  void initState() {
    super.initState();
    if (widget.art.roomSky != null) _snow = AnimationController(vsync: this, duration: const Duration(hours: 1))..forward();
    if (!widget.art.still) _bob.repeat();
    // Her hands sway only where she is (see [_witchOff]).
    if (!_witchOff.contains(widget.id)) _sway.repeat();
    final g = widget.game;
    _hits = widget.flakes.where((f) => g.duelHits(widget.id).contains(f.preset)).length;
    _before = math.min(g.duelSeen(widget.id), _hits);
    _markSeen();
    final fresh = g.duelFresh;
    _fresh = fresh?.duel == widget.id ? widget.flakes.indexWhere((f) => f.preset == fresh!.preset) : -1;
    if (fresh?.duel == widget.id) g.duelFresh = null;
    // The cones fall as the flake gets there.
    _fly.addListener(() {
      if (_fly.value >= _arrive && _blow.isDismissed) {
        _strike();
        // Felt as it strikes, if the player wants that.
        if (widget.game.vibration) HapticFeedback.mediumImpact();
      }
    });
    // The carousel locked while a flake is away, and free again after.
    _fly.addStatusListener((_) {
      if (mounted) setState(() {});
    });
    if (_fresh >= 0) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _fly.forward();
      });
    } else if (_before < _hits) {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _strike();
      });
    }
  }

  /// The duel's name, big.
  Widget _duelTitle() => EventTitle(tr(widget.art.title), loud: true, size: _duelTitleSize, maxLines: 1, ink: widget.art.ink, fade: widget.art.inkFade);

  /// The duel's title under the bar: on one line, made smaller (to as little
  /// as [_duelTitleShrink] of its size) if it must; longer than that, onto two
  /// lines down from it, smaller only if a word would not fit on a line. One
  /// full-size line's room: a second line runs on down over what is below,
  /// the boss's flake staying where it is.
  Widget _duelTitleFitted() => SizedBox(
        height: MediaQuery.textScalerOf(context).scale(_duelTitleSize) * eventTitleStyle(true).height!,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: LayoutBuilder(builder: (ctx, c) {
            final text = tr(widget.art.title), scaler = MediaQuery.textScalerOf(ctx);
            // Over the style around it, as [EventTitle] draws it.
            final style = DefaultTextStyle.of(ctx).style.merge(eventTitleStyle(true).copyWith(fontSize: _duelTitleSize));
            final one = math.min(_duelTitleSize, _lineFit(text, style, c.maxWidth, double.infinity, scaler));
            final wraps = one < _duelTitleSize * _duelTitleShrink;
            final size = wraps ? math.min(_duelTitleSize, _wordsFit(text, style, c.maxWidth, scaler)) : one;
            return EventTitle(text, loud: true, size: size, maxLines: wraps ? 2 : 1, ink: widget.art.ink, fade: widget.art.inkFade);
          }),
        ),
      );

  /// The duel's title's size, and the least share of it it shrinks to on one
  /// line before it wraps instead.
  static const _duelTitleSize = 40.0, _duelTitleShrink = .75;

  /// How much of the boss's glow (and its stars) shows: all of it while
  /// cones are left, fading with the last of them, gone once they are; all
  /// of it, always, round a flake cut in steps (see [snowflakeStages]),
  /// whole to the end.
  double get _bossShown => snowflakeStages.containsKey(widget.boss.preset) || _hits < widget.flakes.length ? 1 : (_before < _hits ? 1 - _blow.value : 0);

  /// Whether the duel is over: won, and the win already seen through, its
  /// prize taken (see [_showVictory]), by the time the window opened. Only
  /// then does it show so, the next time round.
  late final bool _over = _hits == widget.flakes.length && _before == _hits;

  /// Marks the cut flakes seen (see [GameState.setDuelSeen]), all but the
  /// last of them while the win is still to be seen through: till then it
  /// plays again on the way back in.
  void _markSeen() => widget.game.setDuelSeen(widget.id, _hits < widget.flakes.length || _over ? _hits : _hits - 1);

  /// A blow lands: the cones it knocks off start to fall; with the last of
  /// them, the duel is won (see [_showVictory]).
  void _strike() {
    _blow.forward();
    if (_hits == widget.flakes.length) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _showVictory();
      });
    }
  }

  /// The glow round the boss's flake ([_DuelArt.bossGlow]), filling its box: growing
  /// and shrinking in step with the flake bobbing, biggest as it rises
  /// highest; as much of it as [_bossShown].
  Widget _bossGlowDisc() => AnimatedBuilder(
        animation: Listenable.merge([_bob, _blow]),
        builder: (_, glow) => Opacity(
          opacity: _bossShown,
          child: Transform.scale(
            // The bob's offset is down at +sin: the glow swells as it goes up.
            scale: 1 - _bossGlowSwell * math.sin(_bob.value * 2 * math.pi),
            child: glow,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [widget.art.bossGlow, widget.art.bossGlow, widget.art.bossGlow.withValues(alpha: 0)],
              stops: const [0, .5, 1],
            ),
          ),
        ),
      );

  /// How far the boss's glow reaches round its flake, as a share of the
  /// flake's size; the same round the carousel's flakes not cut yet.
  static const _bossGlowReach = 226 / 170 * .81;

  /// How big the glow round a flake in the carousel cut already is.
  static const _cutGlow = 226 * .8;

  /// How opaque the boss's glow is round a flake in the carousel not cut
  /// yet: as faint in its middle as the boss's is near its rim.
  static const _waitingGlow = .35;

  /// How far the boss's glow grows and shrinks either way, as a share of its
  /// size.
  static const _bossGlowSwell = .06;

  /// The duel won: the boss's flake, whole and now the player's (kept in the
  /// collection), over the window dimmed; a tap anywhere closes it and the
  /// window both.
  void _showVictory() {
    final b = widget.boss;
    widget.game.keep(SavedFlake(cuts: snowflakePresets[b.preset] ?? const [], folds: b.folds, color: b.color.rgb, pattern: b.pattern, prize: b.preset));
    showGeneralDialog(
      context: context,
      barrierColor: const Color(0xB3101A3F),
      transitionDuration: const Duration(milliseconds: 300),
      transitionBuilder: (_, anim, _, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: .9, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)), child: child),
      ),
      pageBuilder: (ctx, _, _) => Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Closed, the duel is over (see [_over]).
          onTap: () {
            widget.game.setDuelSeen(widget.id, widget.flakes.length);
            Navigator.pop(ctx);
            Navigator.pop(context);
          },
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  EventTitle(tr('duel_won_title'), loud: true, size: 36, maxLines: 1, ink: widget.art.ink, fade: widget.art.inkFade),
                  const SizedBox(height: 8),
                  // From Santa, a gift.
                  Text(tr(widget.art.santa ? 'duel_won_subtitle_santa' : 'duel_won_subtitle'), textAlign: TextAlign.center, style: display(20, color: Colors.white, shadows: drop(3))),
                  const SizedBox(height: 28),
                  FlakeShadow(size: 320, child: SnowflakeView(preset: b.preset, folds: b.folds, color: b.color.rgb, pattern: b.pattern, size: 320)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _carousel.dispose();
    _blow.dispose();
    _sway.dispose();
    _bob.dispose();
    _snow?.dispose();
    _pulse.dispose();
    _fly.dispose();
    super.dispose();
  }

  /// The cones in the order they go: from the bottom up, left then right.
  /// (Segment 0 lies just right of the top crease, the rest clockwise.)
  static const _order = [6, 5, 7, 4, 8, 3, 9, 2, 10, 1, 11, 0];

  Set<int> _cones(int gone) => {for (final i in _order.skip(gone)) i};

  /// The cheat (see [duelCheat]): the next flake not yet cut counts as cut,
  /// and its blow plays as if just cut: the carousel turns to it, and it flies
  /// at the boss's flake. Not while one is flying already.
  void _cheatHit() {
    if (_cheating) return;
    final g = widget.game;
    final next = widget.flakes.indexWhere((f) => !g.duelHits(widget.id).contains(f.preset));
    if (next < 0) return;
    g.duelHit((duel: widget.id, preset: widget.flakes[next].preset));
    g.duelFresh = null;
    // Its glow waits for it to come back.
    _fly.value = 0;
    _blow.value = 0;
    setState(() {
      _fresh = next;
      _before = _hits;
      _hits++;
      _markSeen();
      _cheating = true;
    });
    _carousel.animateToPage(next, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic).then((_) async {
      if (mounted) await _fly.forward(from: 0);
      if (mounted) setState(() => _cheating = false);
    });
  }

  /// A cheat's blow under way, from turning the carousel to the flake's
  /// return: no other till it is done.
  bool _cheating = false;

  /// While a flake flies (or the cheat sends one), the carousel stays still.
  bool get _locked => _cheating || _fly.isAnimating;

  /// The middle of [key]'s box, in the window's frame.
  Offset? _centreOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?, root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || root == null || !box.hasSize) return null;
    return root.globalToLocal(box.localToGlobal(box.size.center(Offset.zero)));
  }

  /// The fresh flake in flight, over everything (taking no touches).
  Widget _flight() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _fly,
          builder: (_, _) {
            final v = _fly.value;
            // A still duel's flake stays put: its flight only times the blow.
            if (widget.art.still || _fresh < 0 || v <= 0 || v >= _home) return const SizedBox.shrink();
            final from = _centreOf(_carouselKey), to = _centreOf(_bossKey);
            if (from == null || to == null) return const SizedBox.shrink();
            // Out, setting off gently and quickening to the strike, spinning;
            // a moment at the flake; back, easing.
            final out = Curves.easeInSine.transform((v / _arrive).clamp(0.0, 1.0));
            final back = Curves.easeOutCubic.transform(((v - _leave) / (_home - _leave)).clamp(0.0, 1.0));
            final at = v < _leave ? Offset.lerp(from, to, out)! : Offset.lerp(to, from, back)!;
            final there = v < _leave ? out : 1 - back;
            const size = 170.0;
            return Stack(children: [
              Positioned(
                left: at.dx - size / 2,
                top: at.dy - size / 2,
                child: Transform.rotate(
                  angle: there * math.pi,
                  child: Transform.scale(scale: 1 - .45 * there, child: _ShadowedFlake(widget.flakes[_fresh], size: size, made: widget.game.duelMade(widget.id, widget.flakes[_fresh].preset))),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  /// How far the duel has got: a white pill filling up (in the art's bar
  /// colours, top to bottom, or its ink) as the cones fall, the count of
  /// flakes cut in its middle.
  Widget _progressBar() => AnimatedBuilder(
        animation: _blow,
        builder: (_, _) {
          final n = widget.flakes.length;
          final done = _before + (_hits - _before) * Curves.easeOut.transform(_blow.value);
          final fill = widget.art.barFade;
          return Container(
            height: 48,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x33101A3F), offset: Offset(0, 3))],
            ),
            child: Stack(alignment: Alignment.center, children: [
              // A pill as tall as the inside, its rounded front end at the
              // count, coming out from under the white rim at the left (its
              // back end there, hidden): kept to the inside, so even a little
              // of it shows rounded only where it should be.
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LayoutBuilder(builder: (_, box) {
                    final h = box.maxHeight;
                    return Stack(clipBehavior: Clip.none, children: [
                      Positioned(
                        left: -h,
                        top: 0,
                        bottom: 0,
                        width: h + (n == 0 ? 0 : done / n) * box.maxWidth,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fill == null ? widget.art.ink : null,
                            gradient: fill == null ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fill.$1, fill.$2]),
                            borderRadius: BorderRadius.circular(h / 2),
                          ),
                        ),
                      ),
                    ]);
                  }),
                ),
              ),
              EventTitle('$_hits/$n', loud: true, size: 28, maxLines: 1, ink: widget.art.ink),
            ]),
          );
        },
      );

  /// One picture of the room behind (see [_DuelArt]), [tableTop] down the
  /// screen being the table's top, [padTop] the screen's inset there: a
  /// pixel of it to a pixel of the design screen (see [_designDpr]), so in
  /// step with the rest of the window, its top middle at the screen's and
  /// what overruns cut off, as on a screen of the scene's own height (see
  /// [_sceneHeight]). A screen wider than it, or taller (the scene lower,
  /// more room above it), gets it enlarged, about the line along the table,
  /// to fill that rather than leave gaps.
  Widget _roomLayer(String asset, double tableTop, double padTop) => Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: tableTop + _roomBelowTable,
        child: IgnorePointer(
          child: ClipRect(
            child: LayoutBuilder(builder: (_, c) {
              final w = _roomSize.width / _designDpr, h = _roomSize.height / _designDpr;
              // How much of it shows down to the table on a screen no taller
              // than the scene; and how much bigger to make it here.
              final shown = padTop + _tableTop + _roomBelowTable;
              final k = math.max(1.0, math.max(c.maxWidth / w, c.maxHeight / shown));
              return Stack(children: [
                Positioned(
                  left: (c.maxWidth - w * k) / 2,
                  top: c.maxHeight - shown * k,
                  width: w * k,
                  height: h * k,
                  child: Image.asset(asset, fit: BoxFit.fill),
                ),
              ]);
            }),
          ),
        ),
      );

  /// The window laid out as on the screen it was designed on, scaled to
  /// this one (see [DesignScale]): the same size in device pixels on any
  /// screen 1080 across, smaller if the screen is too short or narrow for it.
  /// Wider, the table and what is under it run on out to its sides.
  @override
  Widget build(BuildContext context) => DesignScale(designDpr: _designDpr, width: _designWidth, height: _sceneHeight, child: Builder(builder: _window));

  Widget _window(BuildContext context) {
    final boss = widget.boss;
    final pad = MediaQuery.paddingOf(context);
    // Cut in steps (see [snowflakeStages]): whole, cut as far as [hits]
    // have got it; else its cones, those left after [hits].
    final stages = snowflakeStages[boss.preset];
    Widget bossFlake(int hits, double size) {
      if (stages != null) {
        final stage = (hits * stages.length / widget.flakes.length).ceil();
        return SnowflakeView(cuts: stage == 0 ? const [] : stages[stage - 1], folds: boss.folds, color: boss.color.rgb, pattern: boss.pattern, size: size);
      }
      return SnowflakeView(preset: boss.preset, folds: boss.folds, color: boss.color.rgb, pattern: boss.pattern, size: size, segments: _cones(hits));
    }
    final santa = widget.art.santa;
    // The table's top, down the screen, and Santa's above it, the table over his belt.
    // On a screen taller than the scene, how far it is moved down to stand
    // in the middle (see [_sceneHeight]); and so the table's foot up.
    final drop = math.max(0.0, (MediaQuery.sizeOf(context).height - pad.vertical - _sceneHeight) / 2);
    final tableTop = pad.top + drop + _tableTop, santaTop = tableTop - _Santa.tableAt, tableFoot = pad.bottom + drop + _tableFoot;
    final witch = santa ? _witchAtChristmas : _witch;
    return ColoredBox(
      color: widget.art.bg,
      child: Stack(key: _rootKey, children: [
        // Furthest back: the room, from the top of the screen down to just
        // past the table's top; its window's sky behind it, snow falling
        // between the two (see [_roomLayer]).
        if (widget.art.roomSky case final sky?) _roomLayer(sky, tableTop, pad.top),
        if (_snow case final snow?)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: tableTop + _roomBelowTable,
            child: ClipRect(child: RepaintBoundary(child: Snowfall(ticker: snow, hazeHeight: 0, hazeFade: 1, drift: () => Offset.zero))),
          ),
        if (widget.art.room case final room?) _roomLayer(room, tableTop, pad.top),
        // Behind it all: Santa, the table over his lower half.
        if (santa) Positioned(left: 0, right: 0, top: santaTop, height: _Santa.height, child: const IgnorePointer(child: _Santa())),
        // A light shadow the table casts back up over Santa and the room,
        // darkest at its edge.
        if (widget.art.table != null)
          Positioned(
            left: 0,
            right: 0,
            top: tableTop - _tableShadow,
            height: _tableShadow,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x40000000)]),
                ),
              ),
            ),
          ),
        if (widget.art.table case final table?)
          Positioned(left: 0, right: 0, top: tableTop, bottom: tableFoot, child: IgnorePointer(child: _Table(table))),
        // Its front, under its near edge right across and down off the screen,
        // behind the player.
        if (widget.art.table case final table?)
          Positioned(left: 0, right: 0, bottom: 0, height: tableFoot, child: IgnorePointer(child: CustomPaint(painter: _TableFrontPainter(table)))),
        SafeArea(
          bottom: false,
          child: Column(children: [
            // Up top, between the back button and its match: how far the duel
            // has got (the flakes cut of all of them), filling up as the cones
            // fall; the count in its middle. The duel's name under it, big.
            TopBar(
              left: BarBtn(LucideIcons.arrowLeft, label: tr('back'), onTap: () => Navigator.pop(context)),
              title: tr(widget.art.title),
              // Once the duel is over (see [_over]), the duel's name in its place.
              heading: _over ? FittedBox(fit: BoxFit.scaleDown, child: _duelTitle()) : _progressBar(),
              // Testing: the duel afresh (see [duelReset]), its window closed
              // to open again from the start.
              right: duelReset
                  ? BarBtn(LucideIcons.rotateCcw, label: tr('debug_reset'), onTap: () {
                      widget.game.resetDuel(widget.id);
                      Navigator.pop(context);
                    })
                  : const SizedBox(width: 44),
            ),
            // Gone up top once the duel is over, its room kept (so the rest
            // stays put) for saying so: in white, or on a light window in the
            // title's ink.
            Padding(
              padding: const EdgeInsets.fromLTRB(screenPad, 2, screenPad, 0),
              child: Stack(alignment: Alignment.center, children: [
                Visibility.maintain(visible: !_over, child: _duelTitleFitted()),
                if (_over) FittedBox(fit: BoxFit.scaleDown, child: Text(tr('event_completed'), maxLines: 1, style: display(34, color: widget.art.bg.computeLuminance() > .5 ? widget.art.ink : Colors.white, height: 1.1).copyWith(fontStyle: FontStyle.italic))),
              ]),
            ),
            // Down with the table (see [drop]).
            SizedBox(height: drop),
            // The boss and its flake, its cones its life.
            SizedBox(
              height: 300,
              child: LayoutBuilder(builder: (_, c) {
                // A tenth bigger at Christmas, Santa holding it out.
                final size = math.min(204.0, c.maxWidth * .5) * (santa ? 1.1 : 1);
                // Its glow free to spill out past the bottom.
                return Stack(clipBehavior: Clip.none, children: [
                  // The boss in the middle; its flake held before it, low and a
                  // little to the right, like a shield.
                  if (widget.art.boss case final boss?)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: 240,
                      child: Image.asset(boss, fit: BoxFit.contain),
                    ),
                  Positioned(
                    // Santa (drawn behind) holds it right before him, in the middle.
                    left: (c.maxWidth - size) / 2 + (santa ? 0 : c.maxWidth * .16),
                    // Room below for it to bob down into; held a little lower by Santa.
                    bottom: _bobHeight - (santa ? _santaFlakeDrop : 0),
                    // Bobbing gently up and down, round and round; the flight
                    // aims at it wherever it is.
                    child: AnimatedBuilder(
                      animation: _bob,
                      builder: (_, child) => Transform.translate(
                        offset: Offset(0, _bobHeight * math.sin(_bob.value * 2 * math.pi)),
                        child: child,
                      ),
                      child: Stack(clipBehavior: Clip.none, children: [
                      // Over its glow.
                      Positioned.fill(
                        left: -size * (_bossGlowReach - 1) / 2,
                        top: -size * (_bossGlowReach - 1) / 2,
                        right: -size * (_bossGlowReach - 1) / 2,
                        bottom: -size * (_bossGlowReach - 1) / 2,
                        child: IgnorePointer(child: _bossGlowDisc()),
                      ),
                      // Little stars flying off it, going with its glow.
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _blow,
                            builder: (_, sparks) => Opacity(opacity: _bossShown, child: sparks),
                            child: Center(child: Sparks(color: widget.art.bossGlow, size: size)),
                          ),
                        ),
                      ),
                      GestureDetector(
                        key: _bossKey,
                        onTap: duelCheat ? _cheatHit : null,
                        child: FlakeShadow(
                          size: size,
                          child: AnimatedBuilder(
                            animation: _blow,
                            builder: (_, _) {
                              // Struck: knocked up and to the right, then bouncing
                              // back, dying away.
                              final t = _blow.isAnimating ? _blow.value : 0.0;
                              final kick = math.sin(t * 3 * math.pi) * math.pow(1 - t, 2);
                              return Transform.translate(
                                offset: Offset(.6, -1) * (12 * kick),
                                child: Transform.scale(
                                  scale: 1 + .05 * kick,
                                  child: Stack(children: [
                                    bossFlake(_hits, size),
                                    // Cut in steps: as it was, fading to show the new
                                    // cuts. Else the cones just knocked off, fading.
                                    if (_hits > _before)
                                      Opacity(
                                        opacity: 1 - _blow.value,
                                        child: stages != null
                                            ? bossFlake(_before, size)
                                            : SnowflakeView(preset: boss.preset, folds: boss.folds, color: boss.color.rgb, pattern: boss.pattern, size: size, segments: {for (final i in _order.sublist(_before, _hits)) i}),
                                      ),
                                  ]),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      ]),
                    ),
                  ),
                ]);
              }),
            ),
            const Spacer(),
            EventTitle(tr('pick_flake'), loud: true, size: 24, maxLines: 2, ink: widget.art.ink),
            const SizedBox(height: 8),
            // The flakes, the one in the middle picked with a tap, the others
            // brought there by a swipe or a tap.
            SizedBox(
              key: _carouselKey,
              height: 200,
              // Still while a flake flies (or the cheat turns it to one): its
              // touches held off, not its physics swapped (which would start its
              // scroll position afresh, the flakes' sizes jumping).
              child: AbsorbPointer(
                absorbing: _locked,
                child: PageView.builder(
                controller: _carousel,
                itemCount: widget.flakes.length,
                itemBuilder: (_, i) {
                  final f = widget.flakes[i];
                  final cut = widget.game.duelHits(widget.id).contains(f.preset);
                  // The fresh flake: away while in flight, its glow coming up
                  // once back.
                  final fresh = i == _fresh;
                  return AnimatedBuilder(
                    animation: Listenable.merge([_carousel, _fly]),
                    builder: (_, child) {
                      // Smaller away from the middle.
                      final page = _carousel.hasClients && _carousel.position.haveDimensions ? _carousel.page ?? 0.0 : _carousel.initialPage.toDouble();
                      final d = (page - i).abs().clamp(0.0, 1.0);
                      final away = fresh && !widget.art.still && _fly.value > 0 && _fly.value < _home;
                      return Opacity(opacity: away ? 0 : 1, child: Transform.scale(scale: 1 - .3 * d, child: child));
                    },
                    child: Semantics(
                      button: true,
                      label: tr('flake_n', {'n': i + 1}),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if ((_carousel.page ?? 0).round() == i) {
                            Navigator.pop(context, f);
                          } else {
                            _carousel.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
                          }
                        },
                        child: Center(
                          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                            // Its glow behind it, a disc fading out at its rim (a
                            // gradient, as cheap as a fill, not a blur). Cut already
                            // (still to be cut again, for no harm): soft, in the glow's
                            // colour, gently growing and shrinking, round and round,
                            // little stars flying off it. Not cut yet: the boss's glow,
                            // as big round it as round the boss's flake, but still and
                            // faint (see [_waitingGlow]). Just cut, the one fades into
                            // the other as the flake comes home.
                            AnimatedBuilder(
                              animation: Listenable.merge([_fly, _pulse]),
                              builder: (_, _) {
                                final lit = !cut ? 0.0 : fresh && !_fly.isCompleted ? ((_fly.value - _home) / (1 - _home)).clamp(0.0, 1.0) : 1.0;
                                return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                                  // Keyed, so the stars keep flying as the others come and go.
                                  if (lit < 1)
                                    Opacity(
                                      key: const ValueKey('waiting'),
                                      opacity: 1 - lit,
                                      child: Container(
                                        width: 170 * _bossGlowReach,
                                        height: 170 * _bossGlowReach,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              widget.art.bossGlow.withValues(alpha: _waitingGlow),
                                              widget.art.bossGlow.withValues(alpha: _waitingGlow),
                                              widget.art.bossGlow.withValues(alpha: 0),
                                            ],
                                            stops: const [0, .5, 1],
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (lit > 0)
                                    Opacity(
                                      key: const ValueKey('cut'),
                                      opacity: lit,
                                      child: Transform.scale(
                                        scale: 1 + _pulseScale * math.sin(_pulse.value * 2 * math.pi),
                                        child: Container(
                                          width: _cutGlow,
                                          height: _cutGlow,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: RadialGradient(
                                              colors: [widget.art.glow, widget.art.glow, widget.art.glow.withValues(alpha: 0)],
                                              stops: const [0, .5, 1],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (lit > 0) Opacity(key: const ValueKey('sparks'), opacity: lit, child: Sparks(color: widget.art.glow, size: 170)),
                                ]);
                              },
                            ),
                            // The player's own for it, once done.
                            _ShadowedFlake(f, size: 170, made: widget.game.duelMade(widget.id, f.preset)),
                          ]),
                        ),
                      ),
                    ),
                  );
                },
              ),
              ),
            ),
            // Room for the witch's hat under the flakes.
            SizedBox(height: pad.bottom + drop + (santa ? 150 : 190)),
          ]),
        ),
        // The player's witch, at the foot of the screen, over the carousel
        // (taking no touches), in the middle (smaller at Christmas, with Santa
        // across the table: its head up over the table's near edge). Up with
        // the table's foot (see [drop]), her body running on down to the
        // screen's foot below her picture. Not in a duel she is off in (see
        // [_witchOff]), her room kept.
        if (!_witchOff.contains(widget.id))
          Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              heightFactor: 1,
              child: SizedBox(
              width: witch,
              height: witch * _playerSize.height / _playerSize.width + drop,
              child: Stack(children: [
              // The hands, the one picture (the right hand) and its mirror for the
              // left, each turning a little about its shoulder (at the picture's
              // foot): the two in mirror, swaying apart and together; behind the
              // witch.
              for (final mirrored in const [true, false])
                Transform.flip(
                  flipX: mirrored,
                  child: AnimatedBuilder(
                    animation: _sway,
                    builder: (_, child) => Transform.rotate(
                      angle: _swayAngle * math.sin(_sway.value * 2 * math.pi),
                      alignment: _shoulder,
                      child: child,
                    ),
                    child: Image.asset(widget.art.hand, fit: BoxFit.fitWidth),
                  ),
                ),
              // Her picture's last row drawn on down, its pixels' colours
              // straight below them.
              Positioned.fill(
                child: Image.asset(
                  widget.art.player,
                  fit: BoxFit.fill,
                  scale: _playerSize.width / witch,
                  centerSlice: Rect.fromLTWH(0, (_playerSize.height - 1) * witch / _playerSize.width, witch, witch / _playerSize.width),
                ),
              ),
              ]),
            ),
            ),
          ),
        ),
        _flight(),
      ]),
    );
  }

  /// Where the hand's picture meets the witch's shoulder, which it turns about.
  static const _shoulder = Alignment(.75, 1);

  /// How far the hands sway either way: 3°.
  static const _swayAngle = 3 * math.pi / 180;
}

/// A chevron pointing left (`step` −1) or right (+1), red on a white halo
/// like the cut lines on the board.
class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.step);
  final int step;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final dx = 4.5 * step, dy = 8.0;
    final path = Path()
      ..moveTo(c.dx - dx, c.dy - dy)
      ..lineTo(c.dx + dx, c.dy)
      ..lineTo(c.dx - dx, c.dy + dy);
    Paint line(double w, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas.drawPath(path, line(7, Colors.white));
    canvas.drawPath(path, line(3.5, C.berry600));
  }

  @override
  bool shouldRepaint(_ChevronPainter o) => o.step != step;
}

/// Gives [child] a light bounce whenever [value] changes: up a little, and
/// springing back.
class _Bounce extends StatefulWidget {
  const _Bounce({required this.value, required this.child});
  final Object value;
  final Widget child;

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  late final _scale = _anim.drive(TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.25).chain(CurveTween(curve: Curves.easeOut)), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.25, end: 1.0).chain(CurveTween(curve: Curves.easeOutBack)), weight: 65),
  ]));

  @override
  void didUpdateWidget(_Bounce old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.child);
}

/// The pieces the last cut weighed (see [detachReadout]), a line each: its
/// share of the wedge, times how often it shows unfolded in one piece, the
/// weight that makes, and the edge the earlier cuts gave it; those that fell in red, the one that stayed in green.
class _WeighingReadout extends StatelessWidget {
  const _WeighingReadout(this.weighing);
  final ({List<Cut> cuts, List<PieceWeight> fell, PieceWeight? kept}) weighing;

  @override
  Widget build(BuildContext context) {
    Widget line(PieceWeight w, Color color) => Text(
          '${w.share.toStringAsFixed(1)}% ×${w.times} = ${(w.share * w.times).toStringAsFixed(1)} · ✂ ${w.edge.toStringAsFixed(2)}',
          style: display(13, weight: FontWeight.w700, color: color),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final w in weighing.fell) line(w, const Color(0xFFE0405E)),
      if (weighing.kept case final k?) line(k, const Color(0xFF1E9E4F)),
    ]);
  }
}

/// Santa (his picture, [_asset]) behind the table, waving, scissors in hand,
/// [width] across and centred: the table (its top [tableAt] down from his)
/// hiding his lower half.
class _Santa extends StatelessWidget {
  const _Santa();

  static const _asset = 'assets/Christmas/Christmas_Event_Santa.png';

  /// His size on the screen, as the picture's (995 × 823 px).
  static const width = 240.0, height = width * 823 / 995;

  /// How far down from his top the table starts: across his tummy, his
  /// hands up over it, clear of the duel's name.
  static const tableAt = height * .72;

  @override
  Widget build(BuildContext context) => Center(child: Image.asset(_asset, width: width, height: height, fit: BoxFit.contain));
}

/// A duel's table, of [color], across the window: a lighter top edge, a dark
/// line under it, and a few faint lines of grain.
class _Table extends StatelessWidget {
  const _Table(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _TablePainter(color), size: Size.infinite);
}

/// What is under a table's top: a solid front right across its box, in the
/// table's colour in shade, a band darker still up under the top, in its
/// shadow, edged sharp.
class _TableFrontPainter extends CustomPainter {
  const _TableFrontPainter(this.color);
  final Color color;

  /// How dark the band of shadow under the top is (towards black, as the
  /// shade lower down is .42), and how deep it is.
  static const _underTop = .55, _shadow = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Color.lerp(color, Colors.black, .42)!);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, math.min(_shadow, size.height)), Paint()..color = Color.lerp(color, Colors.black, _underTop)!);
  }

  @override
  bool shouldRepaint(_TableFrontPainter old) => old.color != color;
}

class _TablePainter extends CustomPainter {
  const _TablePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final edge = Color.lerp(color, Colors.black, .35)!;
    final grain = Paint()
      ..color = edge.withValues(alpha: .25)
      ..strokeWidth = 2;
    for (var y = 48.0; y < h - _front; y += _plank) {
      canvas.drawLine(Offset(0, y), Offset(w, y), grain);
    }
    // Its near edge, the player's side: the top's rim catching the light,
    // the board's thickness in shade under it.
    canvas.drawRect(Rect.fromLTWH(0, h - _front, w, _front), Paint()..color = Color.lerp(color, Colors.black, .28)!);
    canvas.drawRect(Rect.fromLTWH(0, h - _front - _rim, w, _rim), Paint()..color = Color.lerp(color, Colors.white, .2)!);
  }

  /// How thick the table's near edge shows, and its lit rim above that.
  static const _front = 22.0, _rim = 4.0;

  /// How wide each of the top's boards is, between the grain lines.
  static const _plank = 56.0;

  @override
  bool shouldRepaint(_TablePainter old) => old.color != color;
}

/// The spiral tree cut on the board (see [SpiralTreeView]): to look at and
/// turn, then to put on its hill or cut another (the panel's main button),
/// or back to the board as it was.
class _SpiralTreeScreen extends StatefulWidget {
  const _SpiralTreeScreen({required this.game, required this.tree, required this.paper, required this.topper, required this.action, required this.onAction});
  final GameState game;

  /// The tree, already in the event's collection (see [GameState.addTree]).
  final SavedFlake tree;
  final Paper paper;

  /// What tops the tree: its hill's (see [treeHills]), if cut for one.
  final String? topper;

  /// The panel's main button: [action] its word, [onAction] what it does.
  final String action;
  final VoidCallback onAction;

  @override
  State<_SpiralTreeScreen> createState() => _SpiralTreeScreenState();
}

/// The panel under the tree as under an unfolded flake (see [RevealScreen]):
/// the main button; back to the board; the collection's heart, which takes
/// the tree out of it again and puts it back.
class _SpiralTreeScreenState extends State<_SpiralTreeScreen> {
  bool _saved = true;

  void _toggleSaved() {
    final g = widget.game;
    if (_saved) {
      g
        ..deleteTree(widget.tree)
        ..forgetDeletedTree();
    } else {
      g.addTree(widget.tree);
    }
    setState(() => _saved = !_saved);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return SkyBackground(
      child: SafeArea(
        child: Stack(children: [
          // The tree over the panel: sized for the room above it (its size
          // below), but centred a little lower, nearer the panel.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 190,
            child: Center(
              child: SpiralTreeView(
                cuts: widget.tree.cuts,
                folds: widget.tree.folds,
                color: widget.paper.color,
                pattern: widget.paper.pattern,
                size: math.min(size.width * .72, (size.height - 230) * .45),
                topper: widget.topper,
              ),
            ),
          ),
          // Share, at the right of a top bar laid out empty, as on the reveal
          // screen.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: TopBar(
              left: const SizedBox(width: 44),
              title: '',
              right: Builder(
                builder: (ctx) => BarBtn(
                  LucideIcons.share2,
                  label: tr('share'),
                  onTap: () => shareTree(ctx, cuts: widget.tree.cuts, folds: widget.tree.folds, color: widget.paper.color, pattern: widget.paper.pattern, topper: widget.topper),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 12,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Motion.pop,
              builder: (_, v, child) => Opacity(
                opacity: v,
                child: Transform.scale(scale: .6 + .4 * Motion.bounce.transform(v), child: child),
              ),
              child: Center(
                child: DsDialog(
                  title: tr('great'),
                  actions: [
                    Btn(widget.action, block: true, onTap: widget.onAction),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Btn(tr('back'), variant: Variant.light, onTap: () => Navigator.of(context).pop()),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Btn(
                          _saved ? tr('in_collection') : tr('to_collection'),
                          variant: Variant.secondary,
                          icon: _saved ? Icons.favorite : LucideIcons.heart,
                          iconColor: _saved ? C.berry600 : null,
                          block: true,
                          onTap: _toggleSaved,
                        ),
                      ),
                    ]),
                  ],
                  // No words: the tree says it.
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
