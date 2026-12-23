import 'package:fast_immutable_collections/fast_immutable_collections.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/game/game_repository_providers.dart';
import 'package:lichess_mobile/src/network/http.dart';

import 'package:lichess_mobile/src/view/analysis/server_analysis.dart';
import 'package:lichess_mobile/src/widgets/game_summary_table.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_helpers.dart';
import '../../test_provider_scope.dart';

void main() {
  const gameId = GameId('aBcDeFgH');
  const noAnalysisResponse = '''
{"id":"aBcDeFgH","rated":false,"source":"import","variant":"standard","speed":"blitz","perf":"blitz","createdAt":1673443822389,"lastMoveAt":1673444036416,"status":"resign","players":{"white":{"name":"White"},"black":{"name":"Black"}},"winner":"white","moves":"e4 e5 Nf3"}
''';
  const analysisResponse = '''
{"id":"aBcDeFgH","rated":false,"source":"import","variant":"standard","speed":"blitz","perf":"blitz","createdAt":1673443822389,"lastMoveAt":1673444036416,"status":"resign","players":{"white":{"name":"White","analysis":{"inaccuracy":0,"mistake":0,"blunder":0}},"black":{"name":"Black","analysis":{"inaccuracy":0,"mistake":0,"blunder":0}}},"winner":"white","moves":"e4 e5 Nf3","analysis":[{"eval":23,"best":"g1f3","variation":"Nf3 Nc6"},{"eval":-18}]}
''';

  testWidgets('shows games without stored server analysis without offering a request', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = MockClient((request) {
      requests.add(request);
      if (request.url.path == '/game/export/$gameId') {
        expect(request.url.queryParameters['evals'], '1');
        return mockResponse(noAnalysisResponse, 200);
      }
      return mockResponse('', 404);
    });

    final app = await makeTestProviderScopeApp(
      tester,
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            final archivedGame = ref.watch(archivedGameProvider(gameId)).value;
            return ServerAnalysisSummary(
              serverAnalysisSource: null,
              playersAnalysis: archivedGame?.playersAnalysis,
              pgnHeaders: IMap<String, String>(const {}),
              acplChartParams: null,
            );
          },
        ),
      ),
      overrides: {
        lichessClientProvider: lichessClientProvider.overrideWith((ref) {
          return LichessClient(client, ref);
        }),
      },
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(requests.where((request) => request.method != 'GET'), isEmpty);
    expect(find.text('No server analysis is available for this game.'), findsOneWidget);
  });

  testWidgets('offers to open the game in the official app when there is no analysis', (
    tester,
  ) async {
    var opened = false;
    final app = await makeTestProviderScopeApp(
      tester,
      home: Scaffold(
        body: ServerAnalysisSummary(
          serverAnalysisSource: null,
          playersAnalysis: null,
          pgnHeaders: IMap<String, String>(const {}),
          acplChartParams: null,
          onOpenInOfficialApp: () async {
            opened = true;
          },
        ),
      ),
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(find.text('No server analysis is available for this game.'), findsOneWidget);
    await tester.tap(find.text('Open in official Lichess app'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  testWidgets('retrieves and displays existing server analysis', (tester) async {
    final requests = <http.Request>[];
    final client = MockClient((request) {
      requests.add(request);
      if (request.url.path == '/game/export/$gameId') {
        expect(request.url.queryParameters['evals'], '1');
        return mockResponse(analysisResponse, 200);
      }
      return mockResponse('', 404);
    });

    final app = await makeTestProviderScopeApp(
      tester,
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            final archivedGame = ref.watch(archivedGameProvider(gameId)).value;
            return ServerAnalysisSummary(
              serverAnalysisSource: null,
              playersAnalysis: archivedGame?.playersAnalysis,
              pgnHeaders: IMap<String, String>(const {}),
              acplChartParams: null,
            );
          },
        ),
      ),
      overrides: {
        lichessClientProvider: lichessClientProvider.overrideWith((ref) {
          return LichessClient(client, ref);
        }),
      },
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(requests.where((request) => request.url.path == '/game/export/$gameId'), hasLength(1));
    expect(find.byType(GameSummaryTable), findsOneWidget);
    expect(find.text('No server analysis is available for this game.'), findsNothing);
  });
}
