import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'tournee_models.dart';

/// One write waiting to be sent: an HTTP call stored as method + path + body.
///
/// [localRef] is the local id of an activity created offline; [dependsOn] is
/// set on a call that needs the server id of such an activity (an attachment,
/// an edit) and is resolved through the id map just before sending.
class OutboxOp {
  OutboxOp({
    this.id,
    required this.kind,
    required this.method,
    required this.path,
    this.body,
    this.localRef,
    this.dependsOn,
    this.filePath,
    this.pieceType,
    this.attempts = 0,
    this.lastError,
  });

  final int? id;
  final String kind;
  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final String? localRef;
  final String? dependsOn;
  final String? filePath;
  final String? pieceType;
  final int attempts;
  final String? lastError;

  Map<String, Object?> toRow() => {
        'kind': kind,
        'method': method,
        'path': path,
        'body': body == null ? null : jsonEncode(body),
        'local_ref': localRef,
        'depends_on': dependsOn,
        'file_path': filePath,
        'piece_type': pieceType,
        'attempts': attempts,
        'last_error': lastError,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      };

  factory OutboxOp.fromRow(Map<String, Object?> r) => OutboxOp(
        id: r['id'] as int?,
        kind: r['kind'] as String,
        method: r['method'] as String,
        path: r['path'] as String,
        body: r['body'] == null ? null : Map<String, dynamic>.from(jsonDecode(r['body'] as String) as Map),
        localRef: r['local_ref'] as String?,
        dependsOn: r['depends_on'] as String?,
        filePath: r['file_path'] as String?,
        pieceType: r['piece_type'] as String?,
        attempts: (r['attempts'] as int?) ?? 0,
        lastError: r['last_error'] as String?,
      );
}

/// The tour data kept on the phone: the cached programme(s) and the outbox of
/// writes made without network. Its own database file, so the existing app
/// database and its migrations are left alone.
class TourneeLocalStore {
  TourneeLocalStore._(this._db);

  final Database _db;
  static TourneeLocalStore? _instance;

  static Future<TourneeLocalStore> open() async {
    if (_instance != null) return _instance!;
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'dayco_tournee.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE cache (key TEXT PRIMARY KEY, json TEXT NOT NULL, updated_at INTEGER NOT NULL)');
        await db.execute('''
          CREATE TABLE outbox (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            method TEXT NOT NULL,
            path TEXT NOT NULL,
            body TEXT,
            local_ref TEXT,
            depends_on TEXT,
            file_path TEXT,
            piece_type TEXT,
            attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            created_at INTEGER NOT NULL
          )''');
        await db.execute('CREATE TABLE id_map (local_id TEXT PRIMARY KEY, server_id TEXT NOT NULL)');
      },
    );
    return _instance = TourneeLocalStore._(db);
  }

  // ---- programme cache -------------------------------------------------------------

  Future<void> saveProgramme(Programme? p) async {
    if (p == null) {
      await _db.delete('cache', where: 'key = ?', whereArgs: ['today']);
      return;
    }
    await _db.insert(
      'cache',
      {'key': 'today', 'json': jsonEncode(p.toJson()), 'updated_at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Programme?> loadProgramme() async {
    final rows = await _db.query('cache', where: 'key = ?', whereArgs: ['today']);
    if (rows.isEmpty) return null;
    try {
      return Programme.fromJson(Map<String, dynamic>.from(jsonDecode(rows.first['json'] as String) as Map));
    } catch (_) {
      return null;
    }
  }

  // ---- outbox ----------------------------------------------------------------------

  Future<int> enqueue(OutboxOp op) => _db.insert('outbox', op.toRow());

  Future<List<OutboxOp>> pending() async =>
      (await _db.query('outbox', orderBy: 'id ASC')).map(OutboxOp.fromRow).toList();

  Future<int> pendingCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM outbox')) ?? 0;

  Future<void> remove(int id) => _db.delete('outbox', where: 'id = ?', whereArgs: [id]);

  Future<void> markFailed(int id, String error) => _db.rawUpdate(
        'UPDATE outbox SET attempts = attempts + 1, last_error = ? WHERE id = ?',
        [error, id],
      );

  Future<void> mapId(String localId, String serverId) => _db.insert(
        'id_map',
        {'local_id': localId, 'server_id': serverId},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<String?> serverId(String localId) async {
    final rows = await _db.query('id_map', where: 'local_id = ?', whereArgs: [localId]);
    return rows.isEmpty ? null : rows.first['server_id'] as String;
  }

  /// On logout: nothing of one commercial's day may leak to the next user.
  Future<void> clear() async {
    await _db.delete('cache');
    await _db.delete('outbox');
    await _db.delete('id_map');
  }
}
