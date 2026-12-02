import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/repositories/post_repository.dart';
import 'package:women_community_support/presentation/screens/create_post_screen.dart';

/// Bug: on a phone (web test link) tapping Post on "Write a post" did
/// nothing; on the laptop it worked.
///
/// Cause: on phone browsers Flutter closes the keyboard as soon as a finger
/// touches anything outside a text field (pointer DOWN). The page resizes,
/// the Post button jumps down under the finger, and the browser cancels
/// the touch, so the tap never lands. A laptop has no keyboard to close.
///
/// These tests run at real phone sizes with the keyboard open, and act
/// like the phone browser: if the keyboard closes while the finger is
/// still down, the touch is cancelled. (Off the web, Flutter only closes
/// the keyboard on a mouse touch outside a field, so a mouse pointer
/// stands in for the phone's finger.)

class _NoDb implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _Posts extends PostRepository {
  _Posts() : super(firestore: _NoDb(), auth: _NoAuth());

  final posted = <String>[];

  @override
  Future<String> createPost({
    required String categoryId,
    required String title,
    required String content,
    List<String>? pollOptions,
  }) async {
    posted.add('$categoryId | $title | $content');
    return 'Soft Owl';
  }
}

class _Phone {
  const _Phone(
    this.name,
    this.width,
    this.height,
    this.ratio, {
    required this.top,
    required this.bottom,
    required this.keyboard,
  });

  final String name;
  final double width, height, ratio, top, bottom, keyboard;
}

const _phones = [
  _Phone('iPhone 15', 393, 852, 3, top: 59, bottom: 34, keyboard: 336),
  _Phone('small Android', 360, 640, 2, top: 24, bottom: 0, keyboard: 260),
];

Future<_Posts> _open(WidgetTester tester, _Phone phone) async {
  tester.view.physicalSize = Size(phone.width, phone.height) * phone.ratio;
  tester.view.devicePixelRatio = phone.ratio;
  tester.view.padding = FakeViewPadding(
    top: phone.top * phone.ratio,
    bottom: phone.bottom * phone.ratio,
  );
  addTearDown(tester.view.reset);
  final posts = _Posts();
  await tester.pumpWidget(
    Provider<PostRepository>.value(
      value: posts,
      child: MaterialApp(theme: AppTheme.light, home: const CreatePostScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return posts;
}

/// Types into a field, then opens the keyboard (as the phone does).
Future<void> _type(
  WidgetTester tester,
  _Phone phone,
  String key,
  String text,
) async {
  await tester.enterText(find.byKey(ValueKey(key)), text);
  tester.view.viewInsets = FakeViewPadding(
    bottom: phone.keyboard * phone.ratio,
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// Taps Post like a phone browser does (see the top of this file).
/// Returns true if the tap landed.
Future<bool> _tapPostLikeAPhone(WidgetTester tester) async {
  final button = find.byType(FilledButton);
  // Nothing invisible on top of the button: a touch at its centre reaches
  // it (not a note, the tab bar, a SafeArea or the keyboard area).
  expect(button.hitTestable(), findsOneWidget);
  final gesture = await tester.startGesture(
    tester.getCenter(button),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump();
  if (!tester.testTextInput.isVisible) {
    // The keyboard closed under the finger: the page resizes and the
    // browser cancels the touch.
    tester.view.resetViewInsets();
    await tester.pump();
    await gesture.cancel();
    await tester.pump(const Duration(milliseconds: 300));
    return false;
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 300));
  return true;
}

void main() {
  for (final phone in _phones) {
    group(phone.name, () {
      testWidgets('typing, then one tap on Post: it posts', (tester) async {
        final posts = await _open(tester, phone);
        await tester.tap(find.byKey(const ValueKey('category-education')));
        await tester.pump(const Duration(milliseconds: 300));
        await _type(tester, phone, 'post-title', 'Group work');
        await _type(tester, phone, 'post-story', 'Nobody in my group helps.');
        expect(tester.testTextInput.isVisible, isTrue);

        // The Post button is above the keyboard, on screen.
        final rect = tester.getRect(find.byType(FilledButton));
        expect(rect.bottom, lessThanOrEqualTo(phone.height - phone.keyboard));

        expect(await _tapPostLikeAPhone(tester), isTrue);
        expect(posts.posted, [
          'education | Group work | Nobody in my group helps.',
        ]);
        // The keyboard closes once the tap has landed.
        expect(tester.testTextInput.isVisible, isFalse);
      });

      testWidgets('no category: "Pick a category" right by Post, and a buzz', (
        tester,
      ) async {
        final haptics = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final posts = await _open(tester, phone);
        await _type(tester, phone, 'post-title', 'Group work');
        await _type(tester, phone, 'post-story', 'Nobody in my group helps.');

        expect(await _tapPostLikeAPhone(tester), isTrue);
        await tester.pump(const Duration(milliseconds: 400));
        expect(posts.posted, isEmpty);

        final hint = find.text(CreatePostScreen.chooseCategory);
        expect(hint, findsOneWidget);
        // Right above the button, on screen.
        final hintRect = tester.getRect(hint);
        final buttonRect = tester.getRect(find.byType(FilledButton));
        expect(hintRect.bottom, lessThanOrEqualTo(buttonRect.top));
        expect(buttonRect.top - hintRect.bottom, lessThan(24));
        expect(hintRect.top, greaterThan(0));
        expect(haptics, contains('HapticFeedbackType.heavyImpact'));

        // Pick one, then Post works.
        await tester.tap(find.byKey(const ValueKey('category-education')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(hint, findsNothing);
        await tester.tap(find.byType(FilledButton));
        await tester.pump(const Duration(milliseconds: 300));
        expect(posts.posted, hasLength(1));
      });

      testWidgets('a problem shows right by Post, not hidden in the form', (
        tester,
      ) async {
        final posts = await _open(tester, phone);
        await tester.tap(find.byKey(const ValueKey('category-education')));
        await tester.pump(const Duration(milliseconds: 300));
        await _type(tester, phone, 'post-title', 'Hi');
        await _type(tester, phone, 'post-story', 'Short title.');
        expect(await _tapPostLikeAPhone(tester), isTrue);
        expect(posts.posted, isEmpty);
        final error = find.byKey(const ValueKey('post-error'));
        expect(error, findsOneWidget);
        expect(
          tester.getRect(error).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(FilledButton)).top),
        );
      });
    });
  }
}
