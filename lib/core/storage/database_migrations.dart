import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';

/// Central migration entry point.
///
/// Every future schema change must add a sequential versioned migration here.
/// Existing data is never dropped or recreated automatically.
abstract final class DatabaseMigrations {
  static Future<void> migrate(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    var version = oldVersion;

    if (version < 1 && newVersion >= 1) {
      await DatabaseSchema.createV1(db);
      version = 1;
    }

    if (version < 2 && newVersion >= 2) {
      await DatabaseSchema.createV2(db);
      version = 2;
    }

    if (version < 3 && newVersion >= 3) {
      await DatabaseSchema.createV3(db);
      version = 3;
    }

    if (version < 4 && newVersion >= 4) {
      await DatabaseSchema.createV4(db);
      version = 4;
    }

    if (version < 5 && newVersion >= 5) {
      await DatabaseSchema.createV5(db);
      version = 5;
    }

    if (version < 6 && newVersion >= 6) {
      await DatabaseSchema.createV6(db);
      version = 6;
    }

    if (version != newVersion) {
      throw StateError(
        'No database migration path from version $oldVersion to $newVersion.',
      );
    }
  }
}
