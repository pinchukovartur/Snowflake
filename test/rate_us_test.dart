import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snowflake/rate_us/rate_us.dart';

/// A store that answers as told and counts the asks.
class _FakeReview extends StoreReview {
  bool shows = true;
  int asked = 0;

  @override
  Future<bool> requestReview() async {
    asked++;
    return shows;
  }
}

void main() {
  late SharedPreferences prefs;
  late _FakeReview review;
  late RateUs rate;
  final day1 = DateTime(2026, 12, 10, 12);
  final day2 = DateTime(2026, 12, 11, 9);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    review = _FakeReview();
    rate = RateUs(prefs, review: review);
  });

  void unfold(int n) {
    for (var i = 0; i < n; i++) {
      rate.onUnfold();
    }
  }

  test('no ads and no ask before the third unfold', () async {
    unfold(2);
    expect(rate.adsAllowed, isFalse);
    expect(await rate.maybeAsk(now: day1), isFalse);
    expect(review.asked, 0);
    expect(rate.adsAllowed, isFalse);
  });

  test('asked after the third unfold, then ads are allowed', () async {
    unfold(3);
    expect(await rate.maybeAsk(now: day1), isTrue);
    expect(review.asked, 1);
    expect(rate.adsAllowed, isTrue);
    expect(rate.shown, isTrue);
  });

  test('shown once: never asked again', () async {
    unfold(3);
    await rate.maybeAsk(now: day1);
    unfold(5);
    expect(await rate.maybeAsk(now: day2), isFalse);
    expect(review.asked, 1);
  });

  test('not shown: asked again on a later day, not the same one', () async {
    review.shows = false;
    unfold(3);
    expect(await rate.maybeAsk(now: day1), isTrue);
    expect(rate.adsAllowed, isTrue);
    expect(await rate.maybeAsk(now: day1), isFalse);
    expect(await rate.maybeAsk(now: day2), isTrue);
    expect(review.asked, 2);
  });

  test('gives up after the last attempt', () async {
    review.shows = false;
    unfold(3);
    for (var d = 0; d < RateUs.maxAttempts + 2; d++) {
      await rate.maybeAsk(now: day1.add(Duration(days: d)));
    }
    expect(review.asked, RateUs.maxAttempts);
  });

  test('kept across launches', () async {
    unfold(3);
    await rate.maybeAsk(now: day1);
    final again = RateUs(prefs, review: review);
    expect(again.adsAllowed, isTrue);
    expect(again.isDue(now: day2), isFalse);
  });
}
