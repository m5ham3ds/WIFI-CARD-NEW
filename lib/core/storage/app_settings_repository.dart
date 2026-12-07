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
    'theme_mode': 'system',
    'accent_color': 'blue',
    // Legacy router test engine defaults copied from WIFI-CARD-TEST AppPreferences.
    'legacy_preload_enabled': 'false',
    'legacy_preload_default_migrated': 'false',
    'legacy_worker_count': '1',
    'legacy_page_load_delay_ms': '2000',
    'legacy_card_test_delay_ms': '3000',
    'legacy_page_load_wait_mode': 'result',
    'legacy_card_result_wait_mode': 'result',
    'legacy_screenshot_delay_ms': '500',
    'legacy_inter_card_delay_ms': '0',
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
      // The extra delay was not a user-selectable setting. Migrate only its
      // previous application default so a card is not needlessly held back.
      await txn.update(
        'app_settings',
        {
          'setting_value': '0',
          'updated_at': now,
        },
        where: "setting_key = ? AND setting_value = ?",
        whereArgs: ['legacy_inter_card_delay_ms', '500'],
      );

      // Migrate the original preload default to disabled, without overwriting
      // a choice the user changed after the original preference defaults were saved.
      final preloadMigrationRows = await txn.query(
        'app_settings',
        columns: ['setting_value'],
        where: 'setting_key = ?',
        whereArgs: ['legacy_preload_default_migrated'],
        limit: 1,
      );
      if (preloadMigrationRows.isNotEmpty &&
          preloadMigrationRows.single['setting_value'] == 'false') {
        final preloadRows = await txn.query(
          'app_settings',
          columns: ['setting_value', 'updated_at'],
          where: 'setting_key = ?',
          whereArgs: ['legacy_preload_enabled'],
          limit: 1,
        );
        if (preloadRows.isNotEmpty) {
          final originalRows = await txn.query(
            'app_settings',
            columns: ['updated_at'],
            where: "setting_key IN ('locale', 'accent_color', 'theme_mode')",
          );
          if (originalRows.length == 3) {
            final oldestOriginalSetting = originalRows
                .map((row) => row['updated_at'] as int? ?? now)
                .reduce((a, b) => a < b ? a : b);
            final preload = preloadRows.single;
            final preloadUpdatedAt = preload['updated_at'] as int? ?? now;
            if (preload['setting_value'] == 'true' &&
                preloadUpdatedAt <= oldestOriginalSetting) {
              await txn.update(
                'app_settings',
                {'setting_value': 'false', 'updated_at': now},
                where: 'setting_key = ?',
                whereArgs: ['legacy_preload_enabled'],
              );
            }
          }
        }
        await txn.update(
          'app_settings',
          {'setting_value': 'true', 'updated_at': now},
          where: 'setting_key = ?',
          whereArgs: ['legacy_preload_default_migrated'],
        );
      }

      // Migrate the original untouched dark default to System, while keeping
      // a theme that the user explicitly changed after installation.
      final themeRows = await txn.query(
        'app_settings',
        columns: ['setting_value', 'updated_at'],
        where: 'setting_key = ?',
        whereArgs: ['theme_mode'],
        limit: 1,
      );
      final originalRows = await txn.query(
        'app_settings',
        columns: ['updated_at'],
        where: "setting_key IN ('locale', 'accent_color', 'theme_mode')",
      );
      if (themeRows.isNotEmpty && originalRows.length == 3) {
        final theme = themeRows.single;
        final updatedAt = theme['updated_at'] as int? ?? now;
        final oldestOriginalSetting = originalRows
            .map((row) => row['updated_at'] as int? ?? now)
            .reduce((a, b) => a < b ? a : b);
        if (theme['setting_value'] == 'dark' &&
            updatedAt <= oldestOriginalSetting) {
          await txn.update(
            'app_settings',
            {'setting_value': 'system', 'updated_at': now},
            where: 'setting_key = ?',
            whereArgs: ['theme_mode'],
          );
        }
        final accentRows = await txn.query(
          'app_settings',
          columns: ['setting_value', 'updated_at'],
          where: 'setting_key = ?',
          whereArgs: ['accent_color'],
          limit: 1,
        );
        if (accentRows.isNotEmpty) {
          final accent = accentRows.single;
          final accentUpdatedAt = accent['updated_at'] as int? ?? now;
          if (accent['setting_value'] == 'red' &&
              accentUpdatedAt <= oldestOriginalSetting) {
            await txn.update(
              'app_settings',
              {'setting_value': 'blue', 'updated_at': now},
              where: 'setting_key = ?',
              whereArgs: ['accent_color'],
            );
          }
        }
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
