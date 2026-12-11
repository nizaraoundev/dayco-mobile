import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tracking_task_handler.dart';

/// Starts and stops the position-sharing service from the app (main isolate).
///
/// The service runs during working hours (08:00–19:00), app open or in the
/// background, whether or not the commercial has a programme that day. It
/// reads the GPS and sends a fix only while a manager has the live map open
/// (asked every 10 s); otherwise it sends nothing.
class TrackingService {
  TrackingService._();
  static final TrackingService instance = TrackingService._();

  static const _serviceId = 4242;
  bool _initialized = false;

  /// Called when the background service stopped itself (tour closed elsewhere).
  VoidCallback? onStoppedByServer;

  void init() {
    if (_initialized) return;
    _initialized = true;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.addTaskDataCallback(_onData);
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'tournee_tracking',
        channelName: 'Suivi commercial',
        channelDescription: 'Affichée de 08:00 à 19:00 ; la position n\'est partagée que lorsque votre responsable consulte la carte',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(TrackingSettings.tick.inMilliseconds),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  void _onData(Object data) {
    if (data is Map && data['event'] == 'tracking_inactif') {
      onStoppedByServer?.call();
    }
  }

  Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  /// Asks for location (then "always" when possible), notifications and the
  /// battery exemption. Returns false only when location itself is refused.
  Future<bool> ensurePermissions() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Get.dialog<void>(AlertDialog(
        title: const Text('Localisation désactivée'),
        content: const Text('Activez la localisation du téléphone pour suivre la tournée.'),
        actions: [
          TextButton(onPressed: () => Get.back<void>(), child: const Text('Plus tard')),
          FilledButton(
            onPressed: () {
              Get.back<void>();
              Geolocator.openLocationSettings();
            },
            child: const Text('Ouvrir les réglages'),
          ),
        ],
      ));
      if (!await Geolocator.isLocationServiceEnabled()) return false;
    }

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      await Get.dialog<void>(AlertDialog(
        title: const Text('Position requise'),
        content: const Text(
          "La tournée a besoin de votre position pour les check-in et le suivi par l'administration.",
        ),
        actions: [
          TextButton(onPressed: () => Get.back<void>(), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              Get.back<void>();
              Geolocator.openAppSettings();
            },
            child: const Text('Autoriser'),
          ),
        ],
      ));
      return false;
    }

    // Screen-off tracking needs "Allow all the time"; explain before asking.
    if (perm == LocationPermission.whileInUse && !kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('tournee_always_asked') != true) {
        await prefs.setBool('tournee_always_asked', true);
        final go = await Get.dialog<bool>(AlertDialog(
          title: const Text('Suivi écran éteint'),
          content: const Text(
            'De 08:00 à 19:00, votre responsable peut voir votre position, uniquement '
            'lorsqu\'il consulte la carte en direct, même si votre téléphone est verrouillé. '
            'Choisissez « Toujours autoriser » à l\'écran suivant. '
            'Rien n\'est partagé en dehors de ces horaires.',
          ),
          actions: [
            TextButton(onPressed: () => Get.back(result: false), child: const Text('Plus tard')),
            FilledButton(onPressed: () => Get.back(result: true), child: const Text('Continuer')),
          ],
        ));
        if (go == true) await Permission.locationAlways.request();
      }
    }

    if (Platform.isAndroid) {
      final notif = await FlutterForegroundTask.checkNotificationPermission();
      if (notif != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    }
    return true;
  }

  /// Starts the service (no-op when it already runs).
  Future<void> start({required String ownerId}) async {
    init();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(TrackingSettings.ownerKey, ownerId);
    if (await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: 'Suivi commercial',
      notificationText: 'De ${TrackingSettings.hoursLabel}, position partagée uniquement quand votre responsable consulte la carte.',
      callback: startTrackingCallback,
    );
  }

  /// Asks the service to check right away whether to share (e.g. after a check-in).
  void flushNow() {
    FlutterForegroundTask.sendDataToTask('tick');
  }

  Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
