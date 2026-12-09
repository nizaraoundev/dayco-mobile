import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../env/env_prod.dart';

/// A Dio client that signs every request with the stored access token and,
/// once per failing request, swaps an expired token for a new one with the
/// stored refresh token (`POST /api/v1/auth/refresh`).
///
/// The rest of the app reads `access_token` itself and sends the user back to
/// the login screen when it expires. A tour lasts a whole day and runs partly
/// in a background service with no screen to send anyone to, so this client
/// refreshes instead. It reads the tokens from [SharedPreferences] on every
/// request (after a reload, since the GPS service runs in its own isolate and
/// the main isolate may have signed in again meanwhile).
class AuthedDio {
  AuthedDio({String? baseUrl})
      : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? EnvProd.baseUrl,
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 30),
            headers: const {'Accept': 'application/json'},
          ),
        ) {
    dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _token();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final request = error.requestOptions;
          final alreadyRetried = request.extra['authRetried'] == true;
          if (error.response?.statusCode != 401 || alreadyRetried) {
            return handler.next(error);
          }
          final refreshed = await _refresh();
          if (!refreshed) return handler.next(error);
          try {
            request.extra['authRetried'] = true;
            final token = await _token();
            request.headers['Authorization'] = 'Bearer $token';
            final response = await dio.fetch<dynamic>(request);
            handler.resolve(response);
          } on DioException catch (e) {
            handler.next(e);
          }
        },
      ),
    );
  }

  final Dio dio;

  static const accessTokenKey = 'access_token';
  static const refreshTokenKey = 'refresh_token';

  Future<String?> _token() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString(accessTokenKey);
  }

  /// True when a new access token was stored.
  Future<bool> _refresh() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final refreshToken = prefs.getString(refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      // A bare client: the interceptor above must not run on this call.
      final plain = Dio(BaseOptions(baseUrl: dio.options.baseUrl, connectTimeout: const Duration(seconds: 20)));
      final res = await plain.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final access = res.data?['accessToken']?.toString();
      if (access == null || access.isEmpty) return false;
      await prefs.setString(accessTokenKey, access);
      final newRefresh = res.data?['refreshToken']?.toString();
      if (newRefresh != null && newRefresh.isNotEmpty) {
        await prefs.setString(refreshTokenKey, newRefresh);
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}
