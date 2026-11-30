// Model untuk fitur penarikan/pencairan saldo UMKM.
library;

class SaldoPenarikan {
  final int saldoTersedia;
  final int sedangDiajukan;
  final int totalDicairkan;
  final bool rekeningLengkap;
  final String? bankNama;
  final String? noRekening;
  final String? atasNama;

  const SaldoPenarikan({
    this.saldoTersedia = 0,
    this.sedangDiajukan = 0,
    this.totalDicairkan = 0,
    this.rekeningLengkap = false,
    this.bankNama,
    this.noRekening,
    this.atasNama,
  });

  factory SaldoPenarikan.fromJson(Map<String, dynamic> j) {
    return SaldoPenarikan(
      saldoTersedia: (j['saldo_tersedia'] as num?)?.toInt() ?? 0,
      sedangDiajukan: (j['sedang_diajukan'] as num?)?.toInt() ?? 0,
      totalDicairkan: (j['total_dicairkan'] as num?)?.toInt() ?? 0,
      rekeningLengkap: j['rekening_lengkap'] == true,
      bankNama: j['bank_nama']?.toString(),
      noRekening: j['no_rekening']?.toString(),
      atasNama: j['atas_nama']?.toString(),
    );
  }
}

class RiwayatPenarikan {
  final int id;
  final int nominal;
  final String status; // menunggu | diproses | selesai | ditolak
  final String labelStatus;
  final String? catatanUmkm;
  final String? catatanAdmin;
  final String? bankNama;
  final String? noRekening;
  final String? atasNama;
  final String? buktiTransferUrl;
  final DateTime? dikonfirmasiPada;
  final DateTime dibuatPada;

  const RiwayatPenarikan({
    required this.id,
    required this.nominal,
    required this.status,
    required this.labelStatus,
    this.catatanUmkm,
    this.catatanAdmin,
    this.bankNama,
    this.noRekening,
    this.atasNama,
    this.buktiTransferUrl,
    this.dikonfirmasiPada,
    required this.dibuatPada,
  });

  factory RiwayatPenarikan.fromJson(Map<String, dynamic> j) {
    final rawBukti = j['bukti_transfer_url']?.toString().trim();
    return RiwayatPenarikan(
      id: (j['id'] as num?)?.toInt() ?? 0,
      nominal: (j['nominal'] as num?)?.toInt() ?? 0,
      status: j['status']?.toString() ?? 'menunggu',
      labelStatus: j['label_status']?.toString() ?? '-',
      catatanUmkm: j['catatan_umkm']?.toString(),
      catatanAdmin: j['catatan_admin']?.toString(),
      bankNama: j['bank_nama']?.toString(),
      noRekening: j['no_rekening']?.toString(),
      atasNama: j['atas_nama']?.toString(),
      buktiTransferUrl:
          (rawBukti != null && rawBukti.isNotEmpty) ? rawBukti : null,
      dikonfirmasiPada: j['dikonfirmasi_pada'] != null
          ? DateTime.tryParse(j['dikonfirmasi_pada'].toString())
          : null,
      dibuatPada: DateTime.tryParse(j['dibuat_pada']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
