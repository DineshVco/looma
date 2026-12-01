import 'ai_service.dart';

/// An [AiService] for tests (and for trying screens without the internet).
/// Gives fixed answers, remembers every call, and can fail on purpose.
class FakeAiService implements AiService {
  FakeAiService({
    this.guideAnswer = const GuideAnswer(
      answer: 'This is a test answer from Looma Guide.',
    ),
    this.kinderText = const KinderText(content: 'A kinder test version.'),
    this.buddyAnswer = const BuddyAnswer(
      reply: 'Thank you for sharing. This is a test reply.',
    ),
    this.review = const BuddyReview(
      verdict: BuddyVerdict.keep,
      reason: 'Test: nothing breaks the rules.',
    ),
    this.error,
  });

  GuideAnswer guideAnswer;
  KinderText kinderText;
  BuddyAnswer buddyAnswer;
  BuddyReview review;

  /// When set, every call throws this instead of answering.
  AiException? error;

  /// Every call, in order, as "method: text sent". Tests use it to prove
  /// what did, and did not, reach the AI.
  final List<String> calls = [];

  /// Everything that would have been sent to the AI, joined.
  String get sentText => calls.join('\n');

  Future<T> _answer<T>(String call, T value) async {
    calls.add(call);
    final e = error;
    if (e != null) throw e;
    return value;
  }

  @override
  Future<GuideAnswer> askGuide({
    required String question,
    required String knowledge,
    List<AiTurn> history = const [],
  }) => _answer('askGuide: $question', guideAnswer);

  @override
  Future<KinderText> kinderWords({
    String title = '',
    required String content,
  }) => _answer('kinderWords: $title | $content', kinderText);

  @override
  Future<BuddyAnswer> buddyReply({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  }) => _answer('buddyReply: $category | $title | $content', buddyAnswer);

  @override
  Future<BuddyReview> reviewSuggestion({
    String title = '',
    required String content,
  }) => _answer('reviewSuggestion: $title | $content', review);
}
