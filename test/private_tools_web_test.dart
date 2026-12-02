import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/security/app_lock.dart';
import 'package:women_community_support/core/security/pin_vault.dart';
import 'package:women_community_support/core/security/secure_store.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/encrypted_box.dart';
import 'package:women_community_support/data/journal.dart';
import 'package:women_community_support/data/local_private_data.dart';
import 'package:women_community_support/data/mood.dart';
import 'package:women_community_support/data/private_data_guard.dart';
import 'package:women_community_support/data/safety_plan.dart';
import 'package:women_community_support/presentation/screens/care/care_screen.dart';
import 'package:women_community_support/presentation/screens/care/journal_screen.dart';
import 'package:women_community_support/presentation/screens/care/mood_screen.dart';
import 'package:women_community_support/presentation/screens/lock/lock_screen.dart';
import 'package:women_community_support/presentation/screens/me/privacy_centre_screen.dart';
import 'package:women_community_support/presentation/widgets/app_lock_gate.dart';
import 'package:women_community_support/presentation/widgets/private_tool_gate.dart';

/// Mood log, journal and safety plan on the WEB: on phones only, behind a
/// Looma PIN, encrypted with keys sealed by that PIN, wiped on sign-out.

const _pin = '246810';

class _Clock {
  DateTime now = DateTime(2026, 12, 2, 10);
  DateTime call() => now;
}

Future<void> _noSecure(bool _) async {}

/// Few PBKDF2 rounds so tests are fast (the app uses 600,000).
PinVault _vault(SecureStore store) => PinVault(store, rounds: 10);

AppLock _lock(SecureStore store, PinVault vault, [_Clock? clock]) => AppLock(
  store,
  vault: vault,
  clock: (clock ?? _Clock()).call,
  hashInBackground: false,
  setSecure: _noSecure,
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _iPhone = Size(393, 2400);
const _laptop = Size(1280, 2400);

Future<void> _frames(WidgetTester tester, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _typePin(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.bySemanticsLabel(d).last);
    await tester.pump();
  }
  await _frames(tester, 5);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EncryptedBox.debugPretendWeb = true;
  });
  tearDown(() => EncryptedBox.debugPretendWeb = null);

  // ───────────────────────── Phones only ─────────────────────────

  group('phones only', () {
    Future<bool> availableAt(WidgetTester tester, Size size) async {
      _size(tester, size);
      late bool available;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              available = EncryptedBox.availableIn(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return available;
    }

    testWidgets(
      'a laptop or desktop browser: not available',
      (tester) async {
        expect(await availableAt(tester, _laptop), isFalse);
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'a phone-sized browser window: available',
      (tester) async {
        expect(await availableAt(tester, _iPhone), isTrue);
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'a mobile browser (iPhone, Android), any size: available',
      (tester) async {
        expect(await availableAt(tester, _laptop), isTrue);
      },
      variant: TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('the phone app: always available', (tester) async {
      EncryptedBox.debugPretendWeb = false;
      expect(await availableAt(tester, _laptop), isTrue);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets(
      'Care on a phone\'s browser: the three tools, no note',
      (tester) async {
        _size(tester, const Size(393, 3200));
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.light, home: const CareScreen()),
        );
        await _frames(tester);
        expect(find.text(EncryptedBox.webNote), findsNothing);
        for (final tool in [
          'How are you feeling',
          'My journal',
          'Safety plan',
        ]) {
          expect(find.text(tool), findsOneWidget);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  });

  // ───────────────────────── PIN gate ─────────────────────────

  group('the PIN gate', () {
    late MemorySecureStore store;
    late PinVault vault;
    late AppLock lock;
    late JournalStore journal;

    setUp(() async {
      store = MemorySecureStore();
      vault = _vault(store);
      lock = _lock(store, vault);
      await lock.load();
      journal = JournalStore(store, vault: vault);
    });

    Future<void> pumpOpener(
      WidgetTester tester,
      Future<void> Function(BuildContext) open,
    ) async {
      _size(tester, const Size(393, 852));
      await tester.pumpWidget(
        Provider<JournalStore>.value(
          value: journal,
          child: MaterialApp(
            theme: AppTheme.light,
            home: AppLockScope(
              lock: lock,
              child: Scaffold(
                body: Builder(
                  builder:
                      (context) => TextButton(
                        onPressed: () => open(context),
                        child: const Text('open'),
                      ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'no PIN yet: asked to set one first, then it opens',
      (tester) async {
        await pumpOpener(tester, openJournal);
        await tester.tap(find.text('open'));
        await _frames(tester, 5);
        expect(find.text(PrivateToolGate.pinTitle), findsOneWidget);
        expect(find.byType(JournalScreen), findsNothing);

        await tester.tap(find.text(PrivateToolGate.pinButton));
        await _frames(tester, 5);
        expect(find.byType(SetPinScreen), findsOneWidget);
        await _typePin(tester, _pin);
        await _typePin(tester, _pin); // the same PIN again
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await _frames(tester);

        expect(lock.enabled, isTrue);
        expect(lock.privateUnlocked, isTrue);
        expect(find.byType(JournalScreen), findsOneWidget);
        // The note on the screen.
        expect(find.text(EncryptedBox.webPhoneNote), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      '"Not now": nothing opens, no PIN is set',
      (tester) async {
        await pumpOpener(tester, openJournal);
        await tester.tap(find.text('open'));
        await _frames(tester, 5);
        await tester.tap(find.text('Not now'));
        await _frames(tester, 5);
        expect(find.byType(JournalScreen), findsNothing);
        expect(lock.enabled, isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'after a restart: the PIN again before the mood log',
      (tester) async {
        await lock.setPin(_pin);
        // A new start: Looma is locked and the keys are forgotten.
        lock = _lock(store, vault);
        await lock.load();
        expect(lock.privateUnlocked, isFalse);

        await pumpOpener(tester, (context) async {
          if (await PrivateToolGate.open(context) && context.mounted) {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder:
                    (_) => MoodScreen(store: MoodStore(store, vault: vault)),
              ),
            );
          }
        });
        await tester.tap(find.text('open'));
        await _frames(tester, 5);
        expect(find.byType(LockScreen), findsOneWidget);
        expect(find.byType(MoodScreen), findsNothing);

        await _typePin(tester, _pin);
        await _frames(tester);
        expect(lock.privateUnlocked, isTrue);
        expect(find.byType(MoodScreen), findsOneWidget);
        expect(find.text(EncryptedBox.webPhoneNote), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'a laptop browser: the note, never the PIN prompt',
      (tester) async {
        await pumpOpener(tester, openJournal);
        tester.view.physicalSize = _laptop;
        await tester.pump();
        await tester.tap(find.text('open'));
        await _frames(tester, 5);
        expect(find.text(EncryptedBox.webNote), findsOneWidget);
        expect(find.text(PrivateToolGate.pinTitle), findsNothing);
        expect(find.byType(JournalScreen), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  // ───────────────────────── Locking ─────────────────────────

  group('locked after a minute away and on every start', () {
    test('a minute in the background: locked, keys forgotten', () async {
      final store = MemorySecureStore();
      final vault = _vault(store);
      final clock = _Clock();
      final lock = _lock(store, vault, clock);
      await lock.load();
      await lock.setPin(_pin);
      await lock.setLockAfter(LockAfter.minute1);
      expect(lock.privateUnlocked, isTrue);

      // 59 seconds: still open.
      lock.onBackground();
      clock.now = clock.now.add(const Duration(seconds: 59));
      lock.onForeground();
      expect(lock.locked, isFalse);
      expect(lock.privateUnlocked, isTrue);

      // A full minute: locked.
      lock.onBackground();
      clock.now = clock.now.add(const Duration(minutes: 1));
      lock.onForeground();
      expect(lock.locked, isTrue);
      expect(lock.privateUnlocked, isFalse);

      // The PIN opens it again.
      expect(await lock.verify(_pin), PinResult.ok);
      expect(lock.privateUnlocked, isTrue);
    });

    test('every App lock time is a minute or less', () {
      for (final after in LockAfter.values) {
        expect(after.duration, lessThanOrEqualTo(const Duration(minutes: 1)));
      }
    });

    test('a new start: locked, and the data cannot be read', () async {
      final store = MemorySecureStore();
      var vault = _vault(store);
      var lock = _lock(store, vault);
      await lock.load();
      await lock.setPin(_pin);
      await MoodStore(store, vault: vault).save(
        MoodEntry(day: DateTime(2026, 12, 2), mood: Mood.low, note: 'tired'),
      );

      // Start again (a new page load): nothing in memory.
      vault = _vault(store);
      lock = _lock(store, vault);
      await lock.load();
      expect(lock.locked, isTrue);
      await expectLater(
        MoodStore(store, vault: vault).load(),
        throwsA(isA<VaultLockedException>()),
      );

      await lock.verify(_pin);
      final entries = await MoodStore(store, vault: vault).load();
      expect(entries.values.single.note, 'tired');
    });
  });

  // ───────────────────────── Encryption ─────────────────────────

  group('encrypted, with the key kept separately', () {
    test('the data key is stored sealed, never as it is', () async {
      final store = MemorySecureStore();
      final vault = _vault(store);
      await vault.unlock(_pin);
      final journal = JournalStore(store, vault: vault);
      await journal.add('Hard day');

      final sealed = base64Decode(store.values['looma.journal.key']!);
      // 12-byte nonce + 32-byte key + 16-byte tag: sealed, not a bare key.
      expect(sealed.length, 12 + 32 + 16);
      // Nothing readable anywhere in storage.
      for (final v in store.values.values) {
        expect(v.contains('Hard day'), isFalse);
      }
      // The PIN itself is never stored.
      for (final v in store.values.values) {
        expect(v.contains(_pin), isFalse);
      }
    });

    test('the same data format as the phone app', () async {
      final store = MemorySecureStore();
      final vault = _vault(store);
      await vault.unlock(_pin);
      final plan = SafetyPlanStore(store, vault: vault);
      await plan.save(const SafetyPlan(safePlace: 'Aunt Mei'));

      // Open the data key with the vault, then read the data exactly like
      // the phone app does (AES-256-GCM, nonce | text | tag, JSON).
      final key = await vault.open(store.values[SafetyPlanStore.keyKey]!);
      final cipher = AesGcm.with256bits();
      final clear = await cipher.decrypt(
        SecretBox.fromConcatenation(
          base64Decode(store.values[SafetyPlanStore.dataKey]!),
          nonceLength: cipher.nonceLength,
          macLength: cipher.macAlgorithm.macLength,
        ),
        secretKey: SecretKey(key),
      );
      expect(jsonDecode(utf8.decode(clear)), isA<Map<String, Object?>>());
      expect(utf8.decode(clear), contains('Aunt Mei'));
    });

    test('a wrong PIN does not open the vault', () async {
      final store = MemorySecureStore();
      await _vault(store).unlock(_pin);
      final again = _vault(store);
      expect(await again.unlock('000000'), isFalse);
      expect(again.unlocked, isFalse);
      expect(await again.unlock(_pin), isTrue);
    });

    test('a new PIN keeps the data; the old PIN stops working', () async {
      final store = MemorySecureStore();
      final vault = _vault(store);
      final lock = _lock(store, vault);
      await lock.load();
      await lock.setPin(_pin);
      final journal = JournalStore(store, vault: vault);
      await journal.add('kept');

      await lock.setPin('135790');
      final fresh = _vault(store);
      expect(await fresh.unlock(_pin), isFalse);
      expect(await fresh.unlock('135790'), isTrue);
      final entries = await JournalStore(store, vault: fresh).load();
      expect(entries.single.text, 'kept');
    });
  });

  // ───────────────────────── Sign out = wipe ─────────────────────────

  group('signing out wipes it', () {
    test('signed in, then out: wiped', () async {
      var wipes = 0;
      final guard = PrivateDataGuard(wipe: () async => wipes++);
      await guard.onUser('her-uid');
      await guard.onUser('her-uid'); // a token refresh
      expect(wipes, 0);
      await guard.onUser(null);
      expect(wipes, 1);
    });

    test('nobody signed in at start, or another account: wiped', () async {
      var wipes = 0;
      final guard = PrivateDataGuard(wipe: () async => wipes++);
      await guard.onUser(null);
      expect(wipes, 1);
      await guard.onUser('her-uid');
      await guard.onUser('someone-else');
      expect(wipes, 2);
    });

    test('the wipe removes the data and the vault', () async {
      final store = MemorySecureStore();
      final vault = _vault(store);
      await vault.unlock(_pin);
      final mood = MoodStore(store, vault: vault);
      final journal = JournalStore(store, vault: vault);
      final plan = SafetyPlanStore(store, vault: vault);
      await mood.save(MoodEntry(day: DateTime(2026), mood: Mood.okay));
      await journal.add('x');
      await plan.save(const SafetyPlan(safePlace: 'x'));
      final local = LocalPrivateData(
        moodLog: mood,
        journal: journal,
        safetyPlan: plan,
      );
      await PrivateDataGuard(
        wipe: () async {
          await local.deleteAll();
          await vault.wipe();
        },
      ).onUser(null);
      expect(
        store.values.keys.where((k) => !k.startsWith('looma.lock')),
        isEmpty,
      );
      expect(vault.unlocked, isFalse);
    });

    testWidgets('Privacy centre: "Remove my private data from this phone"', (
      tester,
    ) async {
      _size(tester, const Size(393, 6000));
      final store = MemorySecureStore();
      final vault = _vault(store);
      final lock = _lock(store, vault);
      await tester.runAsync(() async {
        await lock.load();
        await lock.setPin(_pin);
        await JournalStore(store, vault: vault).add('x');
      });
      final local = LocalPrivateData(
        moodLog: MoodStore(store, vault: vault),
        journal: JournalStore(store, vault: vault),
        safetyPlan: SafetyPlanStore(store, vault: vault),
      );
      await tester.pumpWidget(
        Provider<LocalPrivateData>.value(
          value: local,
          child: MaterialApp(
            theme: AppTheme.light,
            home: AppLockScope(lock: lock, child: const PrivacyCentreScreen()),
          ),
        ),
      );
      await _frames(tester);
      final button = find.byKey(const ValueKey('remove-local-data'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await _frames(tester, 5);
      await tester.tap(find.text('Remove'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await _frames(tester, 5);
      expect(find.text(PrivacyCentreScreen.removeLocalDone), findsOneWidget);
      expect(store.values.containsKey('looma.journal.data'), isFalse);
      expect(store.values.containsKey(PinVault.sealedKey), isFalse);
    });

    test('the Privacy centre says how it works on the web', () {
      final text = PrivacyCentreScreen.sections.map((s) => s.$2).join(' ');
      expect(text, contains('On the web they work on phones only'));
      expect(text, contains('Looma PIN'));
      expect(text, contains('Signing out removes them'));
    });
  });
}
