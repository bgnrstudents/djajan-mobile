import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/product.dart';
import '../models/umkm.dart';
import 'api_service.dart';
import 'cart_service.dart';
import 'connectivity_service.dart';
import 'local_database_service.dart';

enum ProductSortOrder { newest, priceAscending, priceDescending }

String productSortLabel(ProductSortOrder order) => switch (order) {
  ProductSortOrder.newest => 'Terbaru',
  ProductSortOrder.priceAscending => 'Harga terendah',
  ProductSortOrder.priceDescending => 'Harga tertinggi',
};

List<Product> sortProducts(
  Iterable<Product> products,
  ProductSortOrder order,
) {
  final sorted = products.toList();
  switch (order) {
    case ProductSortOrder.newest:
      break;
    case ProductSortOrder.priceAscending:
      sorted.sort((a, b) => a.price.compareTo(b.price));
      break;
    case ProductSortOrder.priceDescending:
      sorted.sort((a, b) => b.price.compareTo(a.price));
      break;
  }
  return sorted;
}

class CatalogService extends ChangeNotifier {
  List<Product> products = const [];
  List<Umkm> umkms = const [];
  List<String> categories = const ['Semua'];
  bool isLoading = false;
  String? errorMessage;

  /// True when the displayed data came from local cache (not live API).
  bool isFromCache = false;

  Future<void> load({String query = '', String category = ''}) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      await _fetchCatalog(query: query, category: category);
      isFromCache = false;

      // Persist public catalog snapshot (only for unfiltered loads).
      if (query.isEmpty && category.isEmpty) {
        _saveCatalogToCache();
      }
    } on ApiException catch (error) {
      if (error.code == 'network_error' && products.isEmpty) {
        // First load failed — try SQLite cache.
        final loaded = await _loadCatalogFromCache();
        if (!loaded) {
          errorMessage = error.pesan;
        }
      } else {
        errorMessage = error.pesan;
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Memperbarui data katalog dari server secara senyap tanpa menimpa cache
  /// jika request gagal (dipakai saat berpindah mode / membuka checkout).
  Future<void> refreshSilently({String query = '', String category = ''}) async {
    try {
      await _fetchCatalog(query: query, category: category);
      isFromCache = false;
      if (query.isEmpty && category.isEmpty) {
        _saveCatalogToCache();
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _fetchCatalog({String query = '', String category = ''}) async {
    final response = await ApiService.get(
      'katalog',
      query: {
        if (query.trim().isNotEmpty) 'cari': query.trim(),
        if (category.isNotEmpty && category != 'Semua') 'kategori': category,
      },
    ) as Map<String, dynamic>;

    final rawProducts = response['produk'];
    final rawUmkms = response['umkm'];
    final rawCategories = response['kategori'];

    products = rawProducts is List
        ? rawProducts
              .whereType<Map>()
              .map(
                (item) => Product.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : const [];
    umkms = rawUmkms is List
        ? rawUmkms
              .whereType<Map>()
              .map((item) => Umkm.fromJson(Map<String, dynamic>.from(item)))
              .toList()
        : const [];
    CartService().syncWithCatalog(products, umkms: umkms);
    categories = [
      'Semua',
      if (rawCategories is List)
        ...rawCategories.map((item) => item.toString()),
    ];
  }

  // ─── SQLite cache helpers ──────────────────────────────────────────

  void _saveCatalogToCache() {
    final payload = jsonEncode({
      'produk': products.map((p) => p.toJson()).toList(),
      'umkm': umkms.map((u) => u.toJson()).toList(),
      'kategori': categories.where((c) => c != 'Semua').toList(),
    });
    LocalDatabaseService().cacheSet(LocalDatabaseService.cacheKeyCatalog, payload);
  }

  Future<bool> _loadCatalogFromCache() async {
    final raw = await LocalDatabaseService()
        .cacheGet(LocalDatabaseService.cacheKeyCatalog);
    if (raw == null) return false;

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final rawProducts = data['produk'];
      final rawUmkms = data['umkm'];
      final rawCategories = data['kategori'];

      products = rawProducts is List
          ? rawProducts
                .whereType<Map>()
                .map((item) => Product.fromJson(Map<String, dynamic>.from(item)))
                .toList()
          : const [];
      umkms = rawUmkms is List
          ? rawUmkms
                .whereType<Map>()
                .map((item) => Umkm.fromJson(Map<String, dynamic>.from(item)))
                .toList()
          : const [];
      CartService().syncWithCatalog(products, umkms: umkms);
      categories = [
        'Semua',
        if (rawCategories is List)
          ...rawCategories.map((item) => item.toString()),
      ];
      isFromCache = true;
      ConnectivityService().markOffline();
      return products.isNotEmpty || umkms.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  List<Product> productsOf(String umkmId) =>
      products.where((product) => product.umkmId == umkmId).toList();

  Umkm? umkmById(String id) {
    for (final umkm in umkms) {
      if (umkm.id == id) return umkm;
    }
    return null;
  }
}
