import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite database helper for storing authenticated user profiles
/// and authentication activity logs alongside SharedPreferences session state.
class LocalDatabaseService {
  static final LocalDatabaseService _instance =
      LocalDatabaseService._internal();
  factory LocalDatabaseService() => _instance;
  LocalDatabaseService._internal();

  static const String _dbName = 'djajan_local.db';
  static const int _dbVersion = 2;
  static const String tableUsers = 'local_users';
  static const String tableAuthLogs = 'auth_logs';
  static const String tableCache = 'cache_entries';

  Database? _database;
  String? _dbPathOverrideForTesting;

  @visibleForTesting
  void setDatabasePathForTesting(String? path) {
    _dbPathOverrideForTesting = path;
  }

  Future<Database?> _getDatabase() async {
    if (kIsWeb) return null;
    if (_database != null && _database!.isOpen) return _database;

    final String dbPath;
    if (_dbPathOverrideForTesting != null) {
      dbPath = _dbPathOverrideForTesting!;
    } else {
      final databasesPath = await getDatabasesPath();
      dbPath = p.join(databasesPath, _dbName);
    }

    _database = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await _createAllTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS $tableCache (
              cache_key TEXT PRIMARY KEY,
              payload TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
        }
      },
    );
    return _database;
  }

  static Future<void> _createAllTables(Database db) async {
    await db.execute('''
      CREATE TABLE $tableUsers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        remote_id TEXT,
        nama TEXT NOT NULL,
        email TEXT NOT NULL,
        no_telp TEXT,
        role TEXT NOT NULL,
        token TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        last_login_at TEXT,
        UNIQUE(email, role)
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableAuthLogs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        email TEXT NOT NULL,
        nama TEXT,
        role TEXT NOT NULL,
        action TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'success',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableCache (
        cache_key TEXT PRIMARY KEY,
        payload TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<T> _withDb<T>(
    Future<T> Function(Database db) action, {
    required T fallback,
  }) async {
    try {
      final db = await _getDatabase();
      if (db == null) return fallback;
      return await action(db);
    } on MissingPluginException {
      // Widget tests without sqflite_common_ffi initialized should not fail.
      return fallback;
    } catch (error) {
      debugPrint('LocalDatabaseService error: $error');
      return fallback;
    }
  }

  Future<void> saveRegisteredUser({
    required String nama,
    required String email,
    required String noTelp,
    String role = 'pelanggan',
    String? remoteId,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) return;

    final now = DateTime.now().toIso8601String();
    await _withDb<void>((db) async {
      await db.insert(
        tableUsers,
        {
          'remote_id': remoteId,
          'nama': nama.trim(),
          'email': normalizedEmail,
          'no_telp': noTelp.trim(),
          'role': role,
          'is_active': 0,
          'created_at': now,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await db.insert(tableAuthLogs, {
        'email': normalizedEmail,
        'nama': nama.trim(),
        'role': role,
        'action': 'register',
        'status': 'success',
        'created_at': now,
      });
    }, fallback: null);
  }

  Future<void> saveLoginSession(
    Map<String, dynamic> sessionData, {
    String action = 'login',
    bool logActivity = true,
  }) async {
    final role = sessionData['role']?.toString() == 'umkm'
        ? 'umkm'
        : 'pelanggan';
    final email = (sessionData['email'] ?? '').toString().trim().toLowerCase();
    final nama =
        (sessionData['nama'] ??
                sessionData['nama_pemilik'] ??
                sessionData['nama_umkm'] ??
                '')
            .toString()
            .trim();
    final noTelp = (sessionData['no_telp'] ?? sessionData['no_wa'] ?? '')
        .toString()
        .trim();
    final remoteId =
        (sessionData['id_pelanggan'] ??
                sessionData['id_umkm'] ??
                sessionData['id_user'] ??
                sessionData['id'] ??
                '')
            .toString()
            .trim();
    final token = sessionData['token']?.toString();

    final effectiveEmail = email.isNotEmpty
        ? email
        : (remoteId.isNotEmpty ? '$role-$remoteId@local' : '$role@local');
    final now = DateTime.now().toIso8601String();

    await _withDb<void>((db) async {
      await db.update(tableUsers, {'is_active': 0});

      final existing = await db.query(
        tableUsers,
        where: 'email = ? AND role = ?',
        whereArgs: [effectiveEmail, role],
        limit: 1,
      );

      if (existing.isEmpty) {
        await db.insert(tableUsers, {
          'remote_id': remoteId.isEmpty ? null : remoteId,
          'nama': nama.isEmpty ? effectiveEmail : nama,
          'email': effectiveEmail,
          'no_telp': noTelp.isEmpty ? null : noTelp,
          'role': role,
          'token': token,
          'is_active': 1,
          'created_at': now,
          'updated_at': now,
          'last_login_at': now,
        });
      } else {
        await db.update(
          tableUsers,
          {
            if (remoteId.isNotEmpty) 'remote_id': remoteId,
            if (nama.isNotEmpty) 'nama': nama,
            if (noTelp.isNotEmpty) 'no_telp': noTelp,
            if (token != null && token.isNotEmpty) 'token': token,
            'is_active': 1,
            'updated_at': now,
            'last_login_at': now,
          },
          where: 'id = ?',
          whereArgs: [existing.first['id']],
        );
      }

      if (logActivity) {
        await db.insert(tableAuthLogs, {
          'email': effectiveEmail,
          'nama': nama.isEmpty ? null : nama,
          'role': role,
          'action': action,
          'status': 'success',
          'created_at': now,
        });
      }
    }, fallback: null);
  }

  Future<void> logLogout({String? email, String? role}) async {
    final now = DateTime.now().toIso8601String();
    await _withDb<void>((db) async {
      final active = await db.query(
        tableUsers,
        where: 'is_active = 1',
        limit: 1,
      );

      await db.update(tableUsers, {'is_active': 0, 'token': null});

      final resolvedEmail = (email != null && email.trim().isNotEmpty)
          ? email.trim().toLowerCase()
          : (active.isNotEmpty
                ? active.first['email']?.toString() ?? ''
                : '');
      final resolvedRole = (role != null && role.trim().isNotEmpty)
          ? role.trim()
          : (active.isNotEmpty
                ? active.first['role']?.toString() ?? 'pelanggan'
                : 'pelanggan');
      final resolvedNama = active.isNotEmpty
          ? active.first['nama']?.toString()
          : null;

      if (resolvedEmail.isNotEmpty) {
        await db.insert(tableAuthLogs, {
          'email': resolvedEmail,
          'nama': resolvedNama,
          'role': resolvedRole,
          'action': 'logout',
          'status': 'success',
          'created_at': now,
        });
      }
    }, fallback: null);
  }

  Future<Map<String, dynamic>?> getActiveUser() async {
    return _withDb<Map<String, dynamic>?>(
      (db) async {
        final rows = await db.query(
          tableUsers,
          where: 'is_active = 1',
          limit: 1,
        );
        return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
      },
      fallback: null,
    );
  }

  Future<List<Map<String, dynamic>>> getAllUsers() async {
    return _withDb<List<Map<String, dynamic>>>(
      (db) async {
        final rows = await db.query(tableUsers, orderBy: 'updated_at DESC');
        return rows.map((row) => Map<String, dynamic>.from(row)).toList();
      },
      fallback: const [],
    );
  }

  Future<List<Map<String, dynamic>>> getAuthLogs({int limit = 20}) async {
    return _withDb<List<Map<String, dynamic>>>(
      (db) async {
        final rows = await db.query(
          tableAuthLogs,
          orderBy: 'id DESC',
          limit: limit,
        );
        return rows.map((row) => Map<String, dynamic>.from(row)).toList();
      },
      fallback: const [],
    );
  }

  Future<void> clearAll() async {
    await _withDb<void>((db) async {
      await db.delete(tableAuthLogs);
      await db.delete(tableUsers);
      await db.delete(tableCache);
    }, fallback: null);
  }

  // ─── Cache API ───────────────────────────────────────────────────────

  /// Cache key constants — public so services can reference them.
  static const cacheKeyCatalog = 'catalog_public';
  static const cacheKeyCategories = 'categories_public';
  static const cacheKeySession = 'session_profile';
  static const cacheKeyOrders = 'orders_customer';
  static const cacheKeyUmkmDashboard = 'umkm_dashboard';

  /// Private cache keys that must be wiped on logout.
  static const _privateCacheKeys = [
    cacheKeySession,
    cacheKeyOrders,
    cacheKeyUmkmDashboard,
  ];

  /// Store a JSON-serialisable payload under [key].
  Future<void> cacheSet(String key, String jsonPayload) async {
    final now = DateTime.now().toIso8601String();
    await _withDb<void>((db) async {
      await db.insert(
        tableCache,
        {'cache_key': key, 'payload': jsonPayload, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }, fallback: null);
  }

  /// Read previously cached payload (or null if absent / not on native).
  Future<String?> cacheGet(String key) async {
    return _withDb<String?>(
      (db) async {
        final rows = await db.query(
          tableCache,
          columns: ['payload'],
          where: 'cache_key = ?',
          whereArgs: [key],
          limit: 1,
        );
        return rows.isEmpty ? null : rows.first['payload'] as String?;
      },
      fallback: null,
    );
  }

  /// When was this cache entry last written?
  Future<DateTime?> cacheUpdatedAt(String key) async {
    return _withDb<DateTime?>(
      (db) async {
        final rows = await db.query(
          tableCache,
          columns: ['updated_at'],
          where: 'cache_key = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (rows.isEmpty) return null;
        return DateTime.tryParse(rows.first['updated_at'] as String? ?? '');
      },
      fallback: null,
    );
  }

  /// Delete a single cache entry.
  Future<void> cacheDelete(String key) async {
    await _withDb<void>((db) async {
      await db.delete(tableCache, where: 'cache_key = ?', whereArgs: [key]);
    }, fallback: null);
  }

  /// Wipe private (account-specific) cache but keep public catalog data.
  Future<void> clearPrivateCache() async {
    await _withDb<void>((db) async {
      for (final key in _privateCacheKeys) {
        await db.delete(tableCache, where: 'cache_key = ?', whereArgs: [key]);
      }
    }, fallback: null);
  }

  @visibleForTesting
  Future<void> closeForTesting() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = null;
  }
}
