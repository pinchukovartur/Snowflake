import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ads.dart';
import 'app_state.dart';
import 'l10n.dart';
import 'rate_us/rate_us.dart';
import 'screens/cut_screen.dart';
import 'shop.dart';
import 'screens/flake_screen.dart';
import 'screens/gallery_screen.dart';
import 'screens/home_screen.dart';
import 'screens/reveal_screen.dart';
import 'screens/trees_screen.dart';
import 'snowflake/geometry.dart';
import 'snowflake/svg_flakes.dart';
import 'sound.dart';
import 'theme/tokens.dart';
import 'widgets/tree_toppers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The fonts' faces are in the game (assets/google_fonts): never fetched,
  // so the very first launch, offline or not, shows them, and a face not
  // used before doesn't come in late. One missing there is an error in a
  // debug build, not a quiet download.
  GoogleFonts.config.allowRuntimeFetching = false;
  // Their licences (SIL OFL), in the app's licences.
  LicenseRegistry.addLicense(() async* {
    for (final font in const ['Rubik', 'Nunito']) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('assets/google_fonts/OFL-$font.txt'));
    }
  });
  final prefs = await SharedPreferences.getInstance();
  await loadLocalization(prefs.getString(GameState.kLanguage));
  await loadSvgFlakes();
  await loadPaperTextures();
  await loadTopperImages();
  await Sfx.init();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  // Event prizes in the collection restored as the game has them now.
  SavedFlake.prizes = eventPrize;
  final game = GameState(prefs);
  // Prices and purchases made before come in when the store answers.
  Shop.instance.init(game);
  RateUs.instance = RateUs(prefs);
  // Ads come up in the background; nothing waits on them. Any purchase
  // turns interstitials off, as the shop says; and there are none before
  // the game has asked to be rated (see [RateUs]).
  Ads.instance.noInterstitials = () => game.boughtAny || !RateUs.instance.adsAllowed;
  unawaited(Ads.instance.init());
  runApp(SnowflakeApp(game: game));
}

class SnowflakeApp extends StatefulWidget {
  const SnowflakeApp({super.key, required this.game});
  final GameState game;

  @override
  State<SnowflakeApp> createState() => _SnowflakeAppState();
}

class _SnowflakeAppState extends State<SnowflakeApp> {
  GameState get game => widget.game;

  @override
  void initState() {
    super.initState();
    L10n.language.addListener(_relabel);
  }

  @override
  void dispose() {
    L10n.language.removeListener(_relabel);
    super.dispose();
  }

  /// A new language: every widget builds again where it is — the screen,
  /// its state and an open dialog stay, only their texts change.
  void _relabel() {
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (_) => tr('app_title'),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: C.night800, brightness: Brightness.dark),
        scaffoldBackgroundColor: C.night800,
      ),
      home: GameShell(game: game),
    );
  }
}

enum Screen { home, cut, reveal, gallery, flake, trees }

/// Router + game state, mirrors ui_kits/app/App.jsx.
class GameShell extends StatefulWidget {
  const GameShell({super.key, required this.game});
  final GameState game;

  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  late final _game = widget.game;
  /// The first launch opens straight on the cut board, and so does each till
  /// the tutorial is through (see [firstCutTutorial] and the steps after it).
  late Screen _screen = _game.tutorialSeen(firstUnfoldTutorial) ? Screen.home : Screen.cut;

  /// A flake to hang on reaching the home screen (see [HomeScreen.arriving]).
  SavedFlake? _toHang;

  /// The home screen, asked first about the back button (see [HomeScreenState.handleBack]).
  final _homeKey = GlobalKey<HomeScreenState>();
  final _cutKey = GlobalKey<CutScreenState>();

  /// The collection flake open on its own.
  SavedFlake? _shownFlake;

  /// Where the window was left for [_shownFlake], when opened from the
  /// collection over it rather than the collection screen: back goes there.
  WindowBack? _shownFrom;

  /// The window to come back to on reaching the home screen (see [HomeScreen.back]).
  WindowBack? _backTo;
  int _runKey = 0;
  var _session = CutSession();
  List<Cut> _cuts = const [];
  int _folds = 6;
  Paper _paper = const Paper();

  /// The second tutorial, after the cutting one: an arrow on the first
  /// unfolded flake's card to "to the collection", saving it opening the
  /// window, where it is to be hung (see [firstWindowTutorial]); then an arrow
  /// to the collection, which says what it is for, and on to cutting (see
  /// [firstCollectionTutorial]).
  bool get _saveArrow => _game.tutorialSeen(firstUnfoldTutorial) && !_game.tutorialSeen(firstWindowTutorial) && !_game.lastSaved;

  /// The flake just saved in the tutorial, a moment's wait ([_toWindowWait])
  /// on its card before the window: the card still held as in the tutorial
  /// meanwhile.
  bool _toWindow = false;
  static const _toWindowWait = Duration(milliseconds: 200);

  /// The window tutorial, once there is a flake in the collection to hang.
  bool get _windowTutorial =>
      _game.tutorialSeen(firstUnfoldTutorial) && !_game.tutorialSeen(firstWindowTutorial) && _game.saved.isNotEmpty;

  /// The collection's part of it: the arrow at the home screen's
  /// collection button, and the collection's bubble.
  bool get _collectionTutorial => _game.tutorialSeen(firstWindowTutorial) && !_game.tutorialSeen(firstCollectionTutorial);

  void _finishCollectionTutorial() {
    _game.markTutorialSeen(firstCollectionTutorial);
    _newFlake();
  }

  /// The duel's flake on show unfolded, if it is one: its blow
  /// lands with "Done", not on going back to it.
  DuelHit? _duelFlake;


  void _go(Screen s) => setState(() {
        // Leaving the collection (not for one of its flakes): a deletion can
        // no longer be undone.
        if (s != Screen.gallery && s != Screen.flake) _game.forgetDeleted();
        _screen = s;
      });

  /// Opens the cut board with a fresh flake, folded like the last one (or
  /// readies one, going to [to] instead); the flake just done, if a duel's,
  /// strikes its boss.
  void _newFlake([Screen to = Screen.cut]) => setState(() {
        if (_duelFlake case final f?) _game.duelHit(f, made: SavedFlake(cuts: _cuts, folds: _folds, color: _paper.color, pattern: _paper.pattern));
        _duelFlake = null;
        _runKey++;
        _session = CutSession()..folds = _session.folds;
        _screen = to;
      });

  /// "Done" on the reveal: the store's rate window if it is due (see
  /// [RateUs]), else an interstitial if one is due (see
  /// [Ads.maybeShowInterstitial]); then a new flake.
  Future<void> _revealDone() async {
    if (_leavingReveal) return;
    _leavingReveal = true;
    try {
      if (!await RateUs.instance.maybeAsk()) await Ads.instance.maybeShowInterstitial();
    } finally {
      _leavingReveal = false;
    }
    if (mounted && _screen == Screen.reveal) _newFlake();
  }

  /// Set while "done" waits on an interstitial, so a second tap does nothing.
  bool _leavingReveal = false;

  void _back() {
    switch (_screen) {
      case Screen.home:
        // The collection open over the window closes first.
        if (_homeKey.currentState?.handleBack() ?? false) return;
        // Back out of the window tutorial skips it, rather than leaving the game.
        if (_windowTutorial) return _game.markTutorialSeen(firstWindowTutorial);
        SystemNavigator.pop();
      case Screen.reveal:
        _go(Screen.cut);
      case Screen.flake:
        _flakeBack();
      case Screen.cut:
        // A tree being cut: back to the tree event's window.
        if (_cutKey.currentState?.handleBack() ?? false) return;
        // Home locked till the first cut: back leaves the game, as from home.
        _game.tutorialSeen(firstUnfoldTutorial) ? _go(Screen.home) : SystemNavigator.pop();
      case Screen.gallery:
        _collectionTutorial ? _finishCollectionTutorial() : _go(Screen.home);
      case Screen.trees:
        _go(_treesFrom);
    }
  }

  /// Where the tree event's window was opened from, to go back to.
  Screen _treesFrom = Screen.home;

  void _openTrees() {
    _treesFrom = _screen == Screen.cut ? Screen.cut : Screen.home;
    _go(Screen.trees);
  }

  /// Off to the Christmas duel's window, from its button at home.
  void _openSanta() {
    _session.santaPending = true;
    _go(Screen.cut);
  }

  /// Off to cut a tree: for hill [slot], or for none (endless).
  void _cutTree(int? slot) {
    _session.spiralSlot = slot;
    _session.spiralPending = true;
    _go(Screen.cut);
  }

  /// Back from the flake on its own: to the window it was opened from, as it
  /// was left, or else to the collection.
  void _flakeBack() {
    if (_shownFrom case final from?) {
      _backTo = from;
      _go(Screen.home);
    } else {
      _go(Screen.gallery);
    }
  }

  @override
  void dispose() {
    _game.dispose();
    super.dispose();
  }

  Widget _view() {
    switch (_screen) {
      case Screen.home:
        return HomeScreen(
          key: _homeKey,
          game: _game,
          // Picks up the unfinished flake, if any: leaving for the home screen keeps it.
          onPlay: () => _go(Screen.cut),
          onGallery: () => _go(Screen.gallery),
          onTrees: _openTrees,
          onSanta: _openSanta,
          arriving: _toHang,
          back: _backTo,
          onArrived: () => _toHang = _backTo = null,
          onTutorialDone: _windowTutorial ? () => _game.markTutorialSeen(firstWindowTutorial) : null,
          collectionArrow: _collectionTutorial,
          onView: (f, from) {
            _shownFlake = f;
            _shownFrom = from;
            _go(Screen.flake);
          },
        );
      case Screen.cut:
        return CutScreen(
          key: _cutKey,
          game: _game,
          session: _session,
          onHome: () => _go(Screen.home),
          onTrees: _openTrees,
          onTreesBack: () => _go(Screen.trees),
          onUnfold: (shape, folds, paper, duelFlake) => setState(() {
            _duelFlake = duelFlake;
            _cuts = shape;
            _folds = folds;
            _paper = paper;
            _game.setLast(SavedFlake(cuts: shape, folds: folds, color: paper.color, pattern: paper.pattern, fav: true));
            RateUs.instance.onUnfold();
            _screen = Screen.reveal;
          }),
        );
      case Screen.trees:
        return TreesScreen(game: _game, onBack: () => _go(_treesFrom), onSlot: _cutTree, onEndless: () => _cutTree(null));
      case Screen.reveal:
        return RevealScreen(
          cuts: _cuts,
          folds: _folds,
          paper: _paper,
          saved: _game.lastSaved,
          onDone: _revealDone,
          onBack: () => _go(Screen.cut),
          // Stays on the card: the player may still go back and change the flake.
          // Checked against the collection, so unfolding the same flake again
          // finds it already saved instead of saving a copy.
          // In the tutorial, saving it opens the window, to hang it there.
          onSave: () {
            if (_saveArrow) {
              _game.saveLast();
              setState(() => _toWindow = true);
              Future.delayed(_toWindowWait, () {
                if (!mounted) return;
                _toWindow = false;
                if (_screen == Screen.reveal) _newFlake(Screen.home);
              });
              return;
            }
            _game.lastSaved ? _game.unsaveLast() : _game.saveLast();
          },
          tutorial: _saveArrow || _toWindow,
        );
      case Screen.gallery:
        return GalleryScreen(
          game: _game,
          onBack: () => _go(Screen.home),
          onPlay: () => _go(Screen.cut),
          onTutorialDone: _collectionTutorial ? _finishCollectionTutorial : null,
          onOpen: (f) {
            _shownFlake = f;
            _shownFrom = null;
            _go(Screen.flake);
          },
        );
      case Screen.flake:
        return FlakeScreen(
          game: _game,
          flake: _shownFlake!,
          // From the window, it goes up in the pane the collection was open for.
          freePane: _shownFrom?.pane ?? HomeScreen.freePane(_game),
          onBack: _flakeBack,
          onRecolor: (f) => _shownFlake = f,
          onHang: () {
            if (_shownFrom case final from?) {
              _backTo = (pane: from.pane, view: from.view, hang: _shownFlake);
            } else {
              _toHang = _shownFlake;
            }
            _go(Screen.home);
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: ListenableBuilder(
          listenable: _game,
          builder: (_, _) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(key: ValueKey('$_screen-$_runKey'), child: _view()),
          ),
        ),
      ),
    );
  }
}
