import '../models/penarikan_saldo_model.dart';
import 'api_service.dart';

/// Service untuk fitur penarikan (pencairan) saldo UMKM.
class PenarikanSaldoService {
  /// Ambil info saldo tersedia + rekening terdaftar.
  static Future<SaldoPenarikan> ambilSaldo() async {
    final data = await ApiService.get('penarikan/saldo');
    final j = data as Map<String, dynamic>;
    return SaldoPenarikan.fromJson(j);
  }

  /// Daftar riwayat penarikan milik UMKM yang sedang login.
  static Future<List<RiwayatPenarikan>> ambilRiwayat() async {
    final data = await ApiService.get('penarikan/riwayat');
    final j = data as Map<String, dynamic>;
    final list = (j['riwayat'] as List<dynamic>? ?? []);
    return list
        .map((e) => RiwayatPenarikan.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Ajukan permintaan tarik saldo.
  /// Lempar [ApiException] jika gagal validasi.
  static Future<RiwayatPenarikan> ajukan({
    required int nominal,
    String? catatan,
  }) async {
    final data = await ApiService.postJson('penarikan/ajukan', {
      'nominal': nominal,
      if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
    });
    final j = data as Map<String, dynamic>;
    return RiwayatPenarikan.fromJson(j);
  }
}
