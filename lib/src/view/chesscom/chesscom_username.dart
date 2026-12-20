import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/binding/binding.dart';
import 'package:material_ui/material_ui.dart';

/// SharedPreferences key for the chess.com username shown in the Chess.com tab.
const kChessComUsernameKey = 'chesscom.username';

/// Default chess.com username: empty on purpose. Each user sets their own
/// username in Settings (or from the Chess.com tab itself).

final _usernameRegExp = RegExp(r'^[A-Za-z0-9_-]{3,25}$');

/// Whether [username] looks like a valid chess.com username.
bool isValidChessComUsername(String username) => _usernameRegExp.hasMatch(username.trim());

/// The chess.com username whose games the Chess.com tab lists.
final chessComUsernameProvider = NotifierProvider<ChessComUsernameNotifier, String>(
  ChessComUsernameNotifier.new,
  name: 'ChessComUsernameProvider',
);

class ChessComUsernameNotifier() extends Notifier<String> {
  @override
  String build() {
    final stored = LichessBinding.instance.sharedPreferences.getString(kChessComUsernameKey);
    return stored?.trim() ?? '';
  }

  Future<void> setUsername(String username) async {
    final trimmed = username.trim();
    await LichessBinding.instance.sharedPreferences.setString(kChessComUsernameKey, trimmed);
    state = trimmed;
  }
}

/// Shows a dialog to edit the chess.com username. Returns true if it changed.
Future<bool> showChessComUsernameDialog(BuildContext context, WidgetRef ref) async {
  final current = ref.read(chessComUsernameProvider);
  final controller = TextEditingController(text: current);
  final formKey = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Chess.com username'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Username',
              hintText: 'e.g. meysamnova',
              helperText: 'Games of this chess.com account are shown in the Chess.com tab.',
            ),
            validator: (value) {
              final username = value?.trim() ?? '';
              if (username.isEmpty) return 'Enter a chess.com username.';
              if (!isValidChessComUsername(username)) {
                return 'Use 3-25 letters, numbers, "-" or "_".';
              }
              return null;
            },
            onFieldSubmitted: (_) {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
  controller.dispose();
  if (result == null || result == current) return false;
  await ref.read(chessComUsernameProvider.notifier).setUsername(result);
  return true;
}
