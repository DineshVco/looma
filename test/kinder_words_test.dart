import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/models/comment.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/data/repositories/post_repository.dart';
import 'package:women_community_support/presentation/providers/app_settings.dart';
import 'package:women_community_support/presentation/screens/create_post_screen.dart';
import 'package:women_community_support/presentation/screens/help_screen.dart';
import 'package:women_community_support/presentation/screens/post_detail_screen.dart';

/// AI demo, Phase 3: Kinder words (LOOMA_AI_SPEC.md section 3).

class _NoDb implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

/// Remembers what was really posted.
class _Posts extends PostRepository {
  _Posts() : super(firestore: _NoDb(), auth: _NoAuth());

  final posted = <String>[];
  final replies = <String>[];

  static final post = Post(
    id: 'p1',
    alias: 'Quiet Fern',
    categoryId: 'education',
    title: 'Group work',
    content: 'Nobody helps me.',
    timestamp: DateTime(2026, 11, 30),
  );

  @override
  Future<String> createPost({
    required String categoryId,
    required String title,
    required String content,
    List<String>? pollOptions,
  }) async {
    posted.add('$title | $content');
    return 'Soft Owl';
  }

  @override
  Future<void> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
    bool asTeam = false,
  }) async => replies.add(content);

  @override
  Stream<Post?> watchPost(String postId) => Stream.value(post);
  @override
  Stream<List<Comment>> watchComments(String postId) => Stream.value(const []);
  @override
  Stream<bool> watchMeToo(String postId) => Stream.value(false);
  @override
  Stream<bool> watchSaved(String postId) => Stream.value(false);
  @override
  Future<String> myAliasFor(String postId) async => 'Soft Owl';
  @override
  Future<bool> isMyPost(String postId) async => false;
  @override
  Future<bool> isModerator() async => false;
}

const _rude = 'My group is useless, bitch';
const _kind = KinderText(
  title: 'My group is not helping',
  content: 'My group is not helping me at all.',
);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required AiService ai,
  required _Posts posts,
  bool aiOn = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<PostRepository>.value(value: posts),
        Provider<AiService>.value(value: ai),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: AppSettingsScope(
          settings: AppSettings(aiFeatures: aiOn),
          child: home,
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A new post: category, title and story, then Post.
Future<void> _writePost(
  WidgetTester tester, {
  required String title,
  required String story,
}) async {
  await tester.tap(find.byKey(const ValueKey('category-education')));
  await tester.pump();
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), title);
  await tester.enterText(fields.at(1), story);
  await tester.pump();
  await _tapPost(tester);
}

Future<void> _tapPost(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('post-button'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await _frames(tester);
}

String _field(WidgetTester tester, int i) =>
    tester.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

void main() {
  group('new post', () {
    testWidgets('"Say it more kindly?" → preview → "Use this" fills the '
        'fields but does not post', (tester) async {
      final ai = FakeAiService(kinderText: _kind);
      final posts = _Posts();
      await _pump(tester, const CreatePostScreen(), ai: ai, posts: posts);
      await _writePost(tester, title: 'Useless group', story: _rude);

      expect(find.text(AiText.kinderTitle), findsOneWidget);
      expect(find.text(AiText.kinderMessage), findsOneWidget);
      expect(find.text(AiText.kinderSelf), findsOneWidget);
      expect(ai.calls, isEmpty); // nothing sent before she asks
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);

      // Only this post's title and text went to the AI.
      expect(ai.calls, ['kinderWords: Useless group | $_rude']);
      expect(find.text(AiText.yourWords), findsOneWidget);
      expect(find.text(AiText.kinderVersion), findsOneWidget);
      expect(find.text(AiText.privacyNote), findsOneWidget);
      final mine = tester.widget<Text>(find.text('Useless group\n$_rude'));
      expect(mine.style!.decoration, TextDecoration.lineThrough);
      expect(find.text(_kind.content), findsOneWidget);

      await tester.tap(find.text(AiText.useThis));
      await _frames(tester);
      expect(_field(tester, 0), _kind.title);
      expect(_field(tester, 1), _kind.content);
      expect(posts.posted, isEmpty); // she must tap Post herself
      expect(find.text(AiText.kinderUsedPost), findsOneWidget);

      // She can still edit; then Post really posts.
      await tester.enterText(
        find.byType(TextField).at(1),
        'My group is not '
        'helping. Any tips?',
      );
      await _tapPost(tester);
      expect(posts.posted, [
        '${_kind.title} | My group is not helping. Any tips?',
      ]);
    });

    testWidgets('after "Use this" the text is checked again', (tester) async {
      final posts = _Posts();
      await _pump(
        tester,
        const CreatePostScreen(),
        ai: FakeAiService(kinderText: _kind),
        posts: posts,
      );
      await _writePost(tester, title: 'Useless group', story: _rude);
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);
      await tester.tap(find.text(AiText.useThis));
      await _frames(tester);
      // She types a blocked word back in: the normal message, no post.
      await tester.enterText(find.byType(TextField).at(1), 'sial lah');
      await _tapPost(tester);
      expect(posts.posted, isEmpty);
      expect(find.text(AiText.kinderTitle), findsOneWidget); // asked again
    });

    testWidgets('a suggestion that still has blocked words is never shown', (
      tester,
    ) async {
      final posts = _Posts();
      await _pump(
        tester,
        const CreatePostScreen(),
        ai: FakeAiService(
          kinderText: const KinderText(content: 'still a bitch'),
        ),
        posts: posts,
      );
      await _writePost(tester, title: 'Useless group', story: _rude);
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);
      expect(find.text('still a bitch'), findsNothing);
      expect(find.text(AiText.useThis), findsNothing);
      expect(find.text(AiText.failed), findsOneWidget);
    });

    testWidgets('"Try again" at most 2 times; "Edit myself" changes nothing', (
      tester,
    ) async {
      final ai = FakeAiService(kinderText: _kind);
      final posts = _Posts();
      await _pump(tester, const CreatePostScreen(), ai: ai, posts: posts);
      await _writePost(tester, title: 'Useless group', story: _rude);
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text(AiText.tryAgain));
        await _frames(tester);
      }
      expect(ai.calls, hasLength(3));
      expect(find.text(AiText.tryAgain), findsNothing);

      await tester.tap(find.text(AiText.editMyself));
      await _frames(tester);
      expect(_field(tester, 1), _rude);
      expect(posts.posted, isEmpty);
      expect(find.text(CreatePostScreen.respectful), findsOneWidget);
    });

    testWidgets('"I\'ll edit it myself": nothing sent, the normal message', (
      tester,
    ) async {
      final ai = FakeAiService();
      await _pump(tester, const CreatePostScreen(), ai: ai, posts: _Posts());
      await _writePost(tester, title: 'Useless group', story: _rude);
      await tester.tap(find.text(AiText.kinderSelf));
      await _frames(tester);
      expect(ai.calls, isEmpty);
      expect(find.text(CreatePostScreen.respectful), findsOneWidget);
    });

    testWidgets('distress first: "Are you okay?", never the AI', (
      tester,
    ) async {
      final ai = FakeAiService();
      final posts = _Posts();
      await _pump(tester, const CreatePostScreen(), ai: ai, posts: posts);
      await _writePost(
        tester,
        title: 'Everything is sial',
        story: 'I want to die, my family is so fucking cruel',
      );
      expect(find.text('Are you okay?'), findsOneWidget);
      expect(find.text('Post anyway'), findsNothing); // it cannot be posted
      expect(find.text(AiText.kinderTitle), findsNothing);
      await tester.tap(find.text('See who I can call'));
      await _frames(tester); // Get help's cat floats forever: no settle
      expect(find.byType(HelpScreen), findsOneWidget);
      expect(ai.calls, isEmpty);
      expect(posts.posted, isEmpty);
    });

    testWidgets('AI off: only the normal message, as before', (tester) async {
      final ai = FakeAiService();
      await _pump(
        tester,
        const CreatePostScreen(),
        ai: ai,
        posts: _Posts(),
        aiOn: false,
      );
      await _writePost(tester, title: 'Useless group', story: _rude);
      expect(find.text(AiText.kinderTitle), findsNothing);
      expect(find.text(CreatePostScreen.respectful), findsOneWidget);
      expect(ai.calls, isEmpty);
    });

    testWidgets('AI busy: the busy message; she can still edit it herself', (
      tester,
    ) async {
      await _pump(
        tester,
        const CreatePostScreen(),
        ai: FakeAiService(error: const AiException(AiErrorKind.busy)),
        posts: _Posts(),
      );
      await _writePost(tester, title: 'Useless group', story: _rude);
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);
      expect(
        find.text(
          'Kinder words is busy right now. Please try again in a '
          'minute.',
        ),
        findsOneWidget,
      );
      expect(find.text(AiText.useThis), findsNothing);
      expect(find.text(AiText.editMyself), findsOneWidget);
    });
  });

  group('replies work the same way', () {
    Future<void> sendReply(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField).last, text);
      await tester.tap(find.byTooltip('Send reply'));
      await _frames(tester);
    }

    testWidgets('"Use this" fills the reply box but does not send', (
      tester,
    ) async {
      final ai = FakeAiService(
        kinderText: const KinderText(content: 'I do not agree with you.'),
      );
      final posts = _Posts();
      await _pump(
        tester,
        PostDetailScreen(postId: 'p1', initialPost: _Posts.post),
        ai: ai,
        posts: posts,
      );
      await sendReply(tester, 'you are a bitch');
      expect(find.text(AiText.kinderTitle), findsOneWidget);
      await tester.tap(find.text(AiText.kinderSuggest));
      await _frames(tester);
      expect(ai.calls, ['kinderWords:  | you are a bitch']); // no title
      await tester.tap(find.text(AiText.useThis));
      await _frames(tester);

      final box = tester.widget<TextField>(find.byType(TextField).last);
      expect(box.controller!.text, 'I do not agree with you.');
      expect(posts.replies, isEmpty);
      await tester.tap(find.byTooltip('Send reply'));
      await _frames(tester);
      expect(posts.replies, ['I do not agree with you.']);
    });

    testWidgets('distress text never reaches the AI', (tester) async {
      final ai = FakeAiService();
      final posts = _Posts();
      await _pump(
        tester,
        PostDetailScreen(postId: 'p1', initialPost: _Posts.post),
        ai: ai,
        posts: posts,
      );
      await sendReply(tester, 'sial, I want to kill myself');
      expect(find.text('Are you okay?'), findsOneWidget);
      expect(find.text(AiText.kinderTitle), findsNothing);
      expect(ai.calls, isEmpty);
      expect(posts.replies, isEmpty);
    });
  });
}
