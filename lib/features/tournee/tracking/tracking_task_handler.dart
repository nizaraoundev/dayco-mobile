import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../data/tournee_api.dart';

/// Entry point of the GPS foreground service (runs in its own isolate).
@pragma('vm:entry-point')
void startTrackingCallback() {
  FlutterForegroundTask.setTaskHandler(TrackingTaskHandler());
}

/// Settings shared with the backend referentiel (N-26): a fix every 50 m, or
/// every 20 s when standing still; fixes worse than 200 m are useless.
class TrackingSettings {
  static const distanceFilterM = 50;
  static const heartbeat = Duration(seconds: 20);
  static const maxPrecisionM = 200.0;
  static const maxBuffered = 2000;
  static const batchSize = 200;

  /// SharedPreferences key of the user who owns the buffered points.
  static const ownerKey = 'tournee_tracking_owner';
}

/// Collects GPS fixes while the tour is running, buffers them in SQLite and
/// uploads them in batches. Stops itself when the backend says tracking is no
/// longer active (the tour was closed or cancelled).
class TrackingTaskHandler extends TaskHandler {
  Database? _db;
  StreamSubscription<Position>? _sub;
  DateTime? _lastFix;
  DateTime? _lastSent;
  bool _flushing = false;
  int _sentToday = 0;
  final TourneeApi _api = TourneeApi();

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _db = await _openQueue();
    await _dropForeignPoints();
    _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      _onFix,
      onError: (_) {},
    );
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _heartbeat();
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _sub?.cancel();
    _sub = null;
    await _flush();
    await _db?.close();
    _db = null;
  }

  @override
  void onReceiveData(Object data) {
    if (data == 'flush') _flush();
  }

  LocationSettings _settings() {
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: TrackingSettings.distanceFilterM,
        intervalDuration: TrackingSettings.heartbeat,
      );
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: TrackingSettings.distanceFilterM,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: TrackingSettings.distanceFilterM);
  }

  /// Standing still produces no stream events: ask for one fix every 20 s so
  /// the back-office can tell "stopped" from "offline".
  Future<void> _heartbeat() async {
    final last = _lastFix;
    if (last == null || DateTime.now().difference(last) >= TrackingSettings.heartbeat) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
        );
        await _onFix(pos);
      } catch (_) {
        // No fix (tunnel, GPS off): the back-office shows "hors ligne" after 5 min.
      }
    }
    await _flush();
  }

  Future<void> _onFix(Position pos) async {
    _lastFix = DateTime.now();
    if (pos.accuracy > TrackingSettings.maxPrecisionM) return;
    final db = _db;
    if (db == null) return;
    final owner = await _owner();
    await db.insert('positions', {
      'owner': owner,
      'lat': pos.latitude,
      'lng': pos.longitude,
      'precision_m': pos.accuracy,
      'vitesse': pos.speed >= 0 ? pos.speed : null,
      'cap': pos.heading >= 0 ? pos.heading : null,
      'ts': pos.timestamp.toUtc().toIso8601String(),
    });
    // Keep the buffer bounded when the phone stays offline for hours.
    await db.rawDelete(
      'DELETE FROM positions WHERE id NOT IN (SELECT id FROM positions ORDER BY id DESC LIMIT ?)',
      [TrackingSettings.maxBuffered],
    );
  }

  Future<void> _flush() async {
    final db = _db;
    if (db == null || _flushing) return;
    _flushing = true;
    try {
      while (true) {
        final rows = await db.query('positions', orderBy: 'id ASC', limit: TrackingSettings.batchSize);
        if (rows.isEmpty) break;
        final payload = rows
            .map((r) => {
                  'latitude': r['lat'],
                  'longitude': r['lng'],
                  'precisionM': r['precision_m'],
                  'vitesse': r['vitesse'],
                  'cap': r['cap'],
                  'horodatageClient': r['ts'],
                })
            .toList();
        final bool actif;
        try {
          actif = await _api.sendPositions(payload);
        } on DioException catch (e) {
          if (e.response?.statusCode == 409 && TourneeApi.errorCode(e) == 'TRACKING_INACTIF') {
            await _stopSelf(db);
          } else if (e.response?.statusCode == 400) {
            // A malformed batch would block the queue forever: drop it.
            await _delete(db, rows);
            continue;
          }
          return;
        }
        await _delete(db, rows);
        _sentToday += rows.length;
        _lastSent = DateTime.now();
        if (!actif) {
          await _stopSelf(db);
          return;
        }
      }
      _updateNotification();
    } finally {
      _flushing = false;
    }
  }

  Future<void> _delete(Database db, List<Map<String, Object?>> rows) async {
    final ids = rows.map((r) => r['id']).join(',');
    await db.rawDelete('DELETE FROM positions WHERE id IN ($ids)');
  }

  void _updateNotification() {
    final sent = _lastSent;
    if (sent == null) return;
    final hh = sent.hour.toString().padLeft(2, '0');
    final mm = sent.minute.toString().padLeft(2, '0');
    FlutterForegroundTask.updateService(
      notificationTitle: 'Suivi de tournée actif',
      notificationText: 'Position envoyée à $hh:$mm · $_sentToday points aujourd\'hui',
    );
  }

  Future<void> _stopSelf(Database db) async {
    await db.delete('positions');
    FlutterForegroundTask.sendDataToMain({'event': 'tracking_inactif'});
    await FlutterForegroundTask.stopService();
  }

  Future<String> _owner() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(TrackingSettings.ownerKey) ?? '';
  }

  /// Points left by another account (logout mid-tour) must never be sent
  /// with the current user's token.
  Future<void> _dropForeignPoints() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final owner = prefs.getString(TrackingSettings.ownerKey) ?? '';
    await _db?.delete('positions', where: 'owner <> ?', whereArgs: [owner]);
  }

  static Future<Database> _openQueue() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'dayco_tournee_positions.db'),
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE positions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          owner TEXT NOT NULL,
          lat REAL NOT NULL,
          lng REAL NOT NULL,
          precision_m REAL,
          vitesse REAL,
          cap REAL,
          ts TEXT NOT NULL
        )'''),
    );
  }
}
