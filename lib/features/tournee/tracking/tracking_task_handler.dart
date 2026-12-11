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

  /// Working hours of the live tracking (local time), same as the backend.
  static const startHour = 8;
  static const endHour = 19;

  static bool inWorkingHours(DateTime now) => now.hour >= startHour && now.hour < endHour;
}

/// On-demand position sharing during working hours (08:00–19:00), with or
/// without a programme, app open or in the background. Every 10 s the service
/// asks the backend whether a manager has the live map open; only then does it
/// read the GPS and send one fix. Nothing is stored: when nobody watches, the
/// GPS is not used at all. Outside working hours it stays idle (no GPS, no
/// network) so sharing resumes on its own the next morning.
class TrackingTaskHandler extends TaskHandler {
  final TourneeApi _api = TourneeApi();
  bool _sharing = false;
  bool _busy = false;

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
      final now = DateTime.now();
      if (!TrackingSettings.inWorkingHours(now)) {
        _sharing = false;
        _notify(paused: true);
        return;
      }
      if (!_sharing) {
        final demande = await _api.demandePartage();
        if (!demande.actif) {
          _notify();
          return;
        }
        _sharing = true;
      }
      final pos = await _position();
      if (pos == null || pos.accuracy > TrackingSettings.maxPrecisionM) return;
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
      _notify();
    } on DioException catch (e) {
      // Refused by the server (outside its hours) or network down: ask again on the next tick.
      if (e.response?.statusCode == 409 && TourneeApi.errorCode(e) == 'TRACKING_INACTIF') {
        _sharing = false;
      }
    } catch (_) {
      // No GPS fix (tunnel, GPS off): try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  /// A fresh fix; in the background a cold GPS can time out, then a recent
  /// last-known position (under 2 minutes) is used instead.
  Future<Position?> _position() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)),
      );
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null || DateTime.now().difference(last.timestamp) > const Duration(minutes: 2)) return null;
      return last;
    }
  }

  /// The notification only says whether the location is on; it never mentions who looks at it.
  void _notify({bool paused = false}) {
    FlutterForegroundTask.updateService(
      notificationTitle: paused ? 'Localisation en pause' : 'Localisation activée',
      notificationText: 'Dayco',
    );
  }
}
