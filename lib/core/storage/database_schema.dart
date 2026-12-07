import 'package:sqflite/sqflite.dart';

abstract final class DatabaseSchema {
  static Future<void> createV1(DatabaseExecutor db) async {
    const statements = <String>[
      '''
      CREATE TABLE app_settings (
        setting_key TEXT PRIMARY KEY NOT NULL,
        setting_value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
      ''',
      '''
      CREATE TABLE router_profiles (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        host TEXT NOT NULL,
        protocol TEXT NOT NULL DEFAULT 'https'
          CHECK (protocol IN ('http', 'https')),
        port INTEGER NOT NULL DEFAULT 443
          CHECK (port BETWEEN 1 AND 65535),
        description TEXT NOT NULL DEFAULT '',
        integration_kind TEXT NOT NULL DEFAULT 'manual'
          CHECK (integration_kind IN ('manual', 'official_admin_api')),
        credential_ref TEXT,
        is_active INTEGER NOT NULL DEFAULT 1
          CHECK (is_active IN (0, 1)),
        is_default INTEGER NOT NULL DEFAULT 0
          CHECK (is_default IN (0, 1)),
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
      ''',
      '''
      CREATE TABLE voucher_import_batches (
        id TEXT PRIMARY KEY NOT NULL,
        source_name TEXT NOT NULL,
        source_label TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'completed', 'completed_with_errors', 'failed')),
        total_rows INTEGER NOT NULL DEFAULT 0 CHECK (total_rows >= 0),
        accepted_rows INTEGER NOT NULL DEFAULT 0 CHECK (accepted_rows >= 0),
        duplicate_rows INTEGER NOT NULL DEFAULT 0 CHECK (duplicate_rows >= 0),
        rejected_rows INTEGER NOT NULL DEFAULT 0 CHECK (rejected_rows >= 0),
        created_at INTEGER NOT NULL,
        completed_at INTEGER
      )
      ''',
      '''
      CREATE TABLE vouchers (
        id TEXT PRIMARY KEY NOT NULL,
        batch_id TEXT,
        router_profile_id TEXT,
        code_ciphertext TEXT NOT NULL,
        code_nonce TEXT NOT NULL,
        code_mac TEXT NOT NULL,
        code_fingerprint TEXT NOT NULL UNIQUE,
        code_hint TEXT NOT NULL,
        local_state TEXT NOT NULL DEFAULT 'available'
          CHECK (local_state IN ('available', 'assigned', 'archived', 'unknown')),
        verification_status TEXT NOT NULL DEFAULT 'unknown'
          CHECK (verification_status IN ('unknown', 'valid', 'invalid', 'suspended')),
        verification_source TEXT,
        verified_at INTEGER,
        source_label TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (batch_id) REFERENCES voucher_import_batches(id)
          ON UPDATE CASCADE ON DELETE SET NULL,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE SET NULL
      )
      ''',
      '''
      CREATE TABLE admin_operations (
        id TEXT PRIMARY KEY NOT NULL,
        operation_type TEXT NOT NULL
          CHECK (operation_type IN (
            'voucher_import',
            'voucher_export',
            'backup_restore',
            'official_api_sync',
            'profile_maintenance'
          )),
        title TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'queued'
          CHECK (status IN ('queued', 'running', 'completed', 'failed', 'cancelled')),
        source_label TEXT NOT NULL DEFAULT '',
        router_profile_id TEXT,
        router_name_snapshot TEXT,
        completed_items INTEGER NOT NULL DEFAULT 0 CHECK (completed_items >= 0),
        total_items INTEGER NOT NULL DEFAULT 0 CHECK (total_items >= 0),
        result_summary TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        started_at INTEGER,
        finished_at INTEGER,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE SET NULL
      )
      ''',
      '''
      CREATE TABLE operation_events (
        id TEXT PRIMARY KEY NOT NULL,
        operation_id TEXT NOT NULL,
        level TEXT NOT NULL DEFAULT 'info'
          CHECK (level IN ('info', 'success', 'warning', 'error')),
        event_code TEXT NOT NULL,
        message TEXT NOT NULL,
        metadata_json TEXT,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (operation_id) REFERENCES admin_operations(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
      ''',
      '''
      CREATE TABLE audit_events (
        id TEXT PRIMARY KEY NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        summary TEXT NOT NULL,
        metadata_json TEXT,
        created_at INTEGER NOT NULL
      )
      ''',
      'CREATE UNIQUE INDEX idx_router_profiles_name ON router_profiles(name COLLATE NOCASE)',
      'CREATE UNIQUE INDEX idx_router_profiles_single_default ON router_profiles(is_default) WHERE is_default = 1',
      'CREATE INDEX idx_router_profiles_active ON router_profiles(is_active, name COLLATE NOCASE)',
      'CREATE INDEX idx_vouchers_state_created ON vouchers(local_state, created_at DESC)',
      'CREATE INDEX idx_vouchers_batch ON vouchers(batch_id)',
      'CREATE INDEX idx_vouchers_router ON vouchers(router_profile_id)',
      'CREATE INDEX idx_voucher_batches_created ON voucher_import_batches(created_at DESC)',
      'CREATE INDEX idx_admin_operations_status_created ON admin_operations(status, created_at DESC)',
      'CREATE INDEX idx_admin_operations_router ON admin_operations(router_profile_id, created_at DESC)',
      'CREATE INDEX idx_operation_events_operation_created ON operation_events(operation_id, created_at ASC)',
      'CREATE INDEX idx_audit_events_entity_created ON audit_events(entity_type, entity_id, created_at DESC)',
      'CREATE INDEX idx_audit_events_created ON audit_events(created_at DESC)',
    ];

    for (final statement in statements) {
      await db.execute(statement);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    const defaults = <String, String>{
      'locale': 'ar',
      'theme_mode': 'system',
      'accent_color': 'red',
    };

    for (final entry in defaults.entries) {
      await db.insert(
        'app_settings',
        {
          'setting_key': entry.key,
          'setting_value': entry.value,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  static Future<void> createV2(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE router_voucher_settings (
        router_profile_id TEXT PRIMARY KEY NOT NULL,
        prefix TEXT NOT NULL DEFAULT 'D',
        code_length INTEGER NOT NULL DEFAULT 6
          CHECK (code_length BETWEEN 1 AND 32),
        count INTEGER NOT NULL DEFAULT 50
          CHECK (count BETWEEN 1 AND 9999),
        charset TEXT NOT NULL DEFAULT '0123456789',
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE voucher_generation_batches (
        id TEXT PRIMARY KEY NOT NULL,
        router_profile_id TEXT NOT NULL,
        router_name_snapshot TEXT NOT NULL,
        prefix TEXT NOT NULL,
        code_length INTEGER NOT NULL CHECK (code_length BETWEEN 1 AND 32),
        requested_count INTEGER NOT NULL
          CHECK (requested_count BETWEEN 1 AND 9999),
        charset TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE voucher_drafts (
        id TEXT PRIMARY KEY NOT NULL,
        batch_id TEXT NOT NULL,
        code_ciphertext TEXT NOT NULL,
        code_nonce TEXT NOT NULL,
        code_mac TEXT NOT NULL,
        code_fingerprint TEXT NOT NULL,
        code_hint TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (batch_id) REFERENCES voucher_generation_batches(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_voucher_generation_router_created '
      'ON voucher_generation_batches(router_profile_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_voucher_drafts_batch_created '
      'ON voucher_drafts(batch_id, created_at ASC)',
    );
  }

  static Future<void> createV3(DatabaseExecutor db) async {
    // Issuance proof is explicit. Existing/imported/manual vouchers remain
    // unconfirmed until a documented issuer returns a per-voucher success.
    await db.execute(
      "ALTER TABLE vouchers ADD COLUMN issuance_confirmed INTEGER NOT NULL DEFAULT 0 CHECK (issuance_confirmed IN (0, 1))",
    );
    await db.execute('ALTER TABLE vouchers ADD COLUMN issuance_source TEXT');
    await db.execute('ALTER TABLE vouchers ADD COLUMN provider_reference TEXT');
    await db.execute('ALTER TABLE vouchers ADD COLUMN issued_at INTEGER');
    await db.execute('ALTER TABLE vouchers ADD COLUMN generation_batch_id TEXT');

    // A batch can be submitted only once automatically. Ambiguous network
    // outcomes remain locked until a provider-specific reconciliation exists.
    await db.execute(
      "ALTER TABLE voucher_generation_batches ADD COLUMN issuance_state TEXT NOT NULL DEFAULT 'pending' CHECK (issuance_state IN ('pending', 'in_progress', 'completed', 'partial', 'rejected', 'indeterminate'))",
    );
    await db.execute(
      'ALTER TABLE voucher_generation_batches ADD COLUMN issuance_attempted_at INTEGER',
    );
    await db.execute(
      'ALTER TABLE voucher_generation_batches ADD COLUMN issuer_id TEXT',
    );
    await db.execute(
      'CREATE INDEX idx_vouchers_issued_router ON vouchers(router_profile_id, issuance_confirmed, issued_at DESC)',
    );

    await db.execute('''
      CREATE TABLE verification_sessions (
        id TEXT PRIMARY KEY NOT NULL,
        router_profile_id TEXT NOT NULL,
        verifier_id TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN (
          'running', 'completed', 'partial', 'indeterminate', 'failed'
        )),
        requested_count INTEGER NOT NULL CHECK (requested_count > 0),
        valid_count INTEGER NOT NULL DEFAULT 0 CHECK (valid_count >= 0),
        invalid_count INTEGER NOT NULL DEFAULT 0 CHECK (invalid_count >= 0),
        suspended_count INTEGER NOT NULL DEFAULT 0 CHECK (suspended_count >= 0),
        unknown_count INTEGER NOT NULL DEFAULT 0 CHECK (unknown_count >= 0),
        created_at INTEGER NOT NULL,
        started_at INTEGER NOT NULL,
        finished_at INTEGER,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE verification_session_items (
        id TEXT PRIMARY KEY NOT NULL,
        session_id TEXT NOT NULL,
        voucher_id TEXT NOT NULL,
        result_status TEXT NOT NULL CHECK (result_status IN (
          'valid', 'invalid', 'suspended', 'unknown'
        )),
        safe_message TEXT NOT NULL DEFAULT '',
        provider_reference TEXT,
        verified_at INTEGER NOT NULL,
        UNIQUE (session_id, voucher_id),
        FOREIGN KEY (session_id) REFERENCES verification_sessions(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY (voucher_id) REFERENCES vouchers(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_verification_sessions_router_created ON verification_sessions(router_profile_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_verification_items_session ON verification_session_items(session_id, verified_at ASC)',
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    const retentionDefaults = <String, String>{
      'audit_retention_days': '0',
      'operation_retention_days': '0',
    };
    for (final entry in retentionDefaults.entries) {
      await db.insert(
        'app_settings',
        {
          'setting_key': entry.key,
          'setting_value': entry.value,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  static Future<void> createV4(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN strategy_id TEXT NOT NULL DEFAULT 'generic'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN login_path TEXT NOT NULL DEFAULT '/login'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN username_selector TEXT NOT NULL DEFAULT 'input[name=username]'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN password_selector TEXT NOT NULL DEFAULT 'input[name=password]'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN submit_selector TEXT NOT NULL DEFAULT 'button[type=submit]'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN logout_selector TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN success_indicator TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN failure_indicator TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN auth_type TEXT NOT NULL DEFAULT 'FORM'",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN password_enabled INTEGER NOT NULL DEFAULT 0 CHECK (password_enabled IN (0, 1))",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN md5_salt TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE router_profiles ADD COLUMN custom_js TEXT",
    );
  }



  /// Expand generation quantities to 9,999 and allow repeated draft codes when
  /// the configured character space cannot supply the requested unique count.
  /// Preserve all existing voucher/session history while removing the
  /// generated-draft uniqueness limit and raising the batch ceiling to 9,999.
  static Future<void> createV6(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE router_voucher_settings_v6 (
        router_profile_id TEXT PRIMARY KEY NOT NULL,
        prefix TEXT NOT NULL DEFAULT 'D',
        code_length INTEGER NOT NULL DEFAULT 6
          CHECK (code_length BETWEEN 1 AND 32),
        count INTEGER NOT NULL DEFAULT 50
          CHECK (count BETWEEN 1 AND 9999),
        charset TEXT NOT NULL DEFAULT '0123456789',
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO router_voucher_settings_v6
      SELECT router_profile_id, prefix, code_length, count, charset, updated_at
      FROM router_voucher_settings
    ''');

    await db.execute('''
      CREATE TABLE voucher_generation_batches_v6 (
        id TEXT PRIMARY KEY NOT NULL,
        router_profile_id TEXT NOT NULL,
        router_name_snapshot TEXT NOT NULL,
        prefix TEXT NOT NULL,
        code_length INTEGER NOT NULL CHECK (code_length BETWEEN 1 AND 32),
        requested_count INTEGER NOT NULL CHECK (requested_count BETWEEN 1 AND 9999),
        charset TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        issuance_state TEXT NOT NULL DEFAULT 'pending'
          CHECK (issuance_state IN ('pending', 'in_progress', 'completed', 'partial', 'rejected', 'indeterminate')),
        issuance_attempted_at INTEGER,
        issuer_id TEXT
      )
    ''');
    await db.execute('''
      INSERT INTO voucher_generation_batches_v6 (
        id, router_profile_id, router_name_snapshot, prefix, code_length,
        requested_count, charset, created_at, issuance_state,
        issuance_attempted_at, issuer_id
      )
      SELECT
        id, router_profile_id, router_name_snapshot, prefix, code_length,
        requested_count, charset, created_at, issuance_state,
        issuance_attempted_at, issuer_id
      FROM voucher_generation_batches
    ''');

    await db.execute('''
      CREATE TABLE voucher_drafts_v6 (
        id TEXT PRIMARY KEY NOT NULL,
        batch_id TEXT NOT NULL,
        code_ciphertext TEXT NOT NULL,
        code_nonce TEXT NOT NULL,
        code_mac TEXT NOT NULL,
        code_fingerprint TEXT NOT NULL,
        code_hint TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (batch_id) REFERENCES voucher_generation_batches_v6(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO voucher_drafts_v6 (
        id, batch_id, code_ciphertext, code_nonce, code_mac,
        code_fingerprint, code_hint, created_at
      )
      SELECT id, batch_id, code_ciphertext, code_nonce, code_mac,
        code_fingerprint, code_hint, created_at
      FROM voucher_drafts
    ''');

    // These two tables reference the batch and draft tables above, so they
    // are copied too before the old parent tables are replaced.
    await db.execute('''
      CREATE TABLE legacy_test_sessions_v6 (
        id TEXT PRIMARY KEY NOT NULL,
        router_profile_id TEXT NOT NULL,
        router_name_snapshot TEXT NOT NULL,
        generation_batch_id TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN (
          'queued', 'running', 'paused', 'waiting_wifi',
          'completed', 'partial', 'failed', 'cancelled', 'indeterminate'
        )),
        requested_count INTEGER NOT NULL CHECK (requested_count > 0),
        completed_count INTEGER NOT NULL DEFAULT 0 CHECK (completed_count >= 0),
        success_count INTEGER NOT NULL DEFAULT 0 CHECK (success_count >= 0),
        failure_count INTEGER NOT NULL DEFAULT 0 CHECK (failure_count >= 0),
        technical_count INTEGER NOT NULL DEFAULT 0 CHECK (technical_count >= 0),
        message TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        started_at INTEGER,
        finished_at INTEGER,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE RESTRICT,
        FOREIGN KEY (generation_batch_id) REFERENCES voucher_generation_batches_v6(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      INSERT INTO legacy_test_sessions_v6 (
        id, router_profile_id, router_name_snapshot, generation_batch_id, status,
        requested_count, completed_count, success_count, failure_count,
        technical_count, message, created_at, started_at, finished_at
      )
      SELECT
        id, router_profile_id, router_name_snapshot, generation_batch_id, status,
        requested_count, completed_count, success_count, failure_count,
        technical_count, message, created_at, started_at, finished_at
      FROM legacy_test_sessions
    ''');

    await db.execute('''
      CREATE TABLE legacy_test_results_v6 (
        id TEXT PRIMARY KEY NOT NULL,
        session_id TEXT NOT NULL,
        draft_id TEXT NOT NULL,
        state TEXT NOT NULL,
        category TEXT NOT NULL CHECK (category IN (
          'SUCCESS', 'FAILURE', 'TIMEOUT', 'NETWORK_ERROR', 'ENGINE_ERROR'
        )),
        sub_reason TEXT NOT NULL,
        message TEXT NOT NULL DEFAULT '',
        duration_ms INTEGER NOT NULL DEFAULT 0 CHECK (duration_ms >= 0),
        success_reason TEXT,
        tested_at INTEGER NOT NULL,
        UNIQUE (session_id, draft_id),
        FOREIGN KEY (session_id) REFERENCES legacy_test_sessions_v6(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY (draft_id) REFERENCES voucher_drafts_v6(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      INSERT INTO legacy_test_results_v6 (
        id, session_id, draft_id, state, category, sub_reason, message,
        duration_ms, success_reason, tested_at
      )
      SELECT
        id, session_id, draft_id, state, category, sub_reason, message,
        duration_ms, success_reason, tested_at
      FROM legacy_test_results
    ''');

    await db.execute('DROP TABLE legacy_test_results');
    await db.execute('DROP TABLE legacy_test_sessions');
    await db.execute('DROP TABLE voucher_drafts');
    await db.execute('DROP TABLE voucher_generation_batches');
    await db.execute('DROP TABLE router_voucher_settings');

    await db.execute(
      'ALTER TABLE router_voucher_settings_v6 RENAME TO router_voucher_settings',
    );
    await db.execute(
      'ALTER TABLE voucher_generation_batches_v6 RENAME TO voucher_generation_batches',
    );
    await db.execute(
      'ALTER TABLE voucher_drafts_v6 RENAME TO voucher_drafts',
    );
    await db.execute(
      'ALTER TABLE legacy_test_sessions_v6 RENAME TO legacy_test_sessions',
    );
    await db.execute(
      'ALTER TABLE legacy_test_results_v6 RENAME TO legacy_test_results',
    );

    await db.execute(
      'CREATE INDEX idx_voucher_generation_router_created '
      'ON voucher_generation_batches(router_profile_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_voucher_drafts_batch_created '
      'ON voucher_drafts(batch_id, created_at ASC)',
    );
    await db.execute(
      'CREATE INDEX idx_legacy_test_sessions_router_created '
      'ON legacy_test_sessions(router_profile_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_legacy_test_sessions_batch '
      'ON legacy_test_sessions(generation_batch_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_legacy_test_results_session '
      'ON legacy_test_results(session_id, tested_at ASC)',
    );

    final violations = await db.rawQuery('PRAGMA foreign_key_check');
    if (violations.isNotEmpty) {
      throw StateError('Voucher-generation migration produced foreign-key violations.');
    }
  }

  static Future<void> createV5(DatabaseExecutor db) async {  static Future<void> createV5(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE legacy_test_sessions (
        id TEXT PRIMARY KEY NOT NULL,
        router_profile_id TEXT NOT NULL,
        router_name_snapshot TEXT NOT NULL,
        generation_batch_id TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN (
          'queued', 'running', 'paused', 'waiting_wifi',
          'completed', 'partial', 'failed', 'cancelled', 'indeterminate'
        )),
        requested_count INTEGER NOT NULL CHECK (requested_count > 0),
        completed_count INTEGER NOT NULL DEFAULT 0 CHECK (completed_count >= 0),
        success_count INTEGER NOT NULL DEFAULT 0 CHECK (success_count >= 0),
        failure_count INTEGER NOT NULL DEFAULT 0 CHECK (failure_count >= 0),
        technical_count INTEGER NOT NULL DEFAULT 0 CHECK (technical_count >= 0),
        message TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        started_at INTEGER,
        finished_at INTEGER,
        FOREIGN KEY (router_profile_id) REFERENCES router_profiles(id)
          ON UPDATE CASCADE ON DELETE RESTRICT,
        FOREIGN KEY (generation_batch_id) REFERENCES voucher_generation_batches(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE legacy_test_results (
        id TEXT PRIMARY KEY NOT NULL,
        session_id TEXT NOT NULL,
        draft_id TEXT NOT NULL,
        state TEXT NOT NULL,
        category TEXT NOT NULL CHECK (category IN (
          'SUCCESS', 'FAILURE', 'TIMEOUT', 'NETWORK_ERROR', 'ENGINE_ERROR'
        )),
        sub_reason TEXT NOT NULL,
        message TEXT NOT NULL DEFAULT '',
        duration_ms INTEGER NOT NULL DEFAULT 0 CHECK (duration_ms >= 0),
        success_reason TEXT,
        tested_at INTEGER NOT NULL,
        UNIQUE (session_id, draft_id),
        FOREIGN KEY (session_id) REFERENCES legacy_test_sessions(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY (draft_id) REFERENCES voucher_drafts(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_legacy_test_sessions_router_created '
      'ON legacy_test_sessions(router_profile_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_legacy_test_sessions_batch '
      'ON legacy_test_sessions(generation_batch_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_legacy_test_results_session '
      'ON legacy_test_results(session_id, tested_at ASC)',
    );

    // Bring only untouched V4 placeholders in line with the documented
    // legacy generic form. Any user-customized field remains unchanged.
    await db.execute('''
      UPDATE router_profiles
      SET submit_selector = 'input[type=submit]',
          logout_selector = 'a[href*=logout]',
          success_indicator = 'logout',
          failure_indicator = 'error'
      WHERE submit_selector = 'button[type=submit]'
        AND logout_selector = ''
        AND success_indicator = ''
        AND failure_indicator = ''
    ''');
  }

}
