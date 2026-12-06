import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

abstract interface class AppSettingsRepository {
  Future<void> ensureDefaults();
  Future<Map<String, String>> loadAll();
  Future<void> save(String key, String value);
}

class SqliteAppSettingsRepository implements AppSettingsRepository {
  SqliteAppSettingsRepository(this._database);

  final AppDatabase _database;

  static const Map<String, String> defaults = {
    'locale': 'ar',
    'theme_mode': 'dark',
    'accent_color': 'red',
    // Zero means retain indefinitely; deletion is always an explicit action.
    'audit_retention_days': '0',
    'operation_retention_days': '0',
    // Legacy router test engine defaults copied from WIFI-CARD-TEST AppPreferences.
    'legacy_preload_enabled': 'true',
    'legacy_worker_count': '1',
    'legacy_page_load_delay_ms': '2000',
    'legacy_card_test_delay_ms': '3000',
    'legacy_screenshot_delay_ms': '2000',
    'legacy_inter_card_delay_ms': '500',
    'legacy_vibrate_on_success': 'true',
    'legacy_sound_on_success': 'false',
  };

  @override
  Future<void> ensureDefaults() async {
    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      for (final entry in defaults.entries) {
        await txn.insert(
          'app_settings',
          {
            'setting_key': entry.key,
            'setting_value': entry.value,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  @override
  Future<Map<String, String>> loadAll() async {
    final db = await _database.database;
    final rows = await db.query('app_settings');
    return {
      for (final row in rows)
        row['setting_key']! as String: row['setting_value']! as String,
    };
  }

  @override
  Future<void> save(String key, String value) async {
    if (!defaults.containsKey(key)) {
      throw ArgumentError.value(key, 'key', 'Unsupported app preference.');
    }

    final db = await _database.database;
    await db.insert(
      'app_settings',
      {
        'setting_key': key,
        'setting_value': value,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
