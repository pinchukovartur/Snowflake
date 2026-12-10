import 'package:shared_preferences/shared_preferences.dart';

import 'store_review.dart';

export 'store_review.dart';

/// Rate us: the store's own review window, once the player has unfolded
/// [askAfterUnfolds] flakes (by then they know whether they like the game,
/// so the rating is not a random one).
///
/// It is asked for on "Done" after the unfold, in place of the interstitial
/// that would come there, never over the unfold itself. No interstitials at
/// all before it has been asked for ([adsAllowed]): the first impression is
/// the game, and the rating should not be one of the ads.
///
/// The store does not say whether the window was shown, only hints at it
/// (see [SystemStoreReview]). When it seems not to have been, it is asked for
/// again on a later day, at most [maxAttempts] times in all — like Quiz
/// Excellence's rate window: not more than once a day, and not for ever.
class RateUs {
  RateUs(this._prefs, {this.review = const SystemStoreReview()});

  /// The game's one, set up in main.
  static late RateUs instance;

  static const askAfterUnfolds = 3;
  static const maxAttempts = 3;

  static const _kUnfolds = 'rate_us.unfolds';
  static const _kAttempts = 'rate_us.attempts';
  static const _kShown = 'rate_us.shown';
  static const _kLastDay = 'rate_us.last_day';

  final SharedPreferences _prefs;
  final StoreReview review;

  /// Flakes unfolded since rate us came in (counted only till it is asked).
  int get unfolds => _prefs.getInt(_kUnfolds) ?? 0;

  /// Times the store window was asked for.
  int get attempts => _prefs.getInt(_kAttempts) ?? 0;

  /// The store window seems to have been shown: never asked for again.
  bool get shown => _prefs.getBool(_kShown) ?? false;

  /// Interstitials may be shown: rate us has had its turn.
  bool get adsAllowed => attempts > 0;

  bool _asking = false;

  /// A flake unfolded.
  void onUnfold() {
    if (unfolds >= askAfterUnfolds) return;
    _prefs.setInt(_kUnfolds, unfolds + 1);
  }

  /// Whether the store window is due now.
  bool isDue({DateTime? now}) {
    if (_asking || shown || attempts >= maxAttempts || unfolds < askAfterUnfolds) return false;
    return _prefs.getInt(_kLastDay) != _day(now);
  }

  /// Asks for the store window if it is due. True when it was asked for (the
  /// interstitial then waits for another time).
  Future<bool> maybeAsk({DateTime? now}) async {
    if (!isDue(now: now)) return false;
    _asking = true;
    // Counted before the store answers: a game closed over its window still
    // has had rate us, and the ads may come.
    await _prefs.setInt(_kAttempts, attempts + 1);
    await _prefs.setInt(_kLastDay, _day(now));
    try {
      if (await review.requestReview()) await _prefs.setBool(_kShown, true);
    } finally {
      _asking = false;
    }
    return true;
  }

  /// Back to a player who has never been asked (debug builds).
  Future<void> reset() async {
    for (final k in const [_kUnfolds, _kAttempts, _kShown, _kLastDay]) {
      await _prefs.remove(k);
    }
  }

  /// Days since the epoch, local time.
  static int _day(DateTime? now) {
    final d = now ?? DateTime.now();
    return DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  }
}
