import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart' show ServerException;
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/data/ai/ai_config.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/buddy_desk.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/ai/firebase_ai_service.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/data/models/post.dart';

/// The web 401 "Firebase App Check token is invalid.": App Check is sent
/// only where it is set up, and errors never escape from the Buddy desk.
/// (An error that escapes a test's async work fails the test.)

const _appCheck401 = 'Firebase App Check token is invalid.';

final _library = ContentLibrary.parse(
  guidesJson: File('content/guides.json').readAsStringSync(),
  directoryJson: File('content/directory.json').readAsStringSync(),
);

final _t0 = DateTime(2026, 12, 1, 10);

Post _post(String id, {String title = 'Group work'}) => Post(
  id: id,
  alias: 'Quiet Fern',
  categoryId: 'education',
  title: title,
  content: 'Nobody in my group helps. What can I do?',
  timestamp: _t0.add(const Duration(seconds: 1)),
);

class _Store implements BuddyStore {
  final posts = StreamController<List<Post>>.broadcast();
  final replies = <String, String>{};
  Object? hasReplyError;

  @override
  Stream<List<Post>> watchNewPosts() => posts.stream;

  @override
  Future<bool> hasBuddyReply(String postId) async {
    if (hasReplyError case final e?) throw e;
    return replies.containsKey(postId);
  }

  @override
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  }) async => replies[postId] = content;

  @override
  Future<void> addBuddyReport({
    required Post post,
    required String reason,
  }) async {}
}

/// Buddy's AI request waits here until the test answers it.
class _SlowAi extends FakeAiService {
  final pending = Completer<BuddyAnswer>();

  @override
  Future<BuddyAnswer> buddyReply({
    required String title,
    required String content,
    required String category,
    required String knowledge,
  }) => pending.future;
}

class _Clock {
  DateTime t = _t0;
  DateTime now() => t;
  Future<void> wait(Duration d) async => t = t.add(d);
}

BuddyDesk _desk(AiService ai, _Store store) {
  final clock = _Clock();
  return BuddyDesk(
    ai: ai,
    store: store,
    library: _library,
    now: clock.now,
    wait: clock.wait,
  );
}

Future<void> _settle() async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('App Check is sent only where it is set up', () {
    test('web: only with a reCAPTCHA site key', () {
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: true,
          recaptchaSiteKey: '',
          started: false,
        ),
        isFalse,
      );
      // Even if something started it, no key means no App Check.
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: true,
          recaptchaSiteKey: '  ',
          started: true,
        ),
        isFalse,
      );
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: true,
          recaptchaSiteKey: '6Lc-site-key',
          started: true,
        ),
        isTrue,
      );
    });

    test('phones: only once App Check has started', () {
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: false,
          recaptchaSiteKey: '',
          started: false,
        ),
        isFalse,
      );
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: false,
          recaptchaSiteKey: '',
          started: true,
        ),
        isTrue,
      );
    });

    test('the 401 is shown as a simple message', () {
      final kind = AiException.from(ServerException(_appCheck401)).kind;
      expect(kind, AiErrorKind.failed);
      expect(AiText.forError(kind, 'Looma Guide'), AiText.failed);
    });

    test('web: the Fraud Defense (reCAPTCHA Enterprise) site key is set', () {
      expect(
        AiConfig.recaptchaSiteKey,
        '6LcndTsuAAAAADZxcgQdYP7dybG4WcJE8m4c5G6w',
      );
      // So on the web App Check counts as set up once it has started.
      expect(
        FirebaseAiService.appCheckConfigured(
          isWeb: true,
          recaptchaSiteKey: AiConfig.recaptchaSiteKey,
          started: true,
        ),
        isTrue,
      );
    });

    // These need a real browser and Firebase to run, so the wiring is
    // checked in the source: Enterprise (not v3) on the web, and a
    // limited-use token with every AI request.
    test('reCAPTCHA Enterprise on the web, never reCAPTCHA v3', () {
      final src = File('lib/core/security/app_check.dart').readAsStringSync();
      expect(
        src,
        contains('ReCaptchaEnterpriseProvider(AiConfig.recaptchaSiteKey)'),
      );
      expect(src, isNot(contains('ReCaptchaV3Provider')));
    });

    test('App Check goes to FirebaseAI with limited-use tokens', () {
      final src = File(
        'lib/data/ai/firebase_ai_service.dart',
      ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
      expect(src, contains('FirebaseAI.googleAI( appCheck: use ?'));
      expect(src, contains('useLimitedUseAppCheckTokens: use'));
      // It waits for App Check to start before the first request.
      expect(src, contains('started: await startAppCheck()'));
    });
  });

  group('errors never escape from the Buddy desk', () {
    test('the App Check 401: logged, nothing posted', () async {
      final store = _Store();
      final desk = _desk(
        FakeAiService(error: AiException.from(ServerException(_appCheck401))),
        store,
      );
      desk.start();
      store.posts.add([_post('p1')]);
      await _settle();
      expect(desk.log.single.text, AiText.logFailed('Group work'));
      expect(store.replies, isEmpty);
      desk.dispose();
    });

    test('a raw error (not an AiException) from the AI is caught', () async {
      final store = _Store();
      final ai = _SlowAi();
      final desk = _desk(ai, store);
      desk.start();
      store.posts.add([_post('p1')]);
      await _settle();
      ai.pending.completeError(ServerException(_appCheck401));
      await _settle();
      expect(desk.log.single.text, AiText.logFailed('Group work'));
      desk.dispose();
    });

    test('the error arrives after the desk was closed', () async {
      final store = _Store();
      final ai = _SlowAi();
      final desk = _desk(ai, store);
      desk.start();
      store.posts.add([_post('p1')]);
      await _settle();
      // Leaving the screen: stop (not awaited) and dispose at once.
      desk.stop();
      desk.dispose();
      ai.pending.completeError(ServerException(_appCheck401));
      await _settle();
      expect(store.replies, isEmpty);
    });

    test('an answer that arrives after closing posts nothing', () async {
      final store = _Store();
      final ai = _SlowAi();
      final desk = _desk(ai, store);
      desk.start();
      store.posts.add([_post('p1')]);
      await _settle();
      desk.stop();
      desk.dispose();
      ai.pending.complete(const BuddyAnswer(reply: 'Thank you for sharing.'));
      await _settle();
      expect(store.replies, isEmpty);
    });

    test('stop then dispose right away (Buddy on) does not throw', () async {
      final desk = _desk(FakeAiService(), _Store());
      desk.start();
      desk.stop();
      desk.dispose();
      await _settle();
      expect(desk.on, isFalse);
    });

    test(
      'a database error: logged, and Buddy goes on to the next post',
      () async {
        final store = _Store()..hasReplyError = StateError('permission-denied');
        final desk = _desk(
          FakeAiService(
            buddyAnswer: const BuddyAnswer(reply: 'Thank you for sharing.'),
          ),
          store,
        );
        desk.start();
        store.posts.add([_post('p1', title: 'First')]);
        await _settle();
        expect(desk.log.single.text, AiText.logFailed('First'));

        store.hasReplyError = null;
        store.posts.add([_post('p2', title: 'Second')]);
        await _settle();
        expect(desk.log.first.text, AiText.logReplied('Second', 'support'));
        expect(store.replies.keys, ['p2']);
        desk.dispose();
      },
    );
  });
}
