import 'dart:async';

/// What the screens use to talk to the AI. Screens only ever see this
/// interface: [FirebaseAiService] is the real one, [FakeAiService] is for
/// tests.
///
/// Privacy (LOOMA_AI_SPEC rule 3): callers pass only what she typed, or a
/// post's title, text and category. Never her name, email, birthday, user
/// id, journal, mood log, safety plan or chat profile. Nothing here is
/// stored: a conversation is the list the screen keeps in memory.
abstract interface class AiService {
  /// Looma Guide: answers [question] only from [knowledge] (verified guides,
  /// the directory and how Looma works). [history] is the chat so far,
  /// oldest first.
  Future<GuideAnswer> askGuide({
    required String question,
    required String knowledge,
    List<AiTurn> history = const [],
  });

  /// Kinder words: the same post or reply said without insults.
  /// [title] is empty for replies.
  Future<KinderText> kinderWords({String title = '', required String content});

  /// Looma Buddy and a new post, in ONE request: does the post need a
  /// moderator's review, and if not, a short first reply. The app adds the
  /// "I'm Looma Buddy, an AI" line and checks the reply before posting.
  Future<BuddyAnswer> buddyReply({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  });

  /// "Ask Buddy" in the Report queue (Phase 4): keep or remove, and why.
  /// Only a suggestion; a moderator decides.
  Future<BuddyReview> reviewSuggestion({
    String title = '',
    required String content,
  });
}

/// One message in a Looma Guide chat.
class AiTurn {
  const AiTurn.user(this.text) : fromUser = true;
  const AiTurn.ai(this.text) : fromUser = false;

  final String text;
  final bool fromUser;
}

/// Looma Guide's answer. [sourceIds] are guide or directory ids as the AI
/// gave them: the screen must drop any id that is not really in the
/// content files.
class GuideAnswer {
  const GuideAnswer({
    required this.answer,
    this.sourceIds = const [],
    this.showHelpLines = false,
  });

  /// Reads the AI's JSON. Anything missing or of the wrong type gets a safe
  /// default; an empty answer is an error.
  factory GuideAnswer.fromJson(Map<String, Object?> json) {
    final answer = json['answer'];
    if (answer is! String || answer.trim().isEmpty) {
      throw const AiException(AiErrorKind.blocked, 'empty answer');
    }
    final ids = json['sourceIds'];
    return GuideAnswer(
      answer: answer.trim(),
      sourceIds: [
        if (ids is List)
          for (final id in ids)
            if (id is String && id.trim().isNotEmpty) id.trim(),
      ],
      showHelpLines: json['showHelpLines'] == true,
    );
  }

  final String answer;
  final List<String> sourceIds;
  final bool showHelpLines;
}

/// Kinder words' rewrite.
class KinderText {
  const KinderText({this.title = '', required this.content});

  factory KinderText.fromJson(Map<String, Object?> json) {
    final content = json['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const AiException(AiErrorKind.blocked, 'empty rewrite');
    }
    final title = json['title'];
    return KinderText(
      title: title is String ? title.trim() : '',
      content: content.trim(),
    );
  }

  final String title;
  final String content;
}

/// Buddy's one answer about a new post.
class BuddyAnswer {
  const BuddyAnswer({
    this.needsReview = false,
    this.reason = '',
    this.reply = '',
  });

  /// Reads `{ "needsReview": bool, "reason": string, "reply": string }`.
  /// A post that does not need review but has no reply is an error.
  factory BuddyAnswer.fromJson(Map<String, Object?> json) {
    final needsReview = json['needsReview'] == true;
    final reason = json['reason'];
    final reply = json['reply'];
    final answer = BuddyAnswer(
      needsReview: needsReview,
      reason: reason is String ? reason.trim() : '',
      reply: reply is String ? reply.trim() : '',
    );
    if (!needsReview && answer.reply.isEmpty) {
      throw const AiException(AiErrorKind.blocked, 'empty reply');
    }
    return answer;
  }

  /// The post may break Looma's rules: a moderator should look.
  final bool needsReview;
  final String reason;
  final String reply;
}

/// Buddy's suggestion for a reported post or reply.
enum BuddyVerdict { keep, remove }

class BuddyReview {
  const BuddyReview({required this.verdict, required this.reason});

  factory BuddyReview.fromJson(Map<String, Object?> json) {
    final reason = json['reason'];
    final verdict = switch (json['decision']) {
      'keep' => BuddyVerdict.keep,
      'remove' => BuddyVerdict.remove,
      _ => throw const AiException(AiErrorKind.failed, 'no decision'),
    };
    return BuddyReview(
      verdict: verdict,
      reason: reason is String ? reason.trim() : '',
    );
  }

  final BuddyVerdict verdict;
  final String reason;
}

/// Why an AI call did not work. Each kind has its own message (AiText).
enum AiErrorKind {
  /// No internet.
  offline,

  /// Rate limit or free quota reached: "busy, try again in a minute".
  busy,

  /// No answer within AiConfig.timeout.
  timeout,

  /// Google's safety filters blocked it, or the answer was empty.
  blocked,

  /// AI is switched off.
  disabled,

  /// Anything else.
  failed,
}

class AiException implements Exception {
  const AiException(this.kind, [this.detail = '']);

  /// Sorts any error from the AI call into a kind the screens understand.
  factory AiException.from(Object error) {
    if (error is AiException) return error;
    if (error is TimeoutException) {
      return AiException(AiErrorKind.timeout, '$error');
    }
    final text = '$error';
    final lower = text.toLowerCase();
    bool has(List<String> words) => words.any(lower.contains);
    if (has(const [
      'quota',
      '429',
      'resource_exhausted',
      'resource has been exhausted',
      'rate limit',
      'too many requests',
    ])) {
      return AiException(AiErrorKind.busy, text);
    }
    if (has(const [
      'socketexception',
      'failed host lookup',
      'network is unreachable',
      'connection refused',
      'connection closed',
      'xmlhttprequest error',
      'failed to fetch',
      'networkerror',
      'clientexception',
    ])) {
      return AiException(AiErrorKind.offline, text);
    }
    if (has(const ['blocked', 'safety'])) {
      return AiException(AiErrorKind.blocked, text);
    }
    return AiException(AiErrorKind.failed, text);
  }

  final AiErrorKind kind;

  /// For logs only; never shown to her.
  final String detail;

  @override
  String toString() => 'AiException(${kind.name}): $detail';
}
