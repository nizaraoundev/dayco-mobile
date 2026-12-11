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

  static String get hoursLabel => '${startHour.toString().padLeft(2, '0')}:00–$endHour:00';
}

/// On-demand position sharing during working hours (08:00–19:00), with or
/// without a programme, app open or in the background. Every 10 s the service
/// asks the backend whether a manager has the live map open; only then does it
/// read the GPS and send one fix. Nothing is stored: when nobody watches, the
/// GPS is not used at all. Idle before 08:00; stops itself at 19:00.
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
      final now = DateTime.now();
      if (!TrackingSettings.inWorkingHours(now)) {
        _sharing = false;
        if (now.hour >= TrackingSettings.endHour) {
          // End of the working day: the app starts the service again tomorrow.
          FlutterForegroundTask.sendDataToMain({'event': 'tracking_inactif'});
          await FlutterForegroundTask.stopService();
        } else {
          _notify();
        }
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
      notificationTitle: recent ? 'Position partagée' : 'Suivi commercial',
      notificationText: recent
          ? 'Votre responsable consulte la carte · envoyée à $hh:$mm'
          : 'De ${TrackingSettings.hoursLabel}, position partagée uniquement quand votre responsable consulte la carte.',
    );
  }
}
