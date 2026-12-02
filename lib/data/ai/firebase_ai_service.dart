import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../core/security/app_check.dart';
import 'ai_config.dart';
import 'ai_prompts.dart';
import 'ai_service.dart';

/// The real [AiService]: Gemini through Firebase AI Logic (Gemini Developer
/// API, free tier). No API key in the app; Firebase keeps it.
///
/// App Check and the signed-in user go with each request only so Firebase
/// can block abuse and apply the per-user rate limit. They are not part of
/// the prompt, so the AI never sees who she is.
class FirebaseAiService implements AiService {
  FirebaseAiService({FirebaseAI? ai}) : _given = ai;

  final FirebaseAI? _given;

  // Made on first use, so starting the app never waits for the AI.
  FirebaseAI? _made;

  /// Whether App Check is set up for this platform: on the web it needs
  /// the reCAPTCHA Enterprise site key (AiConfig.recaptchaSiteKey); on
  /// every platform it must have started.
  static bool appCheckConfigured({
    required bool isWeb,
    required String recaptchaSiteKey,
    required bool started,
  }) => started && (!isWeb || recaptchaSiteKey.trim().isNotEmpty);

  /// App Check is ENFORCED for AI Logic, so the token goes with every
  /// request: a fresh limited-use token each time, as Firebase's AI Logic
  /// docs recommend (a stolen token cannot be replayed).
  ///
  /// Waits for App Check to start first (main.dart starts it without
  /// waiting). On the web, if it could not start, nothing is sent (it
  /// would only get a 401) and the next request tries again.
  ///
  /// firebase_ai keeps one FirebaseAI per app, made only here.
  Future<FirebaseAI> _ai() async {
    final given = _given;
    if (given != null) return given;
    final made = _made;
    if (made != null) return made;
    final use = appCheckConfigured(
      isWeb: kIsWeb,
      recaptchaSiteKey: AiConfig.recaptchaSiteKey,
      started: await startAppCheck(),
    );
    if (kIsWeb && !use) {
      throw const AiException(AiErrorKind.failed, 'App Check not started');
    }
    return _made =
        FirebaseAI.googleAI(
            appCheck: use ? FirebaseAppCheck.instance : null,
            auth: FirebaseAuth.instance,
            useLimitedUseAppCheckTokens: use,
          )
          ..appCheck = use ? FirebaseAppCheck.instance : null
          ..auth = FirebaseAuth.instance;
  }

  @override
  Future<GuideAnswer> askGuide({
    required String question,
    required String knowledge,
    List<AiTurn> history = const [],
  }) async {
    // Only the last turns, so a chat never grows past AiConfig.maxTurns.
    final keep = (AiConfig.maxTurns - 1) * 2;
    final recent =
        history.length > keep
            ? history.sublist(history.length - keep)
            : history;
    final json = await _json(
      system: '${AiPrompts.guide}\n\nKNOWLEDGE:\n$knowledge',
      schema: Schema.object(
        properties: {
          'answer': Schema.string(),
          'sourceIds': Schema.array(items: Schema.string()),
          'showHelpLines': Schema.boolean(),
        },
        propertyOrdering: const ['answer', 'sourceIds', 'showHelpLines'],
      ),
      prompt: [
        for (final turn in recent)
          turn.fromUser
              ? Content.text(turn.text)
              : Content.model([TextPart(turn.text)]),
        Content.text(clip(question)),
      ],
      temperature: 0.3,
    );
    return GuideAnswer.fromJson(json);
  }

  @override
  Future<KinderText> kinderWords({
    String title = '',
    required String content,
  }) async {
    final json = await _json(
      system: AiPrompts.kinder,
      schema: Schema.object(
        properties: {'title': Schema.string(), 'content': Schema.string()},
        propertyOrdering: const ['title', 'content'],
      ),
      prompt: [Content.text('TITLE: $title\nTEXT: $content')],
      temperature: 0.4,
    );
    return KinderText.fromJson(json);
  }

  @override
  Future<BuddyAnswer> buddyReply({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  }) async {
    final json = await _json(
      system: '${AiPrompts.buddy}\n\nKNOWLEDGE:\n$knowledge',
      schema: Schema.object(
        properties: {
          'kind': Schema.enumString(
            enumValues: [for (final k in BuddyPostKind.values) k.name],
          ),
          'needsReview': Schema.boolean(),
          'reason': Schema.string(),
          'reply': Schema.string(),
          'guideId': Schema.string(nullable: true),
        },
        // The kind first: the AI decides it before it writes the reply.
        propertyOrdering: const [
          'kind',
          'needsReview',
          'reason',
          'reply',
          'guideId',
        ],
      ),
      prompt: [
        Content.text('CATEGORY: $category\nTITLE: $title\nTEXT: $content'),
      ],
      temperature: 0.5,
    );
    return BuddyAnswer.fromJson(json);
  }

  @override
  Future<BuddyReview> reviewSuggestion({
    String title = '',
    required String content,
  }) async {
    final json = await _json(
      system: AiPrompts.review,
      schema: Schema.object(
        properties: {
          'decision': Schema.enumString(enumValues: const ['keep', 'remove']),
          'reason': Schema.string(),
        },
        propertyOrdering: const ['decision', 'reason'],
      ),
      prompt: [Content.text('TITLE: $title\nTEXT: $content')],
      temperature: 0.2,
    );
    return BuddyReview.fromJson(json);
  }

  /// What she typed, cut to AiConfig.maxInputChars.
  static String clip(String text) {
    final t = text.trim();
    return t.length <= AiConfig.maxInputChars
        ? t
        : t.substring(0, AiConfig.maxInputChars);
  }

  /// One request with a JSON answer (structured output). Every error comes
  /// out as an [AiException] (an App Check 401 too: "Something went
  /// wrong").
  Future<Map<String, Object?>> _json({
    required String system,
    required Schema schema,
    required List<Content> prompt,
    required double temperature,
  }) async {
    if (!AiConfig.enabled) {
      throw const AiException(AiErrorKind.disabled);
    }
    try {
      final model = (await _ai()).generativeModel(
        model: AiConfig.model,
        systemInstruction: Content.system(system),
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          responseSchema: schema,
          temperature: temperature,
          maxOutputTokens: 600,
        ),
      );
      final response = await model
          .generateContent(prompt)
          .timeout(AiConfig.timeout);
      final text = response.text; // throws if the answer was blocked
      if (text == null || text.trim().isEmpty) {
        throw const AiException(AiErrorKind.blocked, 'no text');
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw const AiException(AiErrorKind.failed, 'not a JSON object');
      }
      return decoded.cast<String, Object?>();
    } on FormatException catch (e) {
      throw AiException(AiErrorKind.failed, 'bad JSON: $e');
    } catch (e) {
      throw AiException.from(e);
    }
  }
}
