import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/binding/binding.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/game/game_repository.dart';
import 'package:lichess_mobile/src/network/http.dart';
import 'package:lichess_mobile/src/tab_navigation.dart';
import 'package:lichess_mobile/src/view/account/account_menu.dart';
import 'package:lichess_mobile/src/view/analysis/analysis_screen.dart';
import 'package:lichess_mobile/src/view/chesscom/chesscom_username.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

const _kImportsCacheKey = 'chesscom.imports.v2';

class const _ChessComGame({
  required final String url,
  required final String pgn,
  required final String opponent,
  required final int opponentRating,
  required final int myRating,
  required final Side mySide,
  required final String resultLabel,
  required final String timeClass,
  required final String timeControl,
  required final DateTime endTime,
});

class const _ImportedGame(final String lichessId, final bool analysisRequested);

final _chessComGamesProvider = FutureProvider.autoDispose.family<List<_ChessComGame>, String>((
  ref,
  username,
) async {
  if (!isValidChessComUsername(username)) {
    throw Exception(
      '"$username" is not a valid chess.com username. '
      'Set a valid username in Settings or with the edit button above.',
    );
  }
  final client = ref.read(sessionlessClientProvider);
  final String archivesBody;
  try {
    archivesBody = await client.read(
      Uri.parse('https://api.chess.com/pub/player/${username.toLowerCase()}/games/archives'),
    );
  } catch (_) {
    throw Exception(
      'Could not load games for "$username" from Chess.com. '
      'Check the username and your connection, then pull to refresh.',
    );
  }
  final archivesJson = jsonDecode(archivesBody) as Map<String, dynamic>;
  final archives = (archivesJson['archives'] as List<dynamic>).cast<String>();
  if (archives.isEmpty) return const [];

  final games = <_ChessComGame>[];
  // Newest month first; fetch the previous month too if this month has few games.
  for (final archiveUrl in archives.reversed.take(2)) {
    final body = await client.read(Uri.parse(archiveUrl));
    final json = jsonDecode(body) as Map<String, dynamic>;
    final rawGames = (json['games'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    for (final raw in rawGames.reversed) {
      final game = _parseGame(raw, username);
      if (game != null) games.add(game);
      if (games.length >= 60) break;
    }
    if (games.length >= 30) break;
  }
  return games;
});

_ChessComGame? _parseGame(Map<String, dynamic> raw, String username) {
  if (raw['rules'] != 'chess') return null;
  final pgn = raw['pgn'] as String?;
  final url = raw['url'] as String?;
  if (pgn == null || url == null) return null;
  final white = raw['white'] as Map<String, dynamic>;
  final black = raw['black'] as Map<String, dynamic>;
  final iAmWhite = (white['username'] as String).toLowerCase() == username.toLowerCase();
  final me = iAmWhite ? white : black;
  final opponent = iAmWhite ? black : white;
  final myResult = me['result'] as String? ?? '';
  final opponentResult = opponent['result'] as String? ?? '';
  final resultLabel = myResult == 'win'
      ? 'Win'
      : opponentResult == 'win'
      ? 'Loss'
      : 'Draw';
  return _ChessComGame(
    url: url,
    pgn: pgn,
    opponent: opponent['username'] as String? ?? '?',
    opponentRating: (opponent['rating'] as num?)?.toInt() ?? 0,
    myRating: (me['rating'] as num?)?.toInt() ?? 0,
    mySide: iAmWhite ? Side.white : Side.black,
    resultLabel: resultLabel,
    timeClass: raw['time_class'] as String? ?? '',
    timeControl: raw['time_control'] as String? ?? '',
    endTime: DateTime.fromMillisecondsSinceEpoch(((raw['end_time'] as num?)?.toInt() ?? 0) * 1000),
  );
}

Map<String, _ImportedGame> _readImportsCache() {
  final stored = LichessBinding.instance.sharedPreferences.getString(_kImportsCacheKey);
  if (stored == null) return {};
  try {
    final json = jsonDecode(stored) as Map<String, dynamic>;
    return json.map((key, value) {
      final entry = value as Map<String, dynamic>;
      return MapEntry(
        key,
        _ImportedGame(entry['id'] as String, entry['analysis'] as bool? ?? false),
      );
    });
  } catch (_) {
    return {};
  }
}

Future<void> _writeImportsCache(Map<String, _ImportedGame> cache) {
  return LichessBinding.instance.sharedPreferences.setString(
    _kImportsCacheKey,
    jsonEncode({
      for (final entry in cache.entries)
        entry.key: {'id': entry.value.lichessId, 'analysis': entry.value.analysisRequested},
    }),
  );
}

/// Tab showing the configured chess.com account's games, each with a one-tap
/// button that imports the game to Lichess, requests server computer
/// analysis and opens the analysis screen inside the app.
class const ChessComTabScreen({super.key}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<ChessComTabScreen> createState() => _ChessComTabScreenState();
}

class _ChessComTabScreenState() extends ConsumerState<ChessComTabScreen> {
  late Map<String, _ImportedGame> _imports;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _imports = _readImportsCache();
  }

  Future<void> _analyse(_ChessComGame game, String username) async {
    if (_busy.contains(game.url)) return;
    final authUser = ref.read(authControllerProvider);
    if (authUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sign in to your Lichess account first (account icon, top right). '
            'Use "Sign in with an email" if browser sign-in fails.',
          ),
        ),
      );
      return;
    }
    final cacheKey = '${username.toLowerCase()}|${game.url}';
    setState(() => _busy.add(game.url));
    try {
      var imported = _imports[cacheKey];
      if (imported == null) {
        final client = ref.read(lichessClientProvider);
        final body = await client.postRead(
          Uri(path: '/api/import'),
          headers: const {'Accept': 'application/json'},
          body: {'pgn': game.pgn},
        );
        final json = jsonDecode(body) as Map<String, dynamic>;
        final id = json['id'] as String;
        imported = _ImportedGame(id, false);
        _imports = {..._imports, cacheKey: imported};
        await _writeImportsCache(_imports);
        if (mounted) setState(() {});
      }
      final current = imported;
      if (!current.analysisRequested) {
        try {
          await ref.read(gameRepositoryProvider).requestServerAnalysis(GameId(current.lichessId));
          imported = _ImportedGame(current.lichessId, true);
          _imports = {..._imports, cacheKey: imported};
          await _writeImportsCache(_imports);
        } catch (_) {
          // Already analysed, daily limit reached, or similar: still open the
          // analysis screen, where the graph / local engine is available.
        }
      }
      if (!mounted) return;
      await Navigator.of(context).pushHidingTabBar(
        AnalysisScreen.buildRoute(
          AnalysisOptions.archivedGame(orientation: game.mySide, gameId: GameId(current.lichessId)),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import/analysis failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(game.url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = ref.watch(chessComUsernameProvider);
    final gamesAsync = ref.watch(_chessComGamesProvider(username));
    final authUser = ref.watch(authControllerProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) {
          ref.read(currentBottomTabProvider.notifier).state = BottomTab.chesscom;
        }
      },
      child: PlatformScaffold(
        appBar: PlatformAppBar(
          title: const Text('Chess.com games'),
          centerTitle: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Change chess.com username',
              onPressed: () => showChessComUsernameDialog(context, ref),
            ),
            const AccountMenuButton(),
          ],
        ),
        body: username.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_search_outlined, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'Set your chess.com username to see your games here.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'You can also change it later in Settings.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () => showChessComUsernameDialog(context, ref),
                        child: const Text('Set chess.com username'),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(_chessComGamesProvider(username));
                  await ref.read(_chessComGamesProvider(username).future);
                },
                child: switch (gamesAsync) {
                  AsyncData(:final value) when value.isEmpty => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No standard chess games found for "$username". '
                          'Check the username in Settings or with the edit button above, '
                          'then pull to refresh.',
                        ),
                      ),
                    ],
                  ),
                  AsyncData(:final value) => ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: value.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Text(
                            authUser == null
                                ? '$username — sign in to Lichess first (account icon, top right; '
                                      '"Sign in with an email" works if browser sign-in fails), '
                                      'then tap Analyze.'
                                : '$username — tap Analyze: the game is imported automatically '
                                      'and server analysis is requested.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        );
                      }
                      final game = value[index - 1];
                      final imported = _imports['${username.toLowerCase()}|${game.url}'];
                      final busy = _busy.contains(game.url);
                      final date =
                          '${game.endTime.year}/${game.endTime.month.toString().padLeft(2, '0')}/${game.endTime.day.toString().padLeft(2, '0')}';
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: ListTile(
                          leading: Icon(
                            game.mySide == Side.white ? Icons.circle_outlined : Icons.circle,
                          ),
                          title: Text('vs ${game.opponent} (${game.opponentRating})'),
                          subtitle: Text(
                            '${game.resultLabel} • ${game.mySide == Side.white ? 'White' : 'Black'} (${game.myRating}) • '
                            '${game.timeClass} ${game.timeControl} • $date',
                          ),
                          trailing: FilledButton(
                            onPressed: busy ? null : () => _analyse(game, username),
                            child: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(imported == null ? 'Analyze' : 'View analysis'),
                          ),
                          onTap: busy ? null : () => _analyse(game, username),
                        ),
                      );
                    },
                  ),
                  AsyncError(:final error) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('Could not load Chess.com games.\n$error'),
                      ),
                    ],
                  ),
                  _ => const Center(child: CircularProgressIndicator.adaptive()),
                },
              ),
      ),
    );
  }
}
