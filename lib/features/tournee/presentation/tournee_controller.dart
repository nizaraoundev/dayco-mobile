import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../commercial/data/services/reminder_notification_service.dart';
import '../data/tournee_models.dart';
import '../data/tournee_repository.dart';
import '../tracking/tracking_service.dart';

/// State of the commercial's day: the programme, the offline queue and the
/// GPS tracking that runs while the tour is in progress.
///
/// Registered once (permanent) so the map page banner and the tour pages
/// share it, and so it keeps polling for a newly published programme.
class TourneeController extends GetxController with WidgetsBindingObserver {
  static TourneeController get to =>
      Get.isRegistered<TourneeController>() ? Get.find() : Get.put(TourneeController(), permanent: true);

  TourneeRepository? _repo;
  final programme = Rxn<Programme>();
  final loading = false.obs;
  final busy = false.obs;
  final offline = false.obs;
  final pending = 0.obs;
  final error = RxnString();
  final tracking = false.obs;

  Timer? _poll;
  StreamSubscription<List<ConnectivityResult>>? _net;
  static const _seenKey = 'tournee_seen_programme';

  Future<TourneeRepository> get repo async => _repo ??= await TourneeRepository.create();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    TrackingService.instance.init();
    TrackingService.instance.onStoppedByServer = () {
      tracking.value = false;
      load(silent: true);
    };
    _net = Connectivity().onConnectivityChanged.listen((r) {
      if (r.any((c) => c != ConnectivityResult.none)) load(silent: true);
    });
    _poll = Timer.periodic(const Duration(minutes: 2), (_) => load(silent: true));
    _boot();
  }

  Future<void> _boot() async {
    final r = await repo;
    programme.value = await r.cached();
    pending.value = await r.pendingCount();
    tracking.value = await TrackingService.instance.isRunning;
    await load();
  }

  bool _foreground = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      load(silent: true);
    } else if (state == AppLifecycleState.paused) {
      // Leaving the app: sharing stops unless the tour is under way.
      _syncTracking();
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _net?.cancel();
    super.onClose();
  }

  /// Reloads today's programme (after sending the queue).
  Future<void> load({bool silent = false}) async {
    if (!silent) loading.value = true;
    try {
      final r = await repo;
      final res = await r.refresh();
      final before = programme.value;
      programme.value = res.programme;
      offline.value = res.offline;
      pending.value = res.report.remaining;
      error.value = null;
      _reportRejected(res.report.rejected);
      await _notifyIfNew(before, res.programme);
      await _syncTracking();
    } catch (e) {
      error.value = e.toString();
    } finally {
      loading.value = false;
    }
  }

  void _reportRejected(List<String> rejected) {
    if (rejected.isEmpty) return;
    Get.snackbar('Action refusée par le serveur', rejected.join('\n'),
        snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 6));
  }

  /// RG-02: the commercial learns of a newly published programme here.
  Future<void> _notifyIfNew(Programme? before, Programme? now) async {
    if (now == null || !now.isOpen) return;
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getString(_seenKey);
    if (seen == now.id) return;
    await prefs.setString(_seenKey, now.id);
    if (before?.id == now.id) return;
    await ReminderNotificationService.instance.showTourneeNotice(
      'Tournée du jour disponible',
      '${now.libelle ?? 'Votre programme'} · ${now.total} étape${now.total > 1 ? 's' : ''}',
    );
  }

  /// The sharing service runs while the app is open on a day with an open
  /// tour, and in the background only once the tour is started. It sends a
  /// position only while a manager watches the live map.
  Future<void> _syncTracking() async {
    final p = programme.value;
    final open = p != null && p.isToday && p.isOpen;
    final shouldRun = open && (_foreground || p.statut == ProgrammeStatut.EN_COURS);
    final running = await TrackingService.instance.isRunning;
    if (shouldRun && !running) {
      await _startTracking(askPermissions: false);
    } else if (!shouldRun && running) {
      await TrackingService.instance.stop();
    }
    tracking.value = await TrackingService.instance.isRunning;
  }

  Future<void> _startTracking({required bool askPermissions}) async {
    if (askPermissions) {
      final ok = await TrackingService.instance.ensurePermissions();
      if (!ok) return;
    } else {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
    }
    final prefs = await SharedPreferences.getInstance();
    final owner = prefs.getString('connected_user_id') ?? prefs.getString('user_id') ?? '';
    try {
      await TrackingService.instance.start(ownerId: owner);
    } catch (e) {
      debugPrint('Tracking start failed: $e');
    }
    tracking.value = await TrackingService.instance.isRunning;
  }

  // ---- actions ---------------------------------------------------------------------

  Future<void> _run(Future<Programme> Function(TourneeRepository r, Programme p) action, {String? ok}) async {
    final p = programme.value;
    if (p == null) return;
    busy.value = true;
    try {
      final r = await repo;
      programme.value = await action(r, p);
      pending.value = await r.pendingCount();
      offline.value = pending.value > 0;
      if (ok != null) {
        Get.snackbar('Tournée', pending.value > 0 ? '$ok (sera envoyé dès que le réseau revient)' : ok,
            snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 2));
      }
      await _syncTracking();
    } catch (e) {
      Get.snackbar('Action impossible', e.toString(), snackPosition: SnackPosition.BOTTOM);
    } finally {
      busy.value = false;
    }
  }

  Future<void> demarrer() async {
    await TrackingService.instance.ensurePermissions();
    await _run((r, p) => r.demarrer(p), ok: 'Tournée démarrée');
    if (programme.value?.statut == ProgrammeStatut.EN_COURS) {
      await _startTracking(askPermissions: false);
    }
  }

  Future<void> enRoute(Etape e) => _run((r, p) => r.enRoute(p, e), ok: 'En route');

  Future<Position?> _position() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        final ok = await TrackingService.instance.ensurePermissions();
        if (!ok) return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
    } catch (_) {
      return await Geolocator.getLastKnownPosition();
    }
  }

  Future<void> checkIn(Etape e) async {
    final pos = await _position();
    if (pos == null) {
      Get.snackbar('Position introuvable', 'Activez le GPS pour faire le check-in.', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (programme.value?.statut == ProgrammeStatut.PUBLIE) {
      await TrackingService.instance.ensurePermissions();
    }
    await _run((r, p) => r.checkIn(p, e, pos.latitude, pos.longitude, pos.accuracy), ok: 'Check-in enregistré');
    TrackingService.instance.flushNow();
    if (e.hasPosition) {
      final d = Geolocator.distanceBetween(pos.latitude, pos.longitude, e.latitude!, e.longitude!);
      if (d > 300) {
        Get.snackbar('Hors zone', 'Vous êtes à ${d.round()} m du client : le check-in est signalé.',
            snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 4));
      }
    }
  }

  Future<void> checkOutEtTerminer(Etape e) async {
    if (e.activites.isEmpty) {
      Get.snackbar('Activité requise', "Ajoutez au moins une activité avant de terminer l'étape.",
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final pos = await _position();
    await _run((r, p) async {
      var next = p;
      if (pos != null && e.checkOutAt == null) {
        next = await r.checkOut(next, e, pos.latitude, pos.longitude, pos.accuracy);
      }
      final current = next.etapes.firstWhere((x) => x.id == e.id, orElse: () => e);
      return r.statut(next, current, EtapeStatut.TERMINEE);
    }, ok: 'Étape terminée');
  }

  /// One tap "visit done", with an optional note (no check-in / activity needed).
  Future<void> faite(Etape e, {String? note}) async {
    final pos = await Geolocator.getLastKnownPosition();
    await _run((r, p) => r.faite(p, e, note: note, lat: pos?.latitude, lng: pos?.longitude, precision: pos?.accuracy),
        ok: 'Visite marquée comme faite');
  }

  Future<void> nonRealisee(Etape e, {required String motif, String? commentaire}) =>
      _run((r, p) => r.statut(p, e, EtapeStatut.NON_REALISEE, motif: motif, commentaire: commentaire),
          ok: 'Étape marquée non réalisée');

  Future<void> reporter(Etape e, {required String motif, String? commentaire, String? date}) =>
      _run((r, p) => r.statut(p, e, EtapeStatut.REPORTEE, motif: motif, commentaire: commentaire, reporteeVersDate: date),
          ok: 'Étape reportée');

  Future<void> addActivite(
    Etape e, {
    required TypeActivite type,
    String? commentaire,
    required Map<String, dynamic> donnees,
    List<({String path, String type})> pieces = const [],
  }) async {
    final pos = await Geolocator.getLastKnownPosition();
    await _run(
      (r, p) => r.addActivite(p, e,
          type: type, commentaire: commentaire, donnees: donnees, lat: pos?.latitude, lng: pos?.longitude, pieces: pieces),
      ok: 'Activité enregistrée',
    );
  }

  Future<void> deleteActivite(Etape e, Activite a) => _run((r, p) => r.deleteActivite(p, e, a), ok: 'Activité supprimée');

  Future<void> addEtape(Map<String, dynamic> etape) => _run((r, p) => r.addEtape(p, etape), ok: 'Étape ajoutée');

  Future<void> reorder(List<Etape> ordered) => _run((r, p) => r.reorder(p, ordered), ok: 'Ordre enregistré');

  Future<bool> cloturer({String? remarque, double? km}) async {
    await _run((r, p) => r.cloturer(p, remarque: remarque, km: km), ok: 'Tournée clôturée');
    final closed = programme.value?.statut == ProgrammeStatut.CLOTURE;
    if (closed) {
      await TrackingService.instance.stop();
      tracking.value = false;
    }
    return closed;
  }

  Future<List<Programme>> history() async => (await repo).history();

  /// Logout: stop sharing the position and forget the day's data.
  static Future<void> onLogout() async {
    await TrackingService.instance.stop();
    if (Get.isRegistered<TourneeController>()) {
      final c = Get.find<TourneeController>();
      await (await c.repo).clearForLogout();
      c.programme.value = null;
      c.tracking.value = false;
      c.pending.value = 0;
    } else {
      final r = await TourneeRepository.create();
      await r.clearForLogout();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_seenKey);
  }
}
