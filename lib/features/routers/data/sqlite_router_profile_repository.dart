import 'package:sqflite/sqflite.dart';

import '../../../core/security/secure_credential_store.dart';
import '../../../core/storage/app_database.dart';
import '../../history/data/audit_repository.dart';
import '../domain/router_profile.dart';
import 'router_profile_repository.dart';

class SqliteRouterProfileRepository implements RouterProfileRepository {
  SqliteRouterProfileRepository(
    this._database, {
    AuditRepository? auditRepository,
    SecureCredentialStore? credentialStore,
  })  : _auditRepository = auditRepository ?? AuditRepository(_database),
        _credentialStore = credentialStore ?? SecureCredentialStore();

  final AppDatabase _database;
  final AuditRepository _auditRepository;
  final SecureCredentialStore _credentialStore;

  @override
  Future<List<RouterProfile>> getAll() async {
    final db = await _database.database;
    final rows = await db.query(
      'router_profiles',
      orderBy: 'is_default DESC, name COLLATE NOCASE ASC',
    );
    return rows.map(RouterProfile.fromDatabaseMap).toList(growable: false);
  }

  @override
  Future<RouterProfile?> getById(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      'router_profiles',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return RouterProfile.fromDatabaseMap(rows.single);
  }

  @override
  Future<void> save(RouterProfile profile) async {
    if (profile.name.trim().isEmpty) {
      throw ArgumentError.value(profile.name, 'name', 'A profile name is required.');
    }
    if (profile.host.trim().isEmpty) {
      throw ArgumentError.value(profile.host, 'host', 'A router host is required.');
    }
    if (profile.port < 1 || profile.port > 65535) {
      throw RangeError.range(profile.port, 1, 65535, 'port');
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      if (profile.isDefault) {
        await txn.update(
          'router_profiles',
          {'is_default': 0},
          where: 'id != ?',
          whereArgs: [profile.id],
        );
      }

      final existing = await txn.query(
        'router_profiles',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [profile.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.insert('router_profiles', profile.toDatabaseMap());
      } else {
        await txn.update(
          'router_profiles',
          profile.toDatabaseMap(),
          where: 'id = ?',
          whereArgs: [profile.id],
        );
      }

      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'router_profile',
        entityId: profile.id,
        action: 'saved',
        summary: 'Router profile saved: ${profile.name}',
        safeMetadata: {
          'protocol': profile.protocol.databaseValue,
          'port': profile.port,
          'is_default': profile.isDefault,
        },
      );
    });
  }

  @override
  Future<void> delete(String id) async {
    final profile = await getById(id);
    if (profile == null) return;

    // SQLite and secure storage do not share a transaction. Remove the secret
    // first so a failed database deletion cannot leave an orphaned credential.
    if (profile.credentialRef != null) {
      await _credentialStore.deleteRouterCredentials(profile.credentialRef!);
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      final deleted = await txn.delete(
        'router_profiles',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted == 0) return;

      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'router_profile',
        entityId: id,
        action: 'deleted',
        summary: 'Router profile deleted: ${profile.name}',
      );
    });
  }
}
