import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../data/tournee_api.dart';

/// Entry point of the position-sharing service (runs in its own isolate).
@pragma('vm:entry-point')
void startTrackingCallback() {
  FlutterForegroundTask.setTaskHandler(TrackingTaskHandler());
}

class TrackingSettings {
  /// How often the service wakes up: asks whether a manager is watching and,
  /// if so, sends one fix. Matches the backend's live interval.
  static const tick = Duration(seconds: 10);
  static const maxPrecisionM = 200.0;

  /// SharedPreferences key of the user the service runs for.
  static const ownerKey = 'tournee_tracking_owner';
}

/// On-demand position sharing. Every 10 s the service asks the backend whether
/// a manager has the live map open; only then does it read the GPS and send one
/// fix. Nothing is stored: when nobody watches, the GPS is not used at all.
/// Stops itself when the backend says the day's tour is no longer open.
class TrackingTaskHandler extends TaskHandler {
  final TourneeApi _api = TourneeApi();
  bool _sharing = false;
  bool _busy = false;
  DateTime? _lastSent;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) => _tick();

  @override
  void onRepeatEvent(DateTime timestamp) => _tick();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onReceiveData(Object data) {
    if (data == 'tick') _tick();
  }

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      if (!_sharing) {
        final demande = await _api.demandePartage();
        if (!demande.actif) {
          _notify();
          return;
        }
        _sharing = true;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)),
      );
      if (pos.accuracy > TrackingSettings.maxPrecisionM) return;
      _sharing = await _api.sendPositions([
        {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'precisionM': pos.accuracy,
          'vitesse': pos.speed >= 0 ? pos.speed : null,
          'cap': pos.heading >= 0 ? pos.heading : null,
          'horodatageClient': pos.timestamp.toUtc().toIso8601String(),
        },
      ]);
      _lastSent = DateTime.now();
      _notify();
    } on DioException catch (e) {
      if (e.response?.statusCode == 409 && TourneeApi.errorCode(e) == 'TRACKING_INACTIF') {
        FlutterForegroundTask.sendDataToMain({'event': 'tracking_inactif'});
        await FlutterForegroundTask.stopService();
      }
      // Network down: try again on the next tick.
    } catch (_) {
      // No GPS fix (tunnel, GPS off): try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  void _notify() {
    final sent = _lastSent;
    final recent = sent != null && DateTime.now().difference(sent) < const Duration(seconds: 30);
    final hh = sent?.hour.toString().padLeft(2, '0');
    final mm = sent?.minute.toString().padLeft(2, '0');
    FlutterForegroundTask.updateService(
      notificationTitle: recent ? 'Position partagée' : 'Tournée en cours',
      notificationText: recent
          ? 'Votre responsable consulte la carte · envoyée à $hh:$mm'
          : 'Position partagée uniquement quand votre responsable consulte la carte.',
    );
  }
}
