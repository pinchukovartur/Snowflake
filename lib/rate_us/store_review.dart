import 'dart:async';

import 'package:flutter/services.dart';

/// The store's own "rate this app" window.
///
/// Behind an interface so the rate-us logic can be tested without a store.
abstract class StoreReview {
  const StoreReview();

  /// Asks the store to show its window. True when the player saw it. Stores
  /// show it far from always (never in a build not installed from the
  /// store); a refusal is ordinary, not an error.
  Future<bool> requestReview();
}

/// Branch huawei: AppGallery's own rate window (on main: Google Play / App
/// Store through in_app_review, which brings Play's review library — no
/// Google services here).
///
/// The window belongs to AppGallery itself: there is no SDK for it, the game
/// only asks for it with an Intent (MainActivity, channel snowflake/review).
/// AppGallery shows it only to a player signed in to a HUAWEI ID, with
/// AppGallery 11.3.2.302 or later and a few launches of the game lately;
/// never in a build not installed from AppGallery. Unlike Play it says
/// whether the window was shown.
class SystemStoreReview extends StoreReview {
  const SystemStoreReview({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('snowflake/review');

  final MethodChannel _channel;

  /// The player may read the window as long as they like.
  static const _timeout = Duration(minutes: 2);

  @override
  Future<bool> requestReview() async {
    try {
      return await _channel.invokeMethod<bool>('request').timeout(_timeout) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      // Not Android: no window.
      return false;
    } on TimeoutException {
      return false;
    }
  }
}
