import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../models/category.dart';
import 'api_service.dart';
import 'connectivity_service.dart';
import 'local_database_service.dart';

class CategoryService extends ChangeNotifier {
  final List<Category> _categories = [];
  bool _loading = false;
  String? _errorMessage;
  bool _isFromCache = false;

  List<Category> get categories => List.unmodifiable(_categories);
  bool get loading => _loading;
  String? get errorMessage => _errorMessage;
  bool get isEmpty => !_loading && _errorMessage == null && _categories.isEmpty;
  bool get isFromCache => _isFromCache;

  Future<void> load() async {
    _loading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = await ApiService.get('kategori');
      final items = data is List ? data : const [];
      _categories
        ..clear()
        ..addAll(
          items
              .whereType<Map<String, dynamic>>()
              .map(Category.fromJson)
              .where((category) => category.active),
        );
      _isFromCache = false;

      // Cache for offline use.
      _saveCategoriesCache();
    } on ApiException catch (error) {
      if (error.code == 'network_error' && _categories.isEmpty) {
        final loaded = await _loadCategoriesCache();
        if (!loaded) {
          _errorMessage = error.pesan;
        }
      } else {
        _errorMessage = error.pesan;
      }
    } finally {
      _loading = false; 
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // ─── SQLite cache helpers ──────────────────────────────────────────

  void _saveCategoriesCache() {
    final payload = jsonEncode(
      _categories.map((c) => {
        'id_kategori': c.id,
        'nama': c.name,
        'slug': c.slug,
        'aktif': c.active,
      }).toList(),
    );
    LocalDatabaseService()
        .cacheSet(LocalDatabaseService.cacheKeyCategories, payload);
  }

  Future<bool> _loadCategoriesCache() async {
    final raw = await LocalDatabaseService()
        .cacheGet(LocalDatabaseService.cacheKeyCategories);
    if (raw == null) return false;

    try {
      final items = jsonDecode(raw) as List;
      _categories
        ..clear()
        ..addAll(
          items
              .whereType<Map<String, dynamic>>()
              .map(Category.fromJson)
              .where((c) => c.active),
        );
      _isFromCache = true;
      ConnectivityService().markOffline();
      return _categories.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
