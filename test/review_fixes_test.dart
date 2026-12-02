import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/security/app_lock.dart';
import 'package:women_community_support/core/security/secure_store.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/core/utils/alias.dart';
import 'package:women_community_support/core/utils/content_filter.dart';
import 'package:women_community_support/data/models/comment.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/presentation/screens/lock/lock_screen.dart';
import 'package:women_community_support/presentation/widgets/comment_tile.dart';
import 'package:women_community_support/presentation/widgets/team_badge.dart';

/// Review fixes: lookalike names, the biometric button label, and the
/// order of the delete-post flow. (The AI gate: ai_safety_gate_test.dart;
/// the feed's "Load more": feed_scroll_test.dart; the rules:
/// tool/rules.test.mjs.)

// "Lооma Team" with Cyrillic о (U+043E): looks the same as the real name.
const _cyrillicTeam = 'Lооma Team';
// "Lοοma Buddy" with Greek ο (U+03BF).
const _greekBuddy = 'Lοοma Buddy';

Future<void> _noSecure(bool _) async {}

void main() {
  group('lookalike names', () {
    test('only plain Latin letters are real names', () {
      expect(AliasRules.isLatin('Quiet Fern'), isTrue);
      expect(AliasRules.isLatin("Bee's-Knees_2.0"), isTrue);
      expect(AliasRules.isLatin(_cyrillicTeam), isFalse);
      expect(AliasRules.isLatin(_greekBuddy), isFalse);
      expect(AliasRules.isLatin('Ｌooma Team'), isFalse); // full-width L
    });

    test('Looma Team and Looma Buddy, however they are written', () {
      for (final a in [
        'Looma Team',
        'looma team',
        'LoomaTeam',
        'Looma-Buddy',
        'L00ma Team',
        'Loom4 Buddy',
        'L0oma T3am',
      ]) {
        expect(AliasRules.isReserved(a), isTrue, reason: a);
      }
      expect(AliasRules.isReserved('Quiet Fern'), isFalse);
      expect(AliasRules.isReserved('Looma Fan'), isFalse);
    });

    test('a lookalike is shown as "Member", the real names stay', () {
      expect(AliasRules.display(_cyrillicTeam), 'Member');
      expect(AliasRules.display(_greekBuddy), 'Member');
      expect(AliasRules.display('L00ma Team'), 'Member');
      expect(AliasRules.display('Looma Team'), 'Looma Team');
      expect(AliasRules.display('Looma Buddy'), 'Looma Buddy');
      expect(AliasRules.display('Quiet Fern'), 'Quiet Fern');
    });

    test('posts and replies read from the database use it', () {
      expect(
        Post.fromMap('p1', {'alias': _cyrillicTeam, 'title': 't'}).alias,
        'Member',
      );
      expect(
        Comment.fromMap('c1', 'p1', {'alias': _greekBuddy}).alias,
        'Member',
      );
      expect(
        Comment.fromMap('c1', 'p1', {'alias': 'Looma Team'}).alias,
        'Looma Team',
      );
    });

    testWidgets('a fake "Looma Team" reply gets no team badge', (tester) async {
      Future<void> pumpTile(String alias) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CommentTile(
              comment: Comment.fromMap('c1', 'p1', {
                'alias': alias,
                'content': 'Hi',
              }),
              isAuthor: false,
            ),
          ),
        ),
      );
      await pumpTile(_cyrillicTeam);
      expect(find.byType(TeamBadge), findsNothing);
      expect(find.text('Member'), findsOneWidget);
      await pumpTile('Looma Team');
      expect(find.byType(TeamBadge), findsOneWidget);
    });

    test('a chat profile cannot be called Looma Team or Looma Buddy', () {
      for (final a in ['Looma Team', 'looma_buddy', 'L00ma Team']) {
        expect(
          ChatProfileChecks.alias(a),
          ChatProfileChecks.reservedAlias,
          reason: a,
        );
      }
      expect(ChatProfileChecks.alias('moonreader'), isNull);
    });

    test('the rules have the same checks', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, contains('function isLatinAlias(alias)'));
      expect(rules, contains("alias.matches(\"[A-Za-z0-9 ._'-]+\")"));
      expect(rules, contains("return isLatinAlias(alias) && "));
      expect(rules, contains('!isReservedAlias(d.alias)'));
    });
  });

  testWidgets('the fingerprint / face button has a label', (tester) async {
    final lock = AppLock(
      MemorySecureStore(),
      hashInBackground: false,
      setSecure: _noSecure,
    );
    await tester.runAsync(() async {
      await lock.load();
      await lock.setPin('246810');
      await lock.setBiometrics(true);
    });
    lock.lockNow();
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: LockScreen(lock: lock, autoBiometrics: false)),
      ),
    );
    expect(
      find.bySemanticsLabel('Unlock with fingerprint or Face ID'),
      findsOneWidget,
    );
    expect(LockScreen.biometricLabel, 'Unlock with fingerprint or Face ID');
    handle.dispose();
  });

  test('deleting a post: "deleting" is set before anything is deleted', () {
    final src =
        File('lib/data/repositories/post_repository.dart').readAsStringSync();
    final body = src.substring(src.indexOf('Future<void> deletePost('));
    final flag = body.indexOf("post.update({'deleting': true})");
    expect(flag, greaterThan(0));
    for (final later in [
      "collection('comments').get()",
      '_deleteAll(',
      'post.delete()',
    ]) {
      expect(body.indexOf(later), greaterThan(flag), reason: later);
    }
  });
}
