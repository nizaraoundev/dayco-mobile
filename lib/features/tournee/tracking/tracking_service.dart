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
        channelName: 'Localisation',
        channelDescription: 'Indique que la localisation est activée',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(TrackingSettings.tick.inMilliseconds),
        // Keeps sharing available after a reboot or an app update, without opening the app.
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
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
          "L'application a besoin de votre position pour les check-in et la carte.",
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
          title: const Text('Localisation'),
          content: const Text(
            'Pour que la localisation reste activée quand le téléphone est verrouillé, '
            'choisissez « Toujours autoriser » à l\'écran suivant.',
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
      notificationTitle: 'Localisation activée',
      notificationText: 'Dayco',
      callback: startTrackingCallback,
    );
  }

  /// Starts sharing for the commercial who is signed in, asking nothing.
  ///
  /// The service's life belongs to the session, not to one screen. It used to
  /// be started only from the tour page, so a commercial who never opened that
  /// page was never locatable — which is the opposite of what a company phone
  /// is for. This is called from the screen they land on after signing in, so
  /// sharing is available from then on, app open or closed, and the plugin's
  /// reboot receiver brings it back after the phone is restarted.
  ///
  /// Silent by design: it starts only when the location permission is already
  /// granted. The permission is asked where the commercial expects to be asked
  /// — the tour screen and the check-ins — not by a dialog ambushing them at
  /// launch. Once granted, the next start picks it up.
  Future<void> ensureRunningForSession() async {
    init();
    if (await FlutterForegroundTask.isRunningService) return;

    final prefs = await SharedPreferences.getInstance();
    final owner =
        prefs.getString('connected_user_id') ?? prefs.getString('user_id') ?? '';
    if (owner.isEmpty) return;

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    try {
      await start(ownerId: owner);
    } catch (e) {
      debugPrint('Tracking autostart failed: $e');
    }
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
