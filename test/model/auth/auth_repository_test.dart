import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lichess_mobile/src/model/auth/auth_repository.dart';
import 'package:lichess_mobile/src/model/auth/auth_user.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/user/user.dart';
import 'package:lichess_mobile/src/network/http.dart';

import '../../network/fake_http_client_factory.dart';
import '../../test_container.dart';
import '../../test_helpers.dart';

const _accountResponse =
    '{"id":"test","username":"test","createdAt":1290415680000,"seenAt":1290415680000,"perfs":{}}';

/// Fake [FlutterAppAuth] that returns a canned token response (or throws) instead of opening a real
/// browser session and performing the OAuth code exchange.
class FakeFlutterAppAuth(
  final Future<AuthorizationTokenResponse> Function(AuthorizationTokenRequest request) onAuthorize,
) implements FlutterAppAuth {
  @override
  Future<AuthorizationTokenResponse> authorizeAndExchangeCode(AuthorizationTokenRequest request) =>
      onAuthorize(request);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthorizationTokenResponse tokenResponse({String? accessToken = 'test-token'}) =>
    AuthorizationTokenResponse(accessToken, null, null, null, 'Bearer', null, null, null);

FlutterAppAuthUserCancelledException userCancelled() => FlutterAppAuthUserCancelledException(
  code: 'user_cancelled',
  platformErrorDetails: FlutterAppAuthPlatformErrorDetails(),
);

Future<ProviderContainer> appAuthContainer(MockClient mockClient, FlutterAppAuth appAuth) {
  return makeContainer(
    overrides: {
      httpClientFactoryProvider: httpClientFactoryProvider.overrideWith((ref) {
        return FakeHttpClientFactory(() => mockClient);
      }),
      appAuthProvider: appAuthProvider.overrideWith((ref) => appAuth),
    },
  );
}

void main() {
  group('AuthRepository.signIn', () {
    test('returns the authenticated user on success', () async {
      final container = await appAuthContainer(
        MockClient((_) => mockResponse(_accountResponse, 200)),
        FakeFlutterAppAuth((request) async => tokenResponse()),
      );
      final authUser = await container.read(authRepositoryProvider).signIn();

      expect(authUser.token, 'test-token');
      expect(authUser.user.name, 'test');
    });

    test('uses the public client, custom redirect and no secret or unsupported scopes', () async {
      AuthorizationTokenRequest? tokenRequest;
      final container = await appAuthContainer(
        MockClient((_) => mockResponse(_accountResponse, 200)),
        FakeFlutterAppAuth((request) async {
          tokenRequest = request;
          return tokenResponse();
        }),
      );
      await container.read(authRepositoryProvider).signIn();

      expect(tokenRequest?.clientId, 'lichess-plus');
      expect(tokenRequest?.redirectUrl, 'org.lichessplus.app://login-callback');
      expect(tokenRequest?.clientSecret, isNull);
      expect(tokenRequest?.scopes, isEmpty);
    });

    test('sends the raw access token when fetching the account', () async {
      String? authorization;
      final container = await appAuthContainer(
        MockClient((request) {
          if (request.url.path == '/api/account') {
            authorization = request.headers['Authorization'];
            return mockResponse(_accountResponse, 200);
          }
          return mockResponse('', 404);
        }),
        FakeFlutterAppAuth((request) async => tokenResponse()),
      );

      await container.read(authRepositoryProvider).signIn();

      expect(authorization, 'Bearer test-token');
    });

    test('throws SignInCancelledException when the user cancels the auth session', () async {
      final container = await appAuthContainer(
        MockClient((_) => mockResponse('', 200)),
        FakeFlutterAppAuth((request) async => throw userCancelled()),
      );

      await expectLater(
        container.read(authRepositoryProvider).signIn(),
        throwsA(isA<SignInCancelledException>()),
      );
    });

    test('rethrows non-cancellation errors', () async {
      final container = await appAuthContainer(
        MockClient((_) => mockResponse('', 200)),
        FakeFlutterAppAuth((request) async => throw Exception('authorization failed')),
      );

      await expectLater(
        container.read(authRepositoryProvider).signIn(),
        throwsA(
          isA<Exception>().having(
            (e) => e,
            'is not a cancellation',
            isNot(isA<SignInCancelledException>()),
          ),
        ),
      );
    });

    test('throws when no access token is returned', () async {
      final container = await appAuthContainer(
        MockClient((_) => mockResponse(_accountResponse, 200)),
        FakeFlutterAppAuth((request) async => tokenResponse(accessToken: null)),
      );

      await expectLater(container.read(authRepositoryProvider).signIn(), throwsA(isA<Exception>()));
    });
  });

  group('AuthRepository.revokeToken', () {
    test('deletes the token with a standard bearer header', () async {
      String? method;
      String? path;
      String? authorization;
      final container = await appAuthContainer(
        MockClient((request) {
          method = request.method;
          path = request.url.path;
          authorization = request.headers['Authorization'];
          return mockResponse('', 204);
        }),
        FakeFlutterAppAuth((request) async => tokenResponse()),
      );

      await container
          .read(authRepositoryProvider)
          .revokeToken(
            const AuthUser(
              token: 'revoke-token',
              user: LightUser(id: UserId('test'), name: 'test'),
            ),
          );

      expect(method, 'DELETE');
      expect(path, '/api/token');
      expect(authorization, 'Bearer revoke-token');
    });
  });
}
