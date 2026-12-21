import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../env/env_prod.dart';

/// What came of an attempt to swap the refresh token for a new access token.
///
/// The three failures are not the same problem: a dead network is worth
/// keeping the session for and retrying, while a refused refresh token is the
/// one case where the user really has to sign in again.
enum SessionRefreshResult {
  /// A new access token was stored.
  refreshed,

  /// Nothing to refresh with: the user never signed in, or logged out.
  noRefreshToken,

  /// The call never reached the backend (offline, timeout, 5xx).
  networkFailure,

  /// The backend refused the refresh token itself.
  rejected,
}

/// The one place the app's session lives.
///
/// A signed-in user stays signed in until they log out: the session survives
/// app restarts, and an expired access token is swapped for a new one with the
/// refresh token instead of sending anyone back to the login screen. Every
/// HTTP client in the app goes through [attach], so a token that expires
/// mid-tour is refreshed once — [refresh] is single-flight — and the requests
/// that were waiting on it are retried.
///
/// Tokens are read from [SharedPreferences] with a reload first, because the
/// GPS tracking service runs in its own isolate and the main isolate may have
/// refreshed or signed in again meanwhile.
class SessionManager {
  SessionManager._();

  static final SessionManager instance = SessionManager._();

  static const String accessTokenKey = 'access_token';
  static const String refreshTokenKey = 'refresh_token';

  /// Refresh this long before the access token actually expires, so a request
  /// is not sent with a token that dies on the way.
  static const Duration _expiryLeeway = Duration(seconds: 60);

  Future<SessionRefreshResult>? _inFlightRefresh;

  Future<SharedPreferences> get _prefs async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs;
  }

  /// Stores what a successful login returned. Called by the login flow.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(accessTokenKey, accessToken);
    if (refreshToken.isNotEmpty) {
      await prefs.setString(refreshTokenKey, refreshToken);
    }
  }

  /// True when there is anything left to sign requests with — an access token,
  /// a refresh token, or both. Says nothing about whether they still work.
  Future<bool> hasStoredSession() async {
    final prefs = await _prefs;
    final access = prefs.getString(accessTokenKey) ?? '';
    final refreshToken = prefs.getString(refreshTokenKey) ?? '';
    return access.isNotEmpty || refreshToken.isNotEmpty;
  }

  Future<String?> rawAccessToken() async {
    final prefs = await _prefs;
    return prefs.getString(accessTokenKey);
  }

  Future<String?> refreshToken() async {
    final prefs = await _prefs;
    return prefs.getString(refreshTokenKey);
  }

  /// A token fit to sign a request with.
  ///
  /// Refreshes first when the stored one has expired (or is about to). When
  /// the refresh cannot be done — no network — the stored token is handed back
  /// anyway: the backend decides whether it is still good, not the app.
  Future<String?> accessToken() async {
    final token = await rawAccessToken();
    if (token == null || token.isEmpty) {
      // Nothing signed, but a refresh token may still be able to mint one.
      final result = await refresh();
      if (result == SessionRefreshResult.refreshed) {
        return rawAccessToken();
      }
      return token;
    }
    if (!isTokenExpired(token)) return token;

    final result = await refresh();
    if (result == SessionRefreshResult.refreshed) {
      return rawAccessToken();
    }
    return token;
  }

  /// Swaps the refresh token for a new access token. Concurrent callers all
  /// wait on the same call, so a screen that fires six requests at once does
  /// not fire six refreshes.
  Future<SessionRefreshResult> refresh() {
    final inFlight = _inFlightRefresh;
    if (inFlight != null) return inFlight;

    final future = _refresh().whenComplete(() {
      _inFlightRefresh = null;
    });
    _inFlightRefresh = future;
    return future;
  }

  Future<SessionRefreshResult> _refresh() async {
    final prefs = await _prefs;
    final stored = prefs.getString(refreshTokenKey) ?? '';
    if (stored.isEmpty) return SessionRefreshResult.noRefreshToken;

    try {
      // A bare client on purpose: [attach]'s interceptor must not run here.
      final plain = Dio(
        BaseOptions(
          baseUrl: EnvProd.baseUrl,
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 30),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );
      final response = await plain.post<dynamic>(
        '/api/v1/auth/refresh',
        data: {'refreshToken': stored},
      );
      final data = response.data;
      final map = data is Map ? Map<String, dynamic>.from(data) : null;
      final access = map?['accessToken']?.toString() ?? '';
      if (access.isEmpty) return await _rejectedUnlessRotated(stored);

      await prefs.setString(accessTokenKey, access);
      final rotated = map?['refreshToken']?.toString() ?? '';
      if (rotated.isNotEmpty) {
        await prefs.setString(refreshTokenKey, rotated);
      }
      return SessionRefreshResult.refreshed;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final refused = status == 400 || status == 401 || status == 403;
      debugPrint('Session refresh failed (${status ?? e.type}): ${e.message}');
      return refused
          ? await _rejectedUnlessRotated(stored)
          : SessionRefreshResult.networkFailure;
    } catch (e) {
      debugPrint('Session refresh failed: $e');
      return SessionRefreshResult.networkFailure;
    }
  }

  /// A refused refresh token is only really refused if it is still the one
  /// stored.
  ///
  /// The GPS tracking service runs in its own isolate with its own copy of
  /// this manager, so both sides can refresh at once; the loser of that race
  /// is told its (now rotated) token is invalid. Re-reading the store tells
  /// the two apart, and keeps a background call from ending a live session.
  Future<SessionRefreshResult> _rejectedUnlessRotated(String used) async {
    final prefs = await _prefs;
    final current = prefs.getString(refreshTokenKey) ?? '';
    if (current.isNotEmpty && current != used) {
      return SessionRefreshResult.refreshed;
    }
    return SessionRefreshResult.rejected;
  }

  /// Drops the tokens and nothing else, so a session the backend refused ends
  /// without throwing away the cached profile the screens read offline.
  Future<void> clearTokens() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(accessTokenKey);
    await prefs.remove(refreshTokenKey);
  }

  /// True when a JWT's `exp` has passed (within [_expiryLeeway]). A token this
  /// cannot read is treated as expired, which only costs one refresh.
  bool isTokenExpired(String token, {Duration? leeway}) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true;

      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final payloadMap = jsonDecode(payload) as Map<String, dynamic>;
      final exp = payloadMap['exp'];
      if (exp is! int) return true;

      final expiry = DateTime.fromMillisecondsSinceEpoch(
        exp * 1000,
        isUtc: true,
      );
      return DateTime.now().toUtc().add(leeway ?? _expiryLeeway).isAfter(expiry);
    } catch (_) {
      return true;
    }
  }

  /// Signs every request of [dio] with the current token and, once per failing
  /// request, refreshes and retries after a 401.
  ///
  /// Safe to use on clients pointed at another host (the stock backend), since
  /// the refresh call always goes to [EnvProd.baseUrl].
  static void attach(Dio dio) {
    dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_isAuthEndpoint(options.path)) return handler.next(options);
          final token = await instance.accessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final request = error.requestOptions;
          if (error.response?.statusCode != 401 ||
              request.extra[_retriedFlag] == true ||
              _isAuthEndpoint(request.path)) {
            return handler.next(error);
          }

          final body = request.data;
          if (body is FormData) {
            // A sent FormData cannot be sent again; a clone can.
            try {
              request.data = body.clone();
            } catch (_) {
              return handler.next(error);
            }
          }

          final result = await instance.refresh();
          if (result != SessionRefreshResult.refreshed) {
            return handler.next(error);
          }

          request.extra[_retriedFlag] = true;
          final token = await instance.rawAccessToken();
          request.headers['Authorization'] = 'Bearer $token';
          try {
            handler.resolve(await dio.fetch<dynamic>(request));
          } on DioException catch (e) {
            handler.next(e);
          }
        },
      ),
    );
  }

  static const String _retriedFlag = 'sessionRetried';

  /// Login and refresh answer 401 on their own terms; retrying them with a
  /// refreshed token would make no sense and could loop.
  static bool _isAuthEndpoint(String path) =>
      path.contains('/auth/login') ||
      path.contains('/auth/refresh') ||
      path.contains('/auth/logout');
}
