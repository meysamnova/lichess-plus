import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';

/// Starts the browser-based public OAuth sign-in flow.
void startSignIn(WidgetRef ref) {
  // The error is surfaced by the caller's [ref.listen] on [signInMutation]; ignore the rethrown
  // future so it does not become an unhandled exception.
  signInMutation.run(ref, (tsx) async {
    await tsx.get(authControllerProvider.notifier).signIn();
  }).ignore();
}
