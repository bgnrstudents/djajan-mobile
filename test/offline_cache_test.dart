import 'dart:convert';

import 'package:djajan_mobile/services/api_service.dart';
import 'package:djajan_mobile/services/auth_service.dart';
import 'package:djajan_mobile/services/catalog_service.dart';
import 'package:djajan_mobile/services/connectivity_service.dart';
import 'package:djajan_mobile/services/local_database_service.dart';
import 'package:djajan_mobile/services/order_service.dart';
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
    ConnectivityService().markOnline();
    OrderService().clear();
    LocalDatabaseService().setDatabasePathForTesting(inMemoryDatabasePath);
    await LocalDatabaseService().clearAll();
  });

  tearDown(() async {
    ApiService.setToken(null);
    ApiService.onUnauthorized = null;
    ApiService.clientForTesting = http.Client();
    ConnectivityService().markOnline();
    OrderService().clear();
    await LocalDatabaseService().closeForTesting();
    LocalDatabaseService().setDatabasePathForTesting(null);
  });

  test('clearPrivateCache removes account caches but preserves public catalog', () async {
    final db = LocalDatabaseService();
    await db.cacheSet(LocalDatabaseService.cacheKeyCatalog, '{"produk":[]}');
    await db.cacheSet(LocalDatabaseService.cacheKeyCategories, '[]');
    await db.cacheSet(LocalDatabaseService.cacheKeySession, '{"token":"abc"}');
    await db.cacheSet(LocalDatabaseService.cacheKeyOrders, '[]');
    await db.cacheSet(LocalDatabaseService.cacheKeyUmkmDashboard, '{}');

    await db.clearPrivateCache();

    expect(await db.cacheGet(LocalDatabaseService.cacheKeyCatalog), '{"produk":[]}');
    expect(await db.cacheGet(LocalDatabaseService.cacheKeyCategories), '[]');
    expect(await db.cacheGet(LocalDatabaseService.cacheKeySession), isNull);
    expect(await db.cacheGet(LocalDatabaseService.cacheKeyOrders), isNull);
    expect(await db.cacheGet(LocalDatabaseService.cacheKeyUmkmDashboard), isNull);
  });

  test('CatalogService caches online response and falls back to SQLite when offline', () async {
    ApiService.clientForTesting = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'sukses': true,
          'pesan': 'OK',
          'data': {
            'produk': [
              {
                'id': '10',
                'name': 'Nasi Pecel',
                'umkm_id': '2',
                'umkm_name': 'Warung Rina',
                'price': 12000,
                'rating': 4.8,
                'category': 'Makanan',
                'order_type': 'Pesan Sekarang',
              },
            ],
            'umkm': [
              {
                'id': '2',
                'name': 'Warung Rina',
                'type': 'Makanan',
                'pickup_location': 'Desa Kreyongan Atas',
              },
            ],
            'kategori': ['Makanan'],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final onlineCatalog = CatalogService();
    addTearDown(onlineCatalog.dispose);
    await onlineCatalog.load();

    expect(onlineCatalog.products, hasLength(1));
    expect(onlineCatalog.umkms, hasLength(1));
    expect(onlineCatalog.isFromCache, isFalse);
    expect(ConnectivityService().isOffline, isFalse);

    // Simulate cold restart while offline.
    ApiService.clientForTesting = MockClient((request) async {
      throw http.ClientException('Network is unreachable');
    });

    final offlineCatalog = CatalogService();
    addTearDown(offlineCatalog.dispose);
    await offlineCatalog.load();

    expect(offlineCatalog.errorMessage, isNull);
    expect(offlineCatalog.isFromCache, isTrue);
    expect(ConnectivityService().isOffline, isTrue);
    expect(offlineCatalog.products, hasLength(1));
    expect(offlineCatalog.products.first.name, 'Nasi Pecel');
    expect(offlineCatalog.umkms.first.name, 'Warung Rina');
  });

  test('AuthService restoreSession falls back offline and logout clears private cache only', () async {
    ApiService.clientForTesting = MockClient((request) async {
      if (request.url.path.endsWith('/pelanggan/login')) {
        return http.Response(
          jsonEncode({
            'sukses': true,
            'pesan': 'Login berhasil.',
            'data': {
              'id_pelanggan': 7,
              'nama': 'Budi',
              'email': 'budi@example.com',
              'no_telp': '08123456789',
              'role': 'pelanggan',
              'token': 'token-offline-test',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({'sukses': true, 'pesan': 'OK', 'data': null}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final auth = AuthService();
    addTearDown(auth.dispose);
    await auth.login('budi@example.com', 'secret123');
    await LocalDatabaseService().cacheSet(
      LocalDatabaseService.cacheKeyCatalog,
      '{"produk":[{"id":"1","name":"Klepon","umkm_name":"Bu Wati","price":5000,"rating":5,"category":"Kue","order_type":"Pesan Sekarang"}],"umkm":[],"kategori":[]}',
    );

    // Simulate offline cold start.
    ApiService.clientForTesting = MockClient((request) async {
      throw http.ClientException('Connection refused');
    });
    final offlineAuth = AuthService();
    addTearDown(offlineAuth.dispose);
    final restored = await offlineAuth.restoreSession();

    expect(restored, isNotNull);
    expect(restored!.data['nama'], 'Budi');
    expect(ConnectivityService().isOffline, isTrue);

    // Logout clears private cache, preserves public catalog.
    await offlineAuth.logout();
    expect(
      await LocalDatabaseService().cacheGet(LocalDatabaseService.cacheKeySession),
      isNull,
    );
    expect(
      await LocalDatabaseService().cacheGet(LocalDatabaseService.cacheKeyCatalog),
      isNotNull,
    );
  });

  test('OrderService loads cached orders when offline', () async {
    ApiService.clientForTesting = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'sukses': true,
          'pesan': 'OK',
          'data': [
            {
              'id_pesanan': 'ORD-99',
              'id_umkm': 2,
              'nama_umkm': 'Warung Rina',
              'status_pesanan': 'diproses',
              'status_pembayaran': 'paid',
              'metode_pembayaran': 'midtrans',
              'metode_pengiriman': 'pickup',
              'nama_pembeli': 'Budi',
              'no_telp': '08123456789',
              'alamat_tujuan': 'Kreyongan',
              'biaya_pengantaran': 0,
              'biaya_layanan': 1000,
              'tanggal_pesan': '2026-11-30T10:00:00',
              'items': [],
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await OrderService().loadFromApi();
    expect(OrderService().orders, hasLength(1));
    expect(OrderService().isFromCache, isFalse);

    OrderService().clear();
    ApiService.clientForTesting = MockClient((request) async {
      throw http.ClientException('Offline');
    });

    await OrderService().loadFromApi();
    expect(OrderService().isFromCache, isTrue);
    expect(OrderService().orders, hasLength(1));
    expect(OrderService().orders.first.id, 'ORD-99');
  });
}
