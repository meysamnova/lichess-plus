import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lichess_mobile/src/model/auth/auth_repository.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/network/http.dart';
import 'package:lichess_mobile/src/view/chesscom/chesscom_tab_screen.dart';
import 'package:lichess_mobile/src/view/chesscom/chesscom_username.dart';
import 'package:material_ui/material_ui.dart';

import '../../model/auth/auth_repository_test.dart' show FakeFlutterAppAuth;
import '../../model/auth/fake_auth_storage.dart';
import '../../network/fake_http_client_factory.dart';
import '../../test_provider_scope.dart';

const _exportedGame = '''
{"id":"qVChCOTc","rated":false,"variant":"standard","speed":"blitz","perf":"blitz",
"createdAt":1673443822389,"lastMoveAt":1673444036416,"status":"mate","source":"import",
"players":{"white":{"user":{"name":"testuser","id":"testuser"},"rating":1200},
"black":{"user":{"name":"opponent","id":"opponent"},"rating":1250}},"winner":"white",
"moves":"e4 e5","clock":{"initial":300,"increment":0}}
''';

void main() {
  testWidgets('the signed-out chess.com game action starts browser sign-in', (tester) async {
    var authorizationCount = 0;
    final archiveUri = Uri.parse('https://api.chess.com/pub/player/testuser/games/2025/01');
    final app = await makeTestProviderScopeApp(
      tester,
      home: const ChessComTabScreen(),
      defaultPreferences: {kChessComUsernameKey: 'testuser'},
      overrides: {
        appAuthProvider: appAuthProvider.overrideWith(
          (ref) => FakeFlutterAppAuth((request) {
            authorizationCount++;
            return Future.error(Exception('authorization failed'));
          }),
        ),
        httpClientFactoryProvider: httpClientFactoryProvider.overrideWith((ref) {
          return FakeHttpClientFactory(
            () => MockClient((request) async {
              if (internetCheckUris.contains(request.url)) {
                return http.Response('', 200);
              }
              if (request.url.host == 'api.chess.com' &&
                  request.url.path.endsWith('/games/archives')) {
                return http.Response(
                  jsonEncode({
                    'archives': [archiveUri.toString()],
                  }),
                  200,
                );
              }
              if (request.url == archiveUri) {
                return http.Response(
                  jsonEncode({
                    'games': [
                      {
                        'rules': 'chess',
                        'pgn': '[Event "Live Chess"]\n\n1. e4 e5 1-0',
                        'url': 'https://www.chess.com/game/live/123',
                        'white': {'username': 'testuser', 'rating': 1200, 'result': 'win'},
                        'black': {'username': 'opponent', 'rating': 1250, 'result': 'checkmated'},
                        'time_class': 'blitz',
                        'time_control': '600',
                        'end_time': 1735689600,
                      },
                    ],
                  }),
                  200,
                );
              }
              return http.Response('', 200);
            }),
          );
        }),
      },
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    final signInButton = find.widgetWithText(FilledButton, 'Sign in');
    expect(signInButton, findsOneWidget);
    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(authorizationCount, 1);
  });

  testWidgets('imports and opens the game without requesting new server analysis', (tester) async {
    final requests = <http.Request>[];
    final launchedUrls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          launchedUrls.add((call.arguments as Map)['url'] as String);
        }
        return true;
      },
    );
    const gameId = 'qVChCOTc';
    final archiveUri = Uri.parse('https://api.chess.com/pub/player/testuser/games/2025/01');
    final app = await makeTestProviderScopeApp(
      tester,
      home: const ChessComTabScreen(),
      authUser: fakeAuthUser,
      defaultPreferences: {kChessComUsernameKey: 'testuser'},
      overrides: {
        httpClientFactoryProvider: httpClientFactoryProvider.overrideWith((ref) {
          return FakeHttpClientFactory(
            () => MockClient((request) async {
              if (internetCheckUris.contains(request.url)) {
                return http.Response('', 200);
              }
              if (request.url.host == 'api.chess.com' &&
                  request.url.path.endsWith('/games/archives')) {
                return http.Response(
                  jsonEncode({
                    'archives': [archiveUri.toString()],
                  }),
                  200,
                );
              }
              if (request.url == archiveUri) {
                return http.Response(
                  jsonEncode({
                    'games': [
                      {
                        'rules': 'chess',
                        'pgn': '[Event "Live Chess"]\n\n1. e4 e5 1-0',
                        'url': 'https://www.chess.com/game/live/123',
                        'white': {'username': 'testuser', 'rating': 1200, 'result': 'win'},
                        'black': {'username': 'opponent', 'rating': 1250, 'result': 'checkmated'},
                        'time_class': 'blitz',
                        'time_control': '600',
                        'end_time': 1735689600,
                      },
                    ],
                  }),
                  200,
                );
              }
              requests.add(request);
              if (request.url.path == '/api/import') {
                return http.Response(jsonEncode({'id': gameId}), 200);
              }
              if (request.url.path == '/game/export/$gameId') {
                return http.Response(_exportedGame, 200);
              }
              if (request.url.path == '/api/account') {
                return http.Response(
                  '{"id":"testuser","username":"testuser","createdAt":1290415680000,'
                  '"seenAt":1290415680000,"perfs":{}}',
                  200,
                );
              }
              return http.Response('', 200);
            }),
          );
        }),
      },
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Import & view'));
    await tester.pumpAndSettle();

    expect(
      requests.where((request) => request.method == 'POST').map((request) => request.url.path),
      ['/api/import'],
    );
    expect(launchedUrls, ['https://lichess.org/$gameId/white']);
    expect(find.widgetWithText(FilledButton, 'Open in Lichess'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Open in Lichess'));
    await tester.pumpAndSettle();

    expect(
      requests.where((request) => request.method == 'POST').map((request) => request.url.path),
      ['/api/import'],
    );
    expect(launchedUrls, [
      'https://lichess.org/$gameId/white',
      'https://lichess.org/$gameId/white',
    ]);
  });
}
