import 'dart:convert';

import 'package:djajan_mobile/services/api_service.dart';
import 'package:djajan_mobile/services/auth_service.dart';
import 'package:djajan_mobile/services/local_database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ApiService.setToken(null);
    LocalDatabaseService().setDatabasePathForTesting(inMemoryDatabasePath);
    await LocalDatabaseService().clearAll();
  });

  tearDown(() async {
    ApiService.setToken(null);
    ApiService.onUnauthorized = null;
    ApiService.clientForTesting = http.Client();
    await LocalDatabaseService().closeForTesting();
    LocalDatabaseService().setDatabasePathForTesting(null);
  });

  test('registerStep saves new user and register log to SQLite', () async {
    ApiService.clientForTesting = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'sukses': true,
          'pesan': 'Kode OTP telah dikirim.',
          'data': {
            'requires_otp': true,
            'email': 'budi@example.com',
            'nama': 'Budi Santoso',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final auth = AuthService();
    addTearDown(auth.dispose);

    final result = await auth.registerStep(
      nama: 'Budi Santoso',
      noTelp: '081234567890',
      email: 'budi@example.com',
      password: 'password123',
      passwordConfirmation: 'password123',
    );

    expect(result.requiresOtp, isTrue);

    final users = await LocalDatabaseService().getAllUsers();
    expect(users, hasLength(1));
    expect(users.first['email'], 'budi@example.com');
    expect(users.first['nama'], 'Budi Santoso');
    expect(users.first['no_telp'], '081234567890');
    expect(users.first['role'], 'pelanggan');

    final logs = await LocalDatabaseService().getAuthLogs();
    expect(logs, hasLength(1));
    expect(logs.first['action'], 'register');
    expect(logs.first['email'], 'budi@example.com');
  });

  test(
    'login and logout sync both SharedPreferences and SQLite local_users/auth_logs',
    () async {
      ApiService.clientForTesting = MockClient((request) async {
        if (request.url.path.endsWith('/pelanggan/login')) {
          return http.Response(
            jsonEncode({
              'sukses': true,
              'pesan': 'Login berhasil.',
              'data': {
                'id_pelanggan': 42,
                'nama': 'Siti Aminah',
                'email': 'siti@example.com',
                'no_telp': '085612345678',
                'role': 'pelanggan',
                'token': 'token-sqlite-123',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'sukses': true, 'pesan': 'Logout berhasil.', 'data': null}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final auth = AuthService();
      addTearDown(auth.dispose);

      await auth.login('siti@example.com', 'secret123');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('djajan_auth_token'), 'token-sqlite-123');
      expect(prefs.getString('djajan_auth_role'), 'pelanggan');
      expect(prefs.getString('djajan_auth_email'), 'siti@example.com');
      expect(prefs.getString('djajan_auth_nama'), 'Siti Aminah');

      final activeUser = await LocalDatabaseService().getActiveUser();
      expect(activeUser, isNotNull);
      expect(activeUser!['remote_id'], '42');
      expect(activeUser['email'], 'siti@example.com');
      expect(activeUser['nama'], 'Siti Aminah');
      expect(activeUser['is_active'], 1);

      await auth.logout();

      expect(prefs.getString('djajan_auth_token'), isNull);
      expect(prefs.getString('djajan_auth_role'), isNull);
      expect(prefs.getString('djajan_auth_email'), isNull);
      expect(prefs.getString('djajan_auth_nama'), isNull);
      expect(await LocalDatabaseService().getActiveUser(), isNull);

      final logs = await LocalDatabaseService().getAuthLogs();
      expect(logs.map((e) => e['action']).toList(), ['logout', 'login']);
    },
  );
}
