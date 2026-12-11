import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/authed_dio.dart';
import 'tournee_models.dart';

/// HTTP calls of the commercial side of ms-tournee (N-01..N-12, positions).
class TourneeApi {
  TourneeApi({AuthedDio? client}) : _dio = (client ?? AuthedDio()).dio;

  final Dio _dio;
  static const _base = '/api/v1/tournees';

  /// The backend's error body is `{status, error, message}`: keep its message.
  ApiException _error(DioException e, String fallback) {
    final data = e.response?.data;
    final message = data is Map && data['message'] != null ? data['message'].toString() : fallback;
    return ApiException.fromDio(e, message);
  }

  /// Backend error code (`error` field), e.g. `TRACKING_INACTIF`.
  static String? errorCode(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] != null) return data['error'].toString();
    }
    return null;
  }

  Future<T> _call<T>(Future<T> Function() run, String fallback) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw _error(e, fallback);
    }
  }

  /// N-01: today's programme, or null when there is none (404).
  Future<Programme?> monProgramme({DateTime? date}) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$_base/mon-programme',
        queryParameters: {if (date != null) 'date': isoDay(date)},
      );
      return res.data == null ? null : Programme.fromJson(res.data!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw _error(e, 'Impossible de charger la tournée du jour.');
    }
  }

  /// N-02: the last 30 days.
  Future<List<Programme>> mesProgrammes() => _call(() async {
        final now = DateTime.now();
        final res = await _dio.get<Map<String, dynamic>>('$_base/mes-programmes', queryParameters: {
          'from': isoDay(now.subtract(const Duration(days: 30))),
          'to': isoDay(now),
          'size': 60,
        });
        final content = (res.data?['content'] as List?) ?? const [];
        return content.map((e) => Programme.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }, "Impossible de charger l'historique.");

  Future<Programme> demarrer(String programmeId) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>('$_base/$programmeId/demarrer');
        return Programme.fromJson(res.data!);
      }, 'Impossible de démarrer la tournée.');

  /// Generic JSON call used by the offline outbox, which stores method + path + body.
  Future<Map<String, dynamic>?> send(String method, String path, Map<String, dynamic>? body) async {
    final res = await _dio.request<dynamic>(
      path,
      data: body,
      options: Options(method: method, contentType: Headers.jsonContentType),
    );
    final data = res.data;
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// N-09: multipart upload of a photo, signature or document.
  Future<PieceJointe> uploadPiece(String activiteId, String filePath, String type) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
      'type': type,
    });
    final res = await _dio.post<Map<String, dynamic>>('$_base/activites/$activiteId/pieces', data: form);
    return PieceJointe.fromJson(res.data!);
  }

  /// On-demand sharing: does a manager watch the live map right now, and how
  /// often to send a fix meanwhile.
  Future<({bool actif, int intervalleSecondes})> demandePartage() async {
    final res = await _dio.get<Map<String, dynamic>>('$_base/positions/demande');
    final d = res.data ?? const {};
    return (actif: d['actif'] == true, intervalleSecondes: (d['intervalleSecondes'] as num?)?.toInt() ?? 10);
  }

  /// Live tracking: a batch of GPS fixes. Returns `trackingActif`.
  Future<bool> sendPositions(List<Map<String, dynamic>> positions) async {
    final res = await _dio.post<Map<String, dynamic>>('$_base/positions', data: {'positions': positions});
    return res.data?['trackingActif'] != false;
  }
}
