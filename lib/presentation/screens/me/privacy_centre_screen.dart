import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/ai_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../data/ai/ai_config.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/auth/sign_in_cancel.dart';
import '../../../data/local_private_data.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/post_repository.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/content_width.dart';
import '../../widgets/ios.dart';
import '../../widgets/looma_button.dart';
import '../../widgets/quick_exit_button.dart';
import '../../widgets/app_lock_gate.dart';

/// Plain words on who can see what, and "Delete my account and data".
class PrivacyCentreScreen extends StatefulWidget {
  const PrivacyCentreScreen({super.key, this.deleteFirst = false});

  /// Opened from "Delete my account and data" on Me: the delete card is
  /// at the top (same confirmation as always).
  final bool deleteFirst;

  /// If confirming it is her (Google or password) has not finished by then,
  /// the screen stops waiting.
  static const Duration confirmTimeout = Duration(seconds: 60);

  static const String confirmTimeoutMessage =
      'Confirming it is you did not finish. Please try again.';

  /// The confirmation before deleting everything.
  static const String deleteConfirmMessage =
      'This deletes your posts, replies, saved posts, chat profile and '
      'private profile, then your login. It also deletes your mood log, '
      'journal and safety plan from this phone. It cannot be undone.';

  /// When the phone's private data could not be deleted.
  static const String localDeleteFailedTitle =
      'Some private notes are still on this phone';
  static const String localDeleteFailedMessage =
      'Your posts, replies and online profile are deleted. But your mood '
      'log, journal or safety plan could not be removed from this phone. '
      'Your login is kept until they are, so nothing is left behind '
      'without you knowing. Try again?';

  /// The summary on the page, above the button.
  static const String deleteSummary =
      'Deletes your posts, replies, saved posts, chat profile and private '
      'profile, then your login. Your mood log, journal and safety plan are '
      'deleted from this phone too. "Me too" taps, poll votes and reports '
      'you made stay, with no name or account attached.';

  /// "Remove my private data from this phone".
  static const String removeLocalTitle = 'Private data on this phone';
  static const String removeLocalBody =
      'Your mood log, journal, safety plan and saved guides. Your account '
      'and posts stay.';
  static const String removeLocalButton =
      'Remove my private data from this phone';
  static const String removeLocalConfirm =
      'Your mood log, journal, safety plan and saved guides are deleted from '
      'this phone. This cannot be undone.';
  static const String removeLocalDone = 'Removed from this phone';

  /// The text blocks, kept here so a test can check the honest parts.
  static const List<(String, String)> sections = [
    ...baseSections,
    if (AiConfig.enabled) (AiText.aiPrivacyTitle, AiText.aiPrivacy),
    if (AiConfig.enabled) (AiText.buddyPrivacyTitle, AiText.buddyPrivacy),
  ];

  static const List<(String, String)> baseSections = [
    (
      'What other women can see',
      'In Discuss: your posts and replies, under a random alias that changes '
          'in every discussion.\n'
          'In Connect, only while "Open to chat" is on: your chat alias, '
          'avatar, interests, what you are looking for and your bio.\n'
          'Never: your name, email, birth year, or which posts are yours. '
          'Your chat profile is kept separate, so nobody can link it to your '
          'posts.',
    ),
    (
      'What moderators can see',
      'Posts and replies that someone reported, so they can decide what to '
          'do. They never see who wrote them.',
    ),
    (
      'What the project owner can see',
      'To be honest about the limits: the person who runs Looma\'s database '
          'can technically see everything stored in it. That includes your '
          'email (and, if you use Google, the name on your Google account), '
          'the name you asked Looma to call you, your birth year, which '
          'posts and replies are yours, your saved posts and your chat '
          'profile. Avoid sharing names, places or '
          'details that could identify you or others.',
    ),
    (
      '"Women only"',
      'Everyone confirms they are a woman when they join. Looma cannot '
          'prove it, so stay careful, especially in private chats.',
    ),
    (
      'Kept only on this phone',
      'Your mood log, journal and safety plan (encrypted), and settings like '
          'Dark mode, Gentle mode and Reduce motion. These never leave your '
          'phone.\n'
          'On the web they work on phones only, and need a Looma PIN. They '
          'are locked with it every time you open Looma and after a minute '
          'away, and are saved only in that browser: if you delete Looma '
          'from your Home Screen or clear browser data, they are gone. '
          'Signing out removes them from the phone.',
    ),
    (
      'The Weather disguise',
      'To show a real forecast, the Weather disguise sends the city you '
          'chose to Open-Meteo, a free weather service (first the city name, '
          "then that city's place on the map). Nothing else: not your "
          'account, your posts or anything you wrote. Like any website, '
          "Open-Meteo can see your phone's internet address.",
    ),
  ];

  @override
  State<PrivacyCentreScreen> createState() => _PrivacyCentreScreenState();
}

class _PrivacyCentreScreenState extends State<PrivacyCentreScreen> {
  bool _deleting = false;

  /// A delete is under way (from the first tap to the end): more taps are
  /// ignored.
  bool _busy = false;

  /// Waiting for Google or the password check: the button shows a spinner.
  bool _confirming = false;

  /// Whatever happens (done, error, cancel, no answer) the button works
  /// again afterwards.
  Future<void> _deleteAccount() async {
    if (_busy) return; // already running: ignore the second tap
    setState(() => _busy = true);
    try {
      await _runDelete();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _confirming = false;
        });
      }
    }
  }

  /// Deletes the private data on this device (and, on the web, the PIN
  /// vault that sealed it). The account stays.
  Future<void> _removeLocalData() async {
    final local = context.read<LocalPrivateData>();
    final vault = AppLockScope.maybeOf(context)?.vault;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showConfirmDialog(
      context,
      title: 'Remove your private data?',
      message: PrivacyCentreScreen.removeLocalConfirm,
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!yes) return;
    final ok = await local.deleteAll();
    try {
      await vault?.wipe();
    } catch (_) {}
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? PrivacyCentreScreen.removeLocalDone
              : PrivacyCentreScreen.localDeleteFailedTitle,
        ),
      ),
    );
  }

  Future<void> _runDelete() async {
    final posts = context.read<PostRepository>();
    final chat = context.read<ChatRepository>();
    final local = context.read<LocalPrivateData>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    // Rules: no deleting within a minute of posting (stops the post limit
    // being dodged by deleting and re-creating the account record).
    try {
      final wait = await posts.waitBeforeAccountDeletion().timeout(
        PrivacyCentreScreen.confirmTimeout,
      );
      if (wait > Duration.zero) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'You posted less than a minute ago. Please wait '
              '${wait.inSeconds + 1} seconds, then try again.',
            ),
          ),
        );
        return;
      }
    } catch (_) {
      // Could not check (offline?): the delete below will say so.
    }
    if (!mounted) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete your account?',
      message: PrivacyCentreScreen.deleteConfirmMessage,
      confirmLabel: 'Delete everything',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    // Firebase needs a recent sign-in before it deletes a login.
    try {
      String? password;
      if (posts.signInMethod == SignInMethod.password) {
        password = await _askPassword();
        if (password == null || !mounted) return;
      }
      setState(() => _confirming = true);
      final ok = await posts
          .reauthenticate(password: password)
          .timeout(PrivacyCentreScreen.confirmTimeout);
      // Cancelled (closed the Google window, back, no account): quietly
      // back to normal.
      if (!ok) return;
    } on TimeoutException {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(PrivacyCentreScreen.confirmTimeoutMessage),
        ),
      );
      return;
    } catch (e) {
      if (isSignInCancel(e)) return;
      final wrongPassword =
          e is FirebaseAuthException &&
          (e.code == 'wrong-password' || e.code == 'invalid-credential');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            wrongPassword
                ? 'That password is not right.'
                : 'Could not confirm it is you. Please try again.',
          ),
        ),
      );
      return;
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
    if (!mounted) return;

    setState(() => _deleting = true);
    try {
      await chat.deleteMine();
      await posts.deleteMyContent();
      // Also on this phone: mood log, journal and safety plan. Only when
      // that worked is the login deleted.
      final outcome = await AccountDeletion.finish(
        deleteLocal: local.deleteAll,
        deleteLogin: posts.deleteLogin,
        askRetry: _askRetryLocalDelete,
      );
      if (outcome == DeletionOutcome.loginKept) {
        if (!mounted) return;
        setState(() => _deleting = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Your account is kept until the private notes on this phone '
              'are deleted. Open "Delete my account" again to finish.',
            ),
          ),
        );
        return;
      }
      // Signed out now: go back to the start (the sign-in screens).
      navigator.popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not delete everything. Check your connection and try '
            'again; it continues where it stopped.',
          ),
        ),
      );
    }
  }

  /// Her email for the "Signed in as" line; nothing if it cannot be read.
  static String? _signedInEmail() {
    try {
      return FirebaseAuth.instance.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  /// Said plainly when the phone's private data could not be deleted.
  Future<bool> _askRetryLocalDelete() async {
    if (!mounted) return false;
    return showConfirmDialog(
      context,
      title: PrivacyCentreScreen.localDeleteFailedTitle,
      message: PrivacyCentreScreen.localDeleteFailedMessage,
      confirmLabel: 'Try again',
      cancelLabel: 'Not now',
    );
  }

  Future<String?> _askPassword() => showTextDialog(
    context,
    title: 'Confirm it is you',
    message: 'Type your password to delete your account.',
    placeholder: 'Password',
    confirmLabel: 'Continue',
    obscure: true,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    final email = _signedInEmail();

    final deleteCard = Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Delete my account and data',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            PrivacyCentreScreen.deleteSummary,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          LoomaButton.outline(
            label:
                _deleting
                    ? 'Deleting…'
                    : _confirming
                    ? 'Confirming…'
                    : 'Delete my account',
            loading: _deleting || _confirming,
            onPressed: _busy ? null : _deleteAccount,
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: loomaNavBar(
        context,
        title: 'Privacy centre',
        trailing: const QuickExitButton(),
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          child: AbsorbPointer(
            absorbing: _deleting,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.lg,
                AppSpacing.screenHorizontal,
                AppSpacing.xxl,
              ),
              children: [
                if (widget.deleteFirst) ...[
                  deleteCard,
                  const SizedBox(height: AppSpacing.xl),
                ],
                if (email != null) ...[
                  Text(
                    'Signed in as $email',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Only you see this. Your email is used to sign in and is '
                    'never shown next to anything you write.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
                for (final (title, body) in PrivacyCentreScreen.sections) ...[
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(body, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.xl),
                ],
                Text('Quick exit', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Tap Quick exit at the top of any page and Looma is '
                  'replaced by a weather screen straight away. To come back, '
                  'press and hold anywhere for 1 second, or tap the '
                  'temperature 3 times. With the calculator, type your PIN '
                  'and press =.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                LoomaButton.outline(
                  label: 'Practice Quick exit',
                  onPressed: () => QuickExit.practice(context),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  PrivacyCentreScreen.removeLocalTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  PrivacyCentreScreen.removeLocalBody,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                LoomaButton.outline(
                  key: const ValueKey('remove-local-data'),
                  label: PrivacyCentreScreen.removeLocalButton,
                  onPressed: _removeLocalData,
                ),
                const SizedBox(height: AppSpacing.xl),
                if (!widget.deleteFirst) deleteCard,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
