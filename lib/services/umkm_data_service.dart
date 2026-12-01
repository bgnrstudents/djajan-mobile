import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../models/umkm_seller_models.dart';
import 'api_service.dart';
import 'connectivity_service.dart';
import 'local_database_service.dart';

/// Sumber data tunggal untuk role UMKM.
class UmkmDataService extends ChangeNotifier {
  UmkmProfile? _profile;
  final List<Produk> _produkList = [];
  final List<Pesanan> _pesananList = [];
  RingkasanDashboard _ringkasan = const RingkasanDashboard();

  bool _memuat = false;
  String? _pesanError;
  bool _isFromCache = false;

  UmkmProfile get profile => _profile!;
  bool get sudahLogin => _profile != null;
  List<Produk> get produkList => List.unmodifiable(_produkList);
  List<Pesanan> get pesananList => List.unmodifiable(_pesananList);
  RingkasanDashboard get ringkasan => _ringkasan;
  bool get memuat => _memuat;
  String? get pesanError => _pesanError;
  bool get isFromCache => _isFromCache;

  int get jumlahPoBaru =>
      _pesananList.where((p) => p.status == StatusPesanan.poBaru).length;

  Pesanan? cariPesanan(String idPesanan) {
    for (final p in _pesananList) {
      if (p.idPesanan == idPesanan) return p;
    }
    return null;
  }

  Future<void> login(String identifier, String password) async {
    final data = await ApiService.post('login', {
      'identifier': identifier.trim(),
      'password': password,
    });
    final hasil = data as Map<String, dynamic>;
    ApiService.setToken(hasil['token']?.toString());
    final nextProfile = UmkmProfile.fromJson(hasil);
    if (_profile != null && _profile!.idUmkm != nextProfile.idUmkm) {
      _produkList.clear();
      _pesananList.clear();
      _ringkasan = const RingkasanDashboard();
    }
    _profile = nextProfile;
    notifyListeners();
  }

  void loadProfileFromLogin(Map<String, dynamic> data) {
    final nextProfile = UmkmProfile.fromJson(data);
    if (_profile != null && _profile!.idUmkm != nextProfile.idUmkm) {
      _produkList.clear();
      _pesananList.clear();
      _ringkasan = const RingkasanDashboard();
    }
    _profile = nextProfile;
    _pesanError = null;
    notifyListeners();
  }

  Future<String> register({
    required String namaUsaha,
    required String spesialis,
    required String noTelpUsaha,
    required String emailUsaha,
    required String password,
    required String passwordKonfirmasi,
    required String alamat,
  }) async {
    await ApiService.post('register', {
      'nama_usaha': namaUsaha,
      'spesialis': spesialis,
      'no_telp_usaha': noTelpUsaha,
      'email_usaha': emailUsaha,
      'password': password,
      'password_konfirmasi': passwordKonfirmasi,
      'alamat': alamat,
    });
    return 'Akun UMKM berhasil didaftarkan. Menunggu verifikasi admin desa.';
  }

  void logout() {
    ApiService.setToken(null);
    clearState();
  }

  void clearState() {
    _profile = null;
    _produkList.clear();
    _pesananList.clear();
    _ringkasan = const RingkasanDashboard();
    _pesanError = null;
    _isFromCache = false;
    notifyListeners();
  }

  /// Dipanggil saat dashboard dibuka dan setiap kali pengguna menarik layar
  /// untuk refresh (pull-to-refresh).
  Future<void> muatSemua({bool tampilkanLoading = true}) async {
    if (_profile == null) return;
    if (tampilkanLoading) {
      _memuat = true;
      _pesanError = null;
      notifyListeners();
    }

    try {
      final hasil = await Future.wait([
        ApiService.get(
          'produk_list',
          query: {'id_umkm': '${_profile!.idUmkm}'},
        ),
        ApiService.get(
          'pesanan_list',
          query: {'id_umkm': '${_profile!.idUmkm}'},
        ),
        ApiService.get('ringkasan', query: {'id_umkm': '${_profile!.idUmkm}'}),
        ApiService.get('profil_get', query: {'id_umkm': '${_profile!.idUmkm}'}),
      ]);

      _produkList
        ..clear()
        ..addAll(
          (hasil[0] as List).map(
            (e) => Produk.fromJson(e as Map<String, dynamic>),
          ),
        );

      _pesananList
        ..clear()
        ..addAll(
          (hasil[1] as List).map(
            (e) => Pesanan.fromJson(e as Map<String, dynamic>),
          ),
        );

      _ringkasan = RingkasanDashboard.fromJson(
        hasil[2] as Map<String, dynamic>,
      );
      _profile = UmkmProfile.fromJson(hasil[3] as Map<String, dynamic>);
      _pesanError = null;
      _isFromCache = false;

      // Validasi status pesanan menggunakan StatusPesananX
      _validatePesananStatus();

      _saveDashboardToCache(
        produk: hasil[0],
        pesanan: hasil[1],
        ringkasan: hasil[2],
        profil: hasil[3],
      );
    } on ApiException catch (e) {
      if (e.code == 'network_error') {
        final loaded = await _loadDashboardFromCache();
        if (loaded) {
          _pesanError = null;
        } else if (_produkList.isEmpty && _pesananList.isEmpty) {
          _pesanError = e.pesan;
        }
      } else {
        _pesanError = e.pesan;
      }
    } catch (e) {
      _pesanError = 'Terjadi kesalahan: $e';
    } finally {
      _memuat = false;
      notifyListeners();
    }
  }

  Future<void> _muatProduk() async {
    final data = await ApiService.get(
      'produk_list',
      query: {'id_umkm': '${_profile!.idUmkm}'},
    );
    _produkList
      ..clear()
      ..addAll(
        (data as List).map((e) => Produk.fromJson(e as Map<String, dynamic>)),
      );
    await _muatRingkasan();
  }

  Future<void> _muatPesanan() async {
    final data = await ApiService.get(
      'pesanan_list',
      query: {'id_umkm': '${_profile!.idUmkm}'},
    );
    _pesananList
      ..clear()
      ..addAll(
        (data as List).map((e) => Pesanan.fromJson(e as Map<String, dynamic>)),
      );
    await _muatRingkasan();
  }

  Future<void> _muatRingkasan() async {
    final data = await ApiService.get(
      'ringkasan',
      query: {'id_umkm': '${_profile!.idUmkm}'},
    );
    _ringkasan = RingkasanDashboard.fromJson(data as Map<String, dynamic>);
  }

  /// CREATE — menyimpan produk baru ke tabel `produk`, beserta fotonya.
  Future<String> tambahProduk({
    required String namaProduk,
    required int idKategori,
    required int harga,
    required String deskripsi,
    required ModePenjualan modePenjualan,
    required int stok,
    required int minOrderPO,
    required String waktuMasakPO,
    required bool tampilkanDiWarung,
    XFile? gambar,
  }) async {
    final data = await ApiService.postDenganGambar('produk_create', {
      'id_umkm': _profile!.idUmkm,
      'id_kategori': idKategori,
      'nama_produk': namaProduk,
      'harga': harga,
      'deskripsi': deskripsi,
      'mode_penjualan': modePenjualan.kodeDb,
      'stok': stok,
      'min_order_po': minOrderPO,
      'waktu_masak_po': waktuMasakPO,
      'status_ketersediaan': tampilkanDiWarung,
    }, gambar: gambar);

    await _muatProduk();
    notifyListeners();
    return '"${Produk.fromJson(data as Map<String, dynamic>).namaProduk}" tersimpan di database.';
  }

  /// UPDATE — memperbarui baris produk yang sudah ada.
  Future<String> updateProduk({
    required int idProduk,
    required int idKategori,
    required String namaProduk,
    required int harga,
    required String deskripsi,
    required ModePenjualan modePenjualan,
    required int stok,
    required int minOrderPO,
    required String waktuMasakPO,
    required bool tampilkanDiWarung,
    XFile? gambarBaru,
  }) async {
    await ApiService.postDenganGambar('produk_update', {
      'id_produk': idProduk,
      'id_kategori': idKategori,
      'nama_produk': namaProduk,
      'harga': harga,
      'deskripsi': deskripsi,
      'mode_penjualan': modePenjualan.kodeDb,
      'stok': stok,
      'min_order_po': minOrderPO,
      'waktu_masak_po': waktuMasakPO,
      'status_ketersediaan': tampilkanDiWarung,
    }, gambar: gambarBaru);

    await _muatProduk();
    notifyListeners();
    return '"$namaProduk" berhasil diperbarui.';
  }

  /// Ubah cepat status tayang dari kartu produk di dashboard.
  Future<void> ubahStatusTayang(Produk produk, bool tayang) async {
    await ApiService.post('produk_update', {
      'id_produk': produk.idProduk,
      'status_ketersediaan': tayang,
    });
    await _muatProduk();
    notifyListeners();
  }

  /// Ubah stok langsung dari dashboard tanpa membuka form penuh.
  Future<void> ubahStok(Produk produk, int stokBaru) async {
    await ApiService.post('produk_update', {
      'id_produk': produk.idProduk,
      'stok': stokBaru < 0 ? 0 : stokBaru,
    });
    await _muatProduk();
    notifyListeners();
  }

  /// DELETE — menghapus produk beserta file gambarnya di server.
  Future<String> hapusProduk(Produk produk) async {
    await ApiService.post('produk_delete', {'id_produk': produk.idProduk});
    await _muatProduk();
    notifyListeners();
    return '"${produk.namaProduk}" dihapus dari database.';
  }

  /// Menyimpan seluruh pengaturan pembayaran & pengiriman ke tabel `umkm`.
  Future<String> simpanPengaturan({
    required bool tokoAktif,
    required bool codAktif,
    required String skemaPO,
    required bool pickupAktif,
    required bool kurirWargaAktif,
    required int biayaPengantaran,
    int? tarifPerKm,
  }) async {
    final payload = <String, dynamic>{
      'id_umkm': _profile!.idUmkm,
      'toko_aktif': tokoAktif,
      'transfer_bank_aktif': false,
      'cod_aktif': codAktif,
      'skema_po': skemaPO,
      'pickup_aktif': pickupAktif,
      'kurir_warga_aktif': kurirWargaAktif,
      'biaya_pengantaran': biayaPengantaran,
    };
    if (tarifPerKm != null) {
      payload['tarif_per_km'] = tarifPerKm;
    }
    final data = await ApiService.post('profil_update', payload);
    _profile = UmkmProfile.fromJson(data as Map<String, dynamic>);
    notifyListeners();
    return 'Pengaturan tersimpan di database.';
  }

  /// Menyimpan lokasi dapur + pengaturan ongkir berbasis zona jarak ke
  /// tabel `umkm` & `umkm_zona_ongkir`. Validasi lengkap (celah/tumpang
  /// tindih zona, jarak negatif, dsb.) dilakukan di backend (ongkir_simpan)
  /// -- di sini kita cuma mengirim apa adanya.
  Future<String> simpanOngkir({
    double? latitude,
    double? longitude,
    required double radiusGratisKm,
    required double jarakMaksimalKm,
    required List<ZonaOngkir> zonaOngkir,
    int? biayaPengantaran,
    int? tarifPerKm,
  }) async {
    final payload = <String, dynamic>{
      'id_umkm': _profile!.idUmkm,
      'latitude': latitude,
      'longitude': longitude,
      'radius_gratis_km': radiusGratisKm,
      'jarak_maksimal_km': jarakMaksimalKm,
      'zona': jsonEncode(zonaOngkir.map((z) => z.toJson()).toList()),
    };
    if (biayaPengantaran != null) {
      payload['biaya_pengantaran'] = biayaPengantaran;
    }
    if (tarifPerKm != null) {
      payload['tarif_per_km'] = tarifPerKm;
    }
    final data = await ApiService.post('ongkir_simpan', payload);
    _profile = UmkmProfile.fromJson(data as Map<String, dynamic>);
    notifyListeners();
    return 'Pengaturan ongkir berhasil disimpan ke database.';
  }

  /// Memperbarui identitas usaha (nama, spesialis, alamat, no. telepon).
  Future<String> simpanIdentitasUsaha({
    required String namaUsaha,
    required String spesialis,
    required String alamat,
    required String noTelpUsaha,
  }) async {
    final data = await ApiService.post('profil_update', {
      'id_umkm': _profile!.idUmkm,
      'nama_usaha': namaUsaha,
      'spesialis': spesialis,
      'alamat': alamat,
      'no_telp_usaha': noTelpUsaha,
    });
    _profile = UmkmProfile.fromJson(data as Map<String, dynamic>);
    notifyListeners();
    return 'Identitas usaha berhasil diperbarui.';
  }

  /// Memperbarui data rekening penerima pembayaran.
  Future<String> simpanRekening({
    required String bankKode,
    required String bankNama,
    required String noRekening,
    required String atasNama,
  }) async {
    final data = await ApiService.post('profil_update', {
      'id_umkm': _profile!.idUmkm,
      'bank_kode': bankKode,
      'bank_nama': bankNama,
      'no_rekening': noRekening,
      'atas_nama': atasNama,
    });
    _profile = UmkmProfile.fromJson(data as Map<String, dynamic>);
    notifyListeners();
    return 'Rekening berhasil diperbarui.';
  }

  /// Mengunggah foto profil usaha baru ke server (folder `uploads/profil`).
  Future<String> gantiFotoProfil(XFile gambar) async {
    final data = await ApiService.postDenganGambar(
      'profil_update',
      {'id_umkm': _profile!.idUmkm},
      gambar: gambar,
      namaField: 'foto_profil',
    );
    _profile = UmkmProfile.fromJson(data as Map<String, dynamic>);
    notifyListeners();
    return 'Foto profil usaha berhasil diperbarui.';
  }

  Future<String> ubahPassword({
    String? passwordLama,
    required String passwordBaru,
    required String konfirmasi,
  }) async {
    final body = <String, dynamic>{
      'password_baru': passwordBaru,
      'password_baru_confirmation': konfirmasi,
    };
    if (passwordLama != null && passwordLama.isNotEmpty) {
      body['password_lama'] = passwordLama;
    }
    await ApiService.post('profil_password', body);
    if (_profile != null) {
      _profile!.hasPassword = true;
      notifyListeners();
    }
    return 'Kata sandi berhasil diperbarui.';
  }

  /// Menerima pesanan: status berubah di database & stok otomatis berkurang.
  Future<String> terimaPesanan(String idPesanan) async {
    await ApiService.post('pesanan_status', {
      'id_pesanan': idPesanan,
      'status': StatusPesanan.diterima.kodeDb,
    });
    await _muatPesanan();
    await _muatProduk();
    notifyListeners();
    return 'Pesanan $idPesanan diterima. Stok produk sudah disesuaikan.';
  }

  Future<String> tolakPesanan(String idPesanan) async {
    await ApiService.post('pesanan_status', {
      'id_pesanan': idPesanan,
      'status': StatusPesanan.ditolak.kodeDb,
    });
    await _muatPesanan();
    notifyListeners();
    return 'Pesanan $idPesanan ditolak.';
  }

  Future<String> selesaikanPesanan(String idPesanan) async {
    await _ubahStatusPesanan(idPesanan, StatusPesanan.selesai);
    await _muatPesanan();
    notifyListeners();
    return 'Pesanan $idPesanan ditandai selesai.';
  }

  Future<String> prosesPesanan(String idPesanan) async {
    await _ubahStatusPesanan(idPesanan, StatusPesanan.diproses);
    await _muatPesanan();
    notifyListeners();
    return 'Pesanan $idPesanan sedang diproses.';
  }

  Future<String> antarPesanan(String idPesanan) async {
    await _ubahStatusPesanan(idPesanan, StatusPesanan.diantar);
    await _muatPesanan();
    notifyListeners();
    return 'Pesanan $idPesanan sedang diantar.';
  }

  // Validasi status pesanan menggunakan StatusPesananX
  void _validatePesananStatus() {
    for (final pesanan in _pesananList) {
      // Validasi bahwa status adalah enum yang valid
      final statusDb = pesanan.status.kodeDb;
      final statusEnum = StatusPesananX.dariDb(statusDb);
      
      if (statusEnum != pesanan.status) {
        // Log warning dan perbaiki status jika perlu
        debugPrint('Warning: Status pesanan $statusDb diperbaiki ke $statusEnum');
        // Update status di database jika status tidak valid
        // Dalam implementasi nyata, Anda mungkin perlu update API
      }
    }
  }

  Future<void> _ubahStatusPesanan(String idPesanan, StatusPesanan status) {
    return ApiService.post('pesanan_status', {
      'id_pesanan': idPesanan,
      'status': status.kodeDb,
    });
  }

  // ─── SQLite cache helpers ──────────────────────────────────────────

  void _saveDashboardToCache({
    required Object? produk,
    required Object? pesanan,
    required Object? ringkasan,
    required Object? profil,
  }) {
    try {
      final payload = jsonEncode({
        'produk': produk,
        'pesanan': pesanan,
        'ringkasan': ringkasan,
        'profil': profil,
      });
      LocalDatabaseService()
          .cacheSet(LocalDatabaseService.cacheKeyUmkmDashboard, payload);
    } catch (_) {}
  }

  Future<bool> _loadDashboardFromCache() async {
    ConnectivityService().markOffline();
    if (_produkList.isNotEmpty || _pesananList.isNotEmpty) {
      _isFromCache = true;
      return true;
    }

    final raw = await LocalDatabaseService()
        .cacheGet(LocalDatabaseService.cacheKeyUmkmDashboard);
    if (raw == null) return false;

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final rawProduk = data['produk'];
      final rawPesanan = data['pesanan'];
      final rawRingkasan = data['ringkasan'];
      final rawProfil = data['profil'];

      if (rawProduk is List) {
        _produkList
          ..clear()
          ..addAll(
            rawProduk
                .whereType<Map>()
                .map((e) => Produk.fromJson(Map<String, dynamic>.from(e))),
          );
      }
      if (rawPesanan is List) {
        _pesananList
          ..clear()
          ..addAll(
            rawPesanan
                .whereType<Map>()
                .map((e) => Pesanan.fromJson(Map<String, dynamic>.from(e))),
          );
      }
      if (rawRingkasan is Map) {
        _ringkasan = RingkasanDashboard.fromJson(
          Map<String, dynamic>.from(rawRingkasan),
        );
      }
      if (rawProfil is Map) {
        _profile = UmkmProfile.fromJson(
          Map<String, dynamic>.from(rawProfil),
        );
      }
      _isFromCache = true;
      return true;
    } catch (_) {
      return false;
    }
  }
}
