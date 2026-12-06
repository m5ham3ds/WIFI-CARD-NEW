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
    await _ensureLegacyRouterProfiles(db);
    final rows = await db.query(
      'router_profiles',
      orderBy: 'is_default DESC, name COLLATE NOCASE ASC',
    );
    return rows.map(RouterProfile.fromDatabaseMap).toList(growable: false);
  }

  Future<void> _ensureLegacyRouterProfiles(Database db) async {
    final now = DateTime.now();
    final seeds = <RouterProfile>[
      RouterProfile(
        id: '00000000-0000-4000-8000-000000000001',
        name: 'شبكة معتصم نت',
        host: 'wifi.sd.net',
        protocol: RouterProtocol.http,
        port: 80,
        description: '',
        integrationKind: RouterIntegrationKind.manual,
        credentialRef: null,
        isActive: true,
        isDefault: false,
        createdAt: now,
        updatedAt: now,
      ),
      RouterProfile(
        id: '00000000-0000-4000-8000-000000000002',
        name: 'بيلو',
        host: 'www.bello.com',
        protocol: RouterProtocol.http,
        port: 80,
        description: '',
        integrationKind: RouterIntegrationKind.manual,
        credentialRef: null,
        isActive: true,
        isDefault: false,
        createdAt: now,
        updatedAt: now,
      ),
      RouterProfile(
        id: '00000000-0000-4000-8000-000000000003',
        name: 'شبكة الباشا',
        host: 'wifi.sd.net',
        protocol: RouterProtocol.http,
        port: 80,
        description: '',
        integrationKind: RouterIntegrationKind.manual,
        credentialRef: null,
        isActive: true,
        isDefault: false,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    await db.transaction((txn) async {
      final seedMarker = await txn.query(
        'app_settings',
        columns: ['setting_value'],
        where: 'setting_key = ?',
        whereArgs: ['legacy_router_profiles_seeded'],
        limit: 1,
      );
      if (seedMarker.isNotEmpty) return;

      for (final profile in seeds) {
        final existing = await txn.query(
          'router_profiles',
          columns: ['id'],
          where: 'id = ? OR name = ?',
          whereArgs: [profile.id, profile.name],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('router_profiles', profile.toDatabaseMap());
        }
      }

      final defaults = await txn.query(
        'router_profiles',
        columns: ['id'],
        where: 'is_default = 1',
        limit: 1,
      );
      if (defaults.isNotEmpty) return;

      var candidates = await txn.query(
        'router_profiles',
        columns: ['id'],
        where: '(id = ? OR name = ?) AND is_active = 1',
        whereArgs: [seeds.first.id, seeds.first.name],
        limit: 1,
      );
      if (candidates.isEmpty) {
        candidates = await txn.query(
          'router_profiles',
          columns: ['id'],
          where: 'is_active = 1',
          orderBy: 'name COLLATE NOCASE ASC',
          limit: 1,
        );
      }
      if (candidates.isNotEmpty) {
        await txn.update(
          'router_profiles',
          {'is_default': 1},
          where: 'id = ?',
          whereArgs: [candidates.single['id']],
        );
      }

      await txn.insert(
        'app_settings',
        {
          'setting_key': 'legacy_router_profiles_seeded',
          'setting_value': '1',
          'updated_at': now.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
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

    // Remove the secure-store entry only after the database transaction commits.
    // If cleanup fails, the caller receives a distinct warning: the profile is
    // already deleted, but a secure-store entry may need cleanup.
    if (profile.credentialRef != null) {
      try {
        await _credentialStore.deleteRouterCredentials(profile.credentialRef!);
      } catch (_) {
        try {
          await _auditRepository.record(
            entityType: 'router_credential',
            entityId: id,
            action: 'cleanup_pending',
            summary: 'Router profile was deleted but secure credential cleanup failed',
          );
        } catch (_) {
          // Preserve the original cleanup exception for the caller.
        }
        throw const RouterCredentialCleanupException();
      }
    }
  }
}
