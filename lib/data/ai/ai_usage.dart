import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_service.dart';

/// How many AI requests this device made "today", where today is Google's
/// quota day: it ends at midnight Pacific time, when the free daily quota
/// resets. Only a number and a date are kept (on the phone), never what
/// was sent.
class AiUsage extends ChangeNotifier {
  AiUsage({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  static const String dayKey = 'looma.ai.usageDay';
  static const String countKey = 'looma.ai.usageCount';

  String _day = '';
  int _count = 0;

  /// Requests today (0 after the reset).
  int get today => pacificDay(_now()) == _day ? _count : 0;

  /// Reads the saved count.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _day = prefs.getString(dayKey) ?? '';
      _count = prefs.getInt(countKey) ?? 0;
      notifyListeners();
    } catch (_) {}
  }

  /// One more request (counted when it is sent, answered or not: Google
  /// counts it either way).
  Future<void> record() async {
    final day = pacificDay(_now());
    if (day != _day) {
      _day = day;
      _count = 0;
    }
    _count++;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(dayKey, _day);
      await prefs.setInt(countKey, _count);
    } catch (_) {
      // Still counted for this session.
    }
  }

  /// The date in US Pacific time (yyyy-mm-dd): UTC-7 from the second Sunday
  /// of March to the first Sunday of November (both at 2 am local), UTC-8
  /// otherwise.
  static String pacificDay(DateTime time) {
    final utc = time.toUtc();
    DateTime nthSunday(int year, int month, int n) {
      var d = DateTime.utc(year, month, 1);
      while (d.weekday != DateTime.sunday) {
        d = d.add(const Duration(days: 1));
      }
      return d.add(Duration(days: 7 * (n - 1)));
    }

    final year = utc.year;
    // 2 am PST = 10:00 UTC; 2 am PDT = 09:00 UTC.
    final dstStart = nthSunday(year, 3, 2).add(const Duration(hours: 10));
    final dstEnd = nthSunday(year, 11, 1).add(const Duration(hours: 9));
    final summer = !utc.isBefore(dstStart) && utc.isBefore(dstEnd);
    final local = utc.subtract(Duration(hours: summer ? 7 : 8));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }
}

/// Wraps the real [AiService] and counts every request in [AiUsage].
class CountingAiService extends AiService {
  CountingAiService(this.inner, this.usage);

  final AiService inner;
  final AiUsage usage;

  /// Counted only once the gate let it through (a refused call never
  /// reaches Google).
  Future<T> _count<T>(Future<T> Function() call) {
    // Counting must never break (or escape from) a request.
    try {
      usage.record().catchError((_) {});
    } catch (_) {}
    return call();
  }

  // The text has already passed the gate (in this class's public calls).
  // ignore_for_file: invalid_use_of_protected_member

  @override
  Future<GuideAnswer> sendGuide({
    required String question,
    required String knowledge,
    required List<AiTurn> history,
  }) => _count(
    () => inner.sendGuide(
      question: question,
      knowledge: knowledge,
      history: history,
    ),
  );

  @override
  Future<KinderText> sendKinder({
    required String title,
    required String content,
  }) => _count(() => inner.sendKinder(title: title, content: content));

  @override
  Future<BuddyAnswer> sendBuddy({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  }) => _count(
    () => inner.sendBuddy(
      title: title,
      content: content,
      category: category,
      knowledge: knowledge,
    ),
  );

  @override
  Future<BuddyReview> sendReview({
    required String title,
    required String content,
  }) => _count(() => inner.sendReview(title: title, content: content));
}
