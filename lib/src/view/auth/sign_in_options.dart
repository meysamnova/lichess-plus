import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/tab_navigation.dart';
import 'package:lichess_mobile/src/view/auth/email_login_screen.dart';
import 'package:lichess_mobile/src/widgets/adaptive_action_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user pick how to sign in, then starts the chosen flow.
///
/// The OAuth browser flow is the default, but it is unreliable on some Android browsers and OEMs,
/// hence the email login code alternative.
///
/// Failures of the browser flow are reported through [signInMutation], so callers are expected to
/// already listen to it with `showSignInErrorSnackBar`.
Future<void> showSignInOptions(BuildContext context, WidgetRef ref) {
  final navigator = Navigator.of(context);

  return showAdaptiveActionSheet<void>(
    context: context,
    // Browser sign-in returns via org.lichess.mobile://login-callback, which
    // the official Lichess app also claims (the server only allows the
    // web:mobile scope for that redirect origin), so tell the user to pick
    // this app in the Android chooser, and how to reset a wrong default.
    title: const Text(
      'Browser sign-in tip: when Android asks which app to open, choose '
      '"Lichess Plus". If it opens the official Lichess app instead, clear '
      'its defaults first: Settings > Apps > Lichess > Open by default > '
      'Clear defaults, then try again.',
    ),
    actions: [
      // Email code first: it never leaves the app, so it cannot be claimed
      // by the official Lichess app; it is the reliable sign-in path here.
      BottomSheetAction(
        makeLabel: (context) => const Text('Sign in with an email code (recommended)'),
        leading: const Icon(Icons.mail_outline),
        onPressed: () {
          navigator.pushHidingTabBar(EmailLoginScreen.buildRoute());
        },
      ),
      BottomSheetAction(
        makeLabel: (context) => const Text('Sign in with the browser'),
        leading: const Icon(Icons.open_in_browser),
        onPressed: () {
          // The error is surfaced by the caller's [ref.listen] on [signInMutation]; ignore the
          // rethrown future so it does not become an unhandled exception.
          signInMutation.run(ref, (tsx) async {
            await tsx.get(authControllerProvider.notifier).signIn();
          }).ignore();
        },
      ),
    ],
  );
}
