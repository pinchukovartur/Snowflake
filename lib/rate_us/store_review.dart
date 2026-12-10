import 'package:in_app_review/in_app_review.dart';

/// The store's own "rate this app" window: Google Play's in-app review on
/// Android, SKStoreReviewController on iOS.
///
/// Behind an interface so the rate-us logic can be tested without a store.
abstract class StoreReview {
  const StoreReview();

  /// Asks the store to show its window. True when the player most likely saw
  /// it. Stores keep quotas and show it far from always (never in a build not
  /// installed from the store); a refusal is ordinary, not an error.
  Future<bool> requestReview();
}

/// The real store window, via in_app_review.
class SystemStoreReview extends StoreReview {
  const SystemStoreReview();

  /// Neither store tells whether the window was shown: requestReview
  /// completes quietly either way. Play's window holds the game in the
  /// background for seconds, a refusal comes back at once; so a quick return
  /// is taken for "not shown". (On iOS it always returns at once; the system
  /// keeps its own limit of three a year.)
  static const _dialogThreshold = Duration(milliseconds: 1200);

  @override
  Future<bool> requestReview() async {
    final review = InAppReview.instance;
    try {
      if (!await review.isAvailable()) return false;
      final started = DateTime.now();
      await review.requestReview();
      return DateTime.now().difference(started) > _dialogThreshold;
    } catch (_) {
      // No store on the device, no plugin on the platform: no window.
      return false;
    }
  }
}
