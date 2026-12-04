import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'database_migrations.dart';
import 'database_schema.dart';

/// Owns the single local SQLite database used by the app.
class AppDatabase {
  AppDatabase();

  static const String databaseFileName = 'wifi_card_local.db';
  static const int schemaVersion = 1;

  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null) return current;

    final pending = _opening;
    if (pending != null) return pending;

    final opening = _openDatabase();
    _opening = opening;

    try {
      final opened = await opening;
      _database = opened;
      return opened;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _openDatabase() async {
    final directory = await getDatabasesPath();
    final databasePath = path.join(directory, databaseFileName);

    return openDatabase(
      databasePath,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.rawQuery('PRAGMA journal_mode = WAL');
      },
      onCreate: (db, version) => DatabaseSchema.createV1(db),
      onUpgrade: (db, oldVersion, newVersion) =>
          DatabaseMigrations.migrate(db, oldVersion, newVersion),
      onDowngrade: (db, oldVersion, newVersion) async {
        throw StateError(
          'Database downgrade from $oldVersion to $newVersion is not supported.',
        );
      },
    );
  }

  Future<void> close() async {
    final current = _database;
    if (current == null) return;
    await current.close();
    _database = null;
    _opening = null;
  }
}
