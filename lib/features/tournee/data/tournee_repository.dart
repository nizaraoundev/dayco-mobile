import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_exception.dart';
import 'tournee_api.dart';
import 'tournee_local_store.dart';
import 'tournee_models.dart';

/// Result of one outbox pass.
class SyncReport {
  SyncReport({this.sent = 0, this.remaining = 0, this.rejected = const []});

  final int sent;
  final int remaining;

  /// Writes the backend refused (4xx): dropped from the queue, shown to the user.
  final List<String> rejected;
}

/// Offline-first access to the day's tour.
///
/// Every field action is applied to the cached programme at once and queued
/// as an HTTP call with an idempotency key, then the queue is sent if the
/// network allows. Replaying a call the backend already applied is harmless.
class TourneeRepository {
  TourneeRepository(this._api, this._store);

  final TourneeApi _api;
  final TourneeLocalStore _store;
  final _uuid = const Uuid();
  static const _base = '/api/v1/tournees';

  static Future<TourneeRepository> create() async =>
      TourneeRepository(TourneeApi(), await TourneeLocalStore.open());

  Future<Programme?> cached() => _store.loadProgramme();

  Future<int> pendingCount() => _store.pendingCount();

  /// Sends the queue, then reloads today's programme from the backend.
  /// Throws only when there is no cached copy to fall back on.
  Future<({Programme? programme, bool offline, SyncReport report})> refresh() async {
    final report = await sync();
    try {
      final fresh = await _api.monProgramme();
      // While writes are still queued, the server copy lacks them: keep ours.
      if (report.remaining == 0) {
        await _store.saveProgramme(fresh);
        return (programme: fresh, offline: false, report: report);
      }
      return (programme: await _store.loadProgramme() ?? fresh, offline: false, report: report);
    } on ApiException catch (e) {
      final local = await _store.loadProgramme();
      if (local == null && !e.isConnectionFailure) rethrow;
      return (programme: local, offline: e.isConnectionFailure, report: report);
    }
  }

  Future<List<Programme>> history() => _api.mesProgrammes();

  // ---- field actions (queued) ------------------------------------------------------

  Future<Programme> demarrer(Programme p) => _write(
        p.copyWith(statut: ProgrammeStatut.EN_COURS, demarreLe: DateTime.now()),
        OutboxOp(kind: 'demarrer', method: 'POST', path: '$_base/${p.id}/demarrer'),
      );

  Future<Programme> enRoute(Programme p, Etape e) => _write(
        p.replaceEtape(e.copyWith(statut: EtapeStatut.EN_ROUTE)),
        OutboxOp(kind: 'statut', method: 'PATCH', path: '$_base/etapes/${e.id}/statut', body: {'statut': 'EN_ROUTE'}),
      );

  Future<Programme> checkIn(Programme p, Etape e, double lat, double lng, double? precision) {
    final now = DateTime.now();
    final started = p.statut == ProgrammeStatut.PUBLIE ? p.copyWith(statut: ProgrammeStatut.EN_COURS, demarreLe: now) : p;
    return _write(
      started.replaceEtape(e.copyWith(statut: EtapeStatut.EN_COURS, checkInAt: now)),
      OutboxOp(kind: 'check-in', method: 'POST', path: '$_base/etapes/${e.id}/check-in', body: {
        'latitude': lat,
        'longitude': lng,
        'precisionM': precision,
        'horodatageClient': now.toUtc().toIso8601String(),
        'idempotencyKey': _uuid.v4(),
      }),
    );
  }

  Future<Programme> checkOut(Programme p, Etape e, double lat, double lng, double? precision) {
    final now = DateTime.now();
    return _write(
      p.replaceEtape(e.copyWith(checkOutAt: now)),
      OutboxOp(kind: 'check-out', method: 'POST', path: '$_base/etapes/${e.id}/check-out', body: {
        'latitude': lat,
        'longitude': lng,
        'precisionM': precision,
        'horodatageClient': now.toUtc().toIso8601String(),
        'idempotencyKey': _uuid.v4(),
      }),
    );
  }

  /// One tap "visit done" with an optional note: the backend records arrival,
  /// a visit activity carrying the note and departure, then closes the stop.
  Future<Programme> faite(Programme p, Etape e,
      {String? note, double? lat, double? lng, double? precision}) {
    final now = DateTime.now();
    final text = note == null || note.trim().isEmpty ? null : note.trim();
    final started = p.statut == ProgrammeStatut.PUBLIE ? p.copyWith(statut: ProgrammeStatut.EN_COURS, demarreLe: now) : p;
    final visite = Activite(
      id: 'local-${_uuid.v4()}',
      etapeId: e.id,
      type: TypeActivite.VISITE_CLIENT,
      commentaire: text,
      donnees: const {'objet': 'COURTOISIE', 'saisieRapide': true},
      createdAt: now,
      pending: true,
    );
    return _write(
      started.replaceEtape(e.copyWith(
        statut: EtapeStatut.TERMINEE,
        checkInAt: e.checkInAt ?? now,
        checkOutAt: e.checkOutAt ?? now,
        commentaireStatut: text,
        activites: [...e.activites, if (text != null || e.activites.isEmpty) visite],
      )),
      OutboxOp(kind: 'faite', method: 'POST', path: '$_base/etapes/${e.id}/faite', body: {
        if (text != null) 'note': text,
        if (lat != null) 'latitude': lat,
        if (lng != null) 'longitude': lng,
        if (precision != null) 'precisionM': precision,
        'horodatageClient': now.toUtc().toIso8601String(),
        'idempotencyKey': _uuid.v4(),
      }),
    );
  }

  /// TERMINEE (needs an activity, RG-05), NON_REALISEE or REPORTEE (need a reason).
  Future<Programme> statut(Programme p, Etape e, EtapeStatut statut,
      {String? motif, String? commentaire, String? reporteeVersDate}) {
    if (statut == EtapeStatut.TERMINEE && e.activites.isEmpty) {
      throw const ApiException("Ajoutez au moins une activité avant de terminer l'étape.");
    }
    return _write(
      p.replaceEtape(e.copyWith(statut: statut, motifNonRealisation: motif, commentaireStatut: commentaire)),
      OutboxOp(kind: 'statut', method: 'PATCH', path: '$_base/etapes/${e.id}/statut', body: {
        'statut': statut.name,
        if (motif != null) 'motif': motif,
        if (commentaire != null && commentaire.isNotEmpty) 'commentaire': commentaire,
        if (reporteeVersDate != null) 'reporteeVersDate': reporteeVersDate,
      }),
    );
  }

  /// Queues the activity and its photos; the photos wait for the activity's server id.
  Future<Programme> addActivite(
    Programme p,
    Etape e, {
    required TypeActivite type,
    String? commentaire,
    required Map<String, dynamic> donnees,
    double? lat,
    double? lng,
    List<({String path, String type})> pieces = const [],
  }) async {
    final localId = 'local-${_uuid.v4()}';
    final montant = switch (type) {
      TypeActivite.REGLEMENT_CLIENT => (donnees['montant'] as num?)?.toDouble(),
      TypeActivite.COMMANDE_CLIENT => (donnees['montantHT'] as num?)?.toDouble(),
      _ => null,
    };
    final activite = Activite(
      id: localId,
      etapeId: e.id,
      type: type,
      commentaire: commentaire,
      donnees: donnees,
      montant: montant,
      createdAt: DateTime.now(),
      pending: true,
    );
    final updated = p.replaceEtape(e.copyWith(activites: [...e.activites, activite]));
    await _store.saveProgramme(updated);
    await _store.enqueue(OutboxOp(
      kind: 'activite',
      method: 'POST',
      path: '$_base/etapes/${e.id}/activites',
      localRef: localId,
      body: {
        'type': type.name,
        if (commentaire != null && commentaire.isNotEmpty) 'commentaire': commentaire,
        'donnees': donnees,
        'latitude': lat,
        'longitude': lng,
        'idempotencyKey': _uuid.v4(),
      },
    ));
    for (final piece in pieces) {
      final kept = await _keepFile(piece.path);
      await _store.enqueue(OutboxOp(
        kind: 'piece',
        method: 'POST',
        path: '$_base/activites/{ref}/pieces',
        dependsOn: localId,
        filePath: kept,
        pieceType: piece.type,
      ));
    }
    await sync();
    return await _store.loadProgramme() ?? updated;
  }

  Future<Programme> deleteActivite(Programme p, Etape e, Activite a) async {
    final updated = p.replaceEtape(e.copyWith(activites: e.activites.where((x) => x.id != a.id).toList()));
    final isLocal = a.id.startsWith('local-');
    return _write(
      updated,
      OutboxOp(
        kind: 'delete-activite',
        method: 'DELETE',
        path: isLocal ? '$_base/activites/{ref}' : '$_base/activites/${a.id}',
        dependsOn: isLocal ? a.id : null,
      ),
    );
  }

  Future<Programme> cloturer(Programme p, {String? remarque, double? km}) => _write(
        p.copyWith(statut: ProgrammeStatut.CLOTURE),
        OutboxOp(kind: 'cloturer', method: 'POST', path: '$_base/${p.id}/cloturer', body: {
          if (remarque != null && remarque.isNotEmpty) 'remarqueFinJournee': remarque,
          if (km != null) 'kmParcourus': km,
          'idempotencyKey': _uuid.v4(),
        }),
      );

  // ---- online-only actions ---------------------------------------------------------

  /// N-11: a stop outside the plan. Needs the network (the stop gets its id from the server).
  Future<Programme> addEtape(Programme p, Map<String, dynamic> etape) async {
    await sync();
    await _api.send('POST', '$_base/${p.id}/etapes', etape);
    final fresh = await _api.monProgramme();
    await _store.saveProgramme(fresh);
    return fresh ?? p;
  }

  /// N-12: new order of the stops.
  Future<Programme> reorder(Programme p, List<Etape> ordered) async {
    await sync();
    final res = await _api.send('PATCH', '$_base/${p.id}/ordre', {
      'ordres': [
        for (var i = 0; i < ordered.length; i++) {'etapeId': ordered[i].id, 'ordre': i + 1},
      ],
    });
    final fresh = res == null ? p : Programme.fromJson(res);
    await _store.saveProgramme(fresh);
    return fresh;
  }

  Future<Programme> demarrerOnline(Programme p) async {
    final fresh = await _api.demarrer(p.id);
    await _store.saveProgramme(fresh);
    return fresh;
  }

  // ---- outbox ----------------------------------------------------------------------

  Future<Programme> _write(Programme optimistic, OutboxOp op) async {
    await _store.saveProgramme(optimistic);
    await _store.enqueue(op);
    await sync();
    return await _store.loadProgramme() ?? optimistic;
  }

  bool _syncing = false;

  /// Sends queued writes in order. Stops at the first network failure so the
  /// order is kept; drops (and reports) writes the backend refuses.
  Future<SyncReport> sync() async {
    if (_syncing) return SyncReport(remaining: await _store.pendingCount());
    _syncing = true;
    var sent = 0;
    final rejected = <String>[];
    try {
      for (final op in await _store.pending()) {
        var path = op.path;
        String? serverId;
        if (op.dependsOn != null) {
          serverId = await _store.serverId(op.dependsOn!);
          // Not sent yet: wait (queue order keeps the activity first).
          if (serverId == null) break;
          if (serverId == _rejected) {
            // The activity it belongs to was refused: nothing to attach to.
            await _store.remove(op.id!);
            continue;
          }
          path = path.replaceFirst('{ref}', serverId);
        }
        try {
          if (op.kind == 'piece') {
            final file = File(op.filePath ?? '');
            if (await file.exists()) {
              await _api.uploadPiece(serverId!, file.path, op.pieceType ?? 'PHOTO');
              await file.delete().catchError((_) => file);
            }
          } else {
            final res = await _api.send(op.method, path, op.body);
            if (op.kind == 'activite' && op.localRef != null && res?['id'] != null) {
              await _store.mapId(op.localRef!, res!['id'].toString());
            }
          }
          await _store.remove(op.id!);
          sent++;
        } catch (e) {
          final code = TourneeApi.errorCode(e);
          final ex = e is ApiException ? e : null;
          final status = _status(e);
          if (status == 409 && (code == 'CLE_DEJA_UTILISEE' || code == 'PROGRAMME_CLOTURE')) {
            // Already applied by an earlier attempt.
            await _store.remove(op.id!);
            continue;
          }
          final retryable = status == null || status == 401 || status == 408 || status == 429 || status >= 500;
          if (retryable) {
            await _store.markFailed(op.id!, ex?.message ?? e.toString());
            break;
          }
          await _store.remove(op.id!);
          if (op.kind == 'activite' && op.localRef != null) {
            await _store.mapId(op.localRef!, _rejected);
          }
          rejected.add(_message(e));
        }
      }
    } finally {
      _syncing = false;
    }
    return SyncReport(sent: sent, remaining: await _store.pendingCount(), rejected: rejected);
  }

  static const _rejected = '__rejected__';

  int? _status(Object e) {
    if (e is ApiException) return e.isConnectionFailure ? null : e.statusCode;
    if (e is DioException) return e.response?.statusCode;
    return null;
  }

  String _message(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) return data['message'].toString();
    }
    return e.toString();
  }

  /// Picked photos live in a cache folder the OS may empty; keep a copy until sent.
  Future<String> _keepFile(String path) async {
    final dir = Directory(p.join(await getDatabasesPath(), 'tournee_files'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final target = p.join(dir.path, '${_uuid.v4()}${p.extension(path)}');
    await File(path).copy(target);
    return target;
  }

  /// Logout: try to send what is left, then forget everything.
  Future<void> clearForLogout() async {
    try {
      await sync();
    } catch (_) {}
    await _store.clear();
  }
}
