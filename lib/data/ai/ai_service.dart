import 'dart:async';

import 'package:flutter/foundation.dart' show nonVirtual, protected;

import 'ai_config.dart';
import 'ai_input_check.dart';

/// What the screens use to talk to the AI. [FirebaseAiService] is the real
/// one, [FakeAiService] is for tests.
///
/// Every public call goes through ONE gate first ([AiSafetyGate.pass]): danger
/// words (never sent; callers show the help lines), personal details
/// (phone numbers, emails, IC numbers, links: never sent), and a safe
/// length cut (Looma Guide 300 characters, everything else 1,500). The
/// public methods cannot be overridden ([nonVirtual]); a service only
/// implements the protected `send...` methods, which receive text that has
/// already passed the gate. So no screen can skip it.
///
/// Privacy (LOOMA_AI_SPEC rule 3): callers pass only what she typed, or a
/// post's title, text and category. Never her name, email, birthday, user
/// id, journal, mood log, safety plan or chat profile. Nothing here is
/// stored: a conversation is the list the screen keeps in memory.
abstract class AiService {
  const AiService();

  /// Looma Guide: answers [question] only from [knowledge] (verified guides,
  /// the directory and how Looma works). [history] is the chat so far,
  /// oldest first.
  @nonVirtual
  Future<GuideAnswer> askGuide({
    required String question,
    required String knowledge,
    List<AiTurn> history = const [],
  }) async {
    final [q] = AiSafetyGate.pass([question], maxChars: AiConfig.maxInputChars);
    return sendGuide(
      question: q,
      knowledge: knowledge,
      history: [
        for (final t in history)
          t.fromUser
              ? AiTurn.user(AiSafetyGate.cut(t.text, AiConfig.maxInputChars))
              : AiTurn.ai(AiSafetyGate.cut(t.text, AiConfig.maxOtherChars)),
      ],
    );
  }

  /// Kinder words: the same post or reply said without insults.
  /// [title] is empty for replies.
  @nonVirtual
  Future<KinderText> kinderWords({
    String title = '',
    required String content,
  }) async {
    final [t, c] = AiSafetyGate.pass([
      title,
      content,
    ], maxChars: AiConfig.maxOtherChars);
    return sendKinder(title: t, content: c);
  }

  /// Looma Buddy and a new post, in ONE request: what kind of post it is,
  /// does it need a moderator's review, and if not, a short first reply.
  /// The app adds the "I'm Looma Buddy, an AI" line and checks the reply.
  @nonVirtual
  Future<BuddyAnswer> buddyReply({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  }) async {
    final [t, c] = AiSafetyGate.pass([
      title,
      content,
    ], maxChars: AiConfig.maxOtherChars);
    return sendBuddy(
      title: t,
      content: c,
      category: category,
      knowledge: knowledge,
    );
  }

  /// "Ask Buddy" in the Report queue: keep or remove, and why. Only a
  /// suggestion; a moderator decides.
  @nonVirtual
  Future<BuddyReview> reviewSuggestion({
    String title = '',
    required String content,
  }) async {
    final [t, c] = AiSafetyGate.pass([
      title,
      content,
    ], maxChars: AiConfig.maxOtherChars);
    return sendReview(title: t, content: c);
  }

  // Only called through the gate above.

  @protected
  Future<GuideAnswer> sendGuide({
    required String question,
    required String knowledge,
    required List<AiTurn> history,
  });

  @protected
  Future<KinderText> sendKinder({required String title, required String content});

  @protected
  Future<BuddyAnswer> sendBuddy({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  });

  @protected
  Future<BuddyReview> sendReview({
    required String title,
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
/// What kind of post Buddy thinks it is. The reply style follows it.
enum BuddyPostKind {
  /// Sad, stressed or hurting: warm and short. Also a joke that hides
  /// real pain.
  support,

  /// A direct answer from the guides (or "the guides don't cover it").
  question,

  /// Small talk or good news: friendly, no advice.
  casual,

  /// A joke, meme or sarcasm: one short playful line, no advice, no guide.
  joke,

  /// In the wrong place: one friendly line, maybe a better category.
  offtopic,

  /// Ads, links, selling: no reply, a moderator looks.
  spam;

  /// Unknown or missing: treated as support (the gentlest style).
  static BuddyPostKind parse(Object? value) => switch (value) {
    'question' => question,
    'casual' => casual,
    'joke' => joke,
    'offtopic' => offtopic,
    'spam' => spam,
    _ => support,
  };
}

class BuddyAnswer {
  const BuddyAnswer({
    this.kind = BuddyPostKind.support,
    this.needsReview = false,
    this.reason = '',
    this.reply = '',
    this.guideId,
  });

  /// The reason the AI gives for a joke that hides real pain.
  static const String careReason = 'may need care';

  /// Reads `{ "kind": ..., "needsReview": bool, "reason": string,
  /// "reply": string, "guideId": string | null }`.
  ///
  /// Spam always needs review (reason "spam") and never gets a reply.
  /// A post that does not need review but has no reply is an error.
  factory BuddyAnswer.fromJson(Map<String, Object?> json) {
    final reason = json['reason'];
    // A joke that hides real pain is support, whatever kind the AI chose.
    final care =
        json['needsReview'] == true &&
        reason is String &&
        reason.toLowerCase().contains(careReason);
    final kind =
        care ? BuddyPostKind.support : BuddyPostKind.parse(json['kind']);
    final reply = json['reply'];
    final guideId = json['guideId'];
    final spam = kind == BuddyPostKind.spam;
    final answer = BuddyAnswer(
      kind: kind,
      needsReview: spam || json['needsReview'] == true,
      reason: spam ? 'spam' : (reason is String ? reason.trim() : ''),
      reply: spam ? '' : (reply is String ? reply.trim() : ''),
      guideId:
          guideId is String && guideId.trim().isNotEmpty
              ? guideId.trim()
              : null,
    );
    if (!answer.needsReview && answer.reply.isEmpty) {
      throw const AiException(AiErrorKind.blocked, 'empty reply');
    }
    return answer;
  }

  final BuddyPostKind kind;

  /// The post may break Looma's rules, or may need care: a moderator
  /// should look.
  final bool needsReview;
  final String reason;
  final String reply;

  /// A guide from the verified list, if one really matches the topic.
  /// Buddy drops ids it does not know.
  final String? guideId;

  /// A joke or casual post that hides real pain ("lol I just want to
  /// disappear haha"): treated as support, gently, and a moderator looks.
  bool get mayNeedCare =>
      needsReview && reason.toLowerCase().contains(careReason);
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
  /// Never sent: danger words or personal details (see AiSafetyGate).
  refused,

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
