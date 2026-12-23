import 'package:flutter/foundation.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/constants.dart';
import 'package:lichess_mobile/src/model/auth/auth_user.dart';
import 'package:lichess_mobile/src/model/auth/sign_in_failure_reporter.dart';
import 'package:lichess_mobile/src/model/user/user.dart';
import 'package:lichess_mobile/src/network/http.dart';
import 'package:logging/logging.dart';

/// Host of the custom URI scheme callback. Must match the platform redirect handlers.
const _kOAuthCustomSchemeCallbackHost = 'login-callback';

/// A fork-specific callback scheme that does not collide with the official Lichess app.
const kOAuthRedirectScheme = 'org.lichessplus.app';
const kOAuthRedirectUri = '$kOAuthRedirectScheme://$_kOAuthCustomSchemeCallbackHost';

/// Account identity is available without OAuth scopes. The old `web:mobile` scope is reserved for
/// Lichess's signed mobile client and cannot be requested by this public OAuth client.
const oauthScopes = <String>[];

/// Thrown when the user dismisses the OAuth session before completing it.
///
/// This is distinct from a genuine sign-in failure: the UI should silently ignore it.
class const SignInCancelledException() implements Exception {
  @override
  String toString() => 'Sign-in was cancelled.';
}

/// A provider for [FlutterAppAuth].
final appAuthProvider = Provider<FlutterAppAuth>((Ref ref) {
  return const FlutterAppAuth();
}, name: 'AppAuthProvider');

final authRepositoryProvider = Provider<AuthRepository>((Ref ref) {
  final appAuth = ref.read(appAuthProvider);
  return AuthRepository(ref, appAuth);
}, name: 'AuthRepositoryProvider');

class AuthRepository(final Ref _ref, final FlutterAppAuth _appAuth) {
  final Logger _log = Logger('AuthRepository');
  LichessClient get _client => _ref.read(lichessClientProvider);

  /// Sign in with Lichess using public OAuth 2.0 Authorization Code + PKCE in the system browser.
  ///
  /// AppAuth generates a fresh verifier and uses the S256 challenge method by default. This public
  /// client intentionally sends no client secret.
  Future<AuthUser> signIn() async {
    final AuthorizationTokenResponse authResp;
    try {
      authResp = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          kLichessClientId,
          kOAuthRedirectUri,
          allowInsecureConnections: kDebugMode,
          serviceConfiguration: AuthorizationServiceConfiguration(
            authorizationEndpoint: lichessUri('/oauth').toString(),
            tokenEndpoint: lichessUri('/api/token').toString(),
          ),
          scopes: oauthScopes,
        ),
      );
    } on FlutterAppAuthUserCancelledException {
      throw const SignInCancelledException();
    } catch (e, st) {
      await reportSignInFailure(_ref, e, st);
      rethrow;
    }

    _log.fine('Got OAuth token response');

    final token = authResp.accessToken;
    if (token == null) {
      throw Exception('Access token not found.');
    }

    return await _fetchAuthUser(token);
  }

  /// Fetches the account owning [token] and pairs it with the token.
  Future<AuthUser> _fetchAuthUser(String token) async {
    final user = await _client.readJson(
      Uri(path: '/api/account'),
      headers: {'Authorization': 'Bearer $token'},
      mapper: User.fromServerJson,
    );
    return AuthUser(token: token, user: user.lightUser, realName: user.profile?.realName);
  }

  /// Sign out the current user by revoking the auth token.
  Future<void> signOut() async {
    await _client.deleteRead(Uri(path: '/api/token'));
  }

  /// Revokes the token of [authUser], which need not be the active session.
  Future<void> revokeToken(AuthUser authUser) async {
    // The sessionless client is used on purpose: a 401 response from [lichessClientProvider] would
    // be taken for a 401 of the active session.
    final url = lichessUri('/api/token');
    final response = await _ref
        .read(sessionlessClientProvider)
        .delete(url, headers: {'Authorization': 'Bearer ${authUser.token}'});
    if (response.statusCode >= 400 && response.statusCode != 401) {
      throw ServerException(
        response.statusCode,
        'Could not revoke the token: ${response.statusCode}',
        url,
        null,
      );
    }
  }

  /// Check if the given authUser token is valid.
  Future<bool> checkToken(AuthUser authUser) async {
    final client = _ref.read(sessionlessClientProvider);
    final data = await client
        .postReadJson(lichessUri('/api/token/test'), mapper: (json) => json, body: authUser.token)
        .timeout(const Duration(seconds: 5));
    return data[authUser.token] != null;
  }
}
