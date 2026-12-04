import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../domain/voucher_generation_settings.dart';

abstract interface class VoucherGenerationSettingsRepository {
  Future<VoucherGenerationSettings> getForRouter(String routerProfileId);
  Future<void> save(VoucherGenerationSettings settings);
}

class SqliteVoucherGenerationSettingsRepository
    implements VoucherGenerationSettingsRepository {
  SqliteVoucherGenerationSettingsRepository(this._database);

  final AppDatabase _database;

  @override
  Future<VoucherGenerationSettings> getForRouter(String routerProfileId) async {
    if (routerProfileId.trim().isEmpty) {
      throw ArgumentError.value(routerProfileId, 'routerProfileId');
    }
    final db = await _database.database;
    final rows = await db.query(
      'router_voucher_settings',
      where: 'router_profile_id = ?',
      whereArgs: [routerProfileId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return VoucherGenerationSettings.fromDatabaseMap(rows.single);
    }

    final defaults = VoucherGenerationSettings.defaults(routerProfileId);
    await db.insert(
      'router_voucher_settings',
      defaults.toDatabaseMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    final stored = await db.query(
      'router_voucher_settings',
      where: 'router_profile_id = ?',
      whereArgs: [routerProfileId],
      limit: 1,
    );
    if (stored.isEmpty) {
      throw StateError('Generation settings could not be initialized.');
    }
    return VoucherGenerationSettings.fromDatabaseMap(stored.single);
  }

  @override
  Future<void> save(VoucherGenerationSettings settings) async {
    settings.validate();
    final db = await _database.database;
    final values = settings.toDatabaseMap();
    values['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'router_voucher_settings',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
