import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/penarikan_saldo_model.dart';
import '../../services/api_service.dart';
import '../../services/penarikan_saldo_service.dart';
import '../../widgets/offline_banner.dart';

/// Layar Tarik Saldo UMKM: menampilkan saldo tersedia, form tarik, dan riwayat.
class TarikSaldoScreen extends StatefulWidget {
  const TarikSaldoScreen({super.key});

  @override
  State<TarikSaldoScreen> createState() => _TarikSaldoScreenState();
}

class _TarikSaldoScreenState extends State<TarikSaldoScreen> {
  SaldoPenarikan? _saldo;
  List<RiwayatPenarikan> _riwayat = [];
  bool _memuat = true;
  String? _pesanError;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _pesanError = null;
    });
    try {
      final results = await Future.wait([
        PenarikanSaldoService.ambilSaldo(),
        PenarikanSaldoService.ambilRiwayat(),
      ]);
      if (!mounted) return;
      setState(() {
        _saldo = results[0] as SaldoPenarikan;
        _riwayat = results[1] as List<RiwayatPenarikan>;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pesanError = e.toString();
        _memuat = false;
      });
    }
  }

  void _bukaTarikSaldo() {
    final saldo = _saldo;
    if (saldo == null) return;

    if (!saldo.rekeningLengkap) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lengkapi data rekening bank di Pengaturan terlebih dahulu.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (saldo.saldoTersedia < 25000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saldo minimal untuk penarikan adalah Rp 25.000.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FormTarikSaldo(
        saldo: saldo,
        onBerhasil: () {
          Navigator.pop(context);
          _muat();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Permintaan penarikan berhasil diajukan! Admin akan memproses dalam 1-2 hari kerja.',
              ),
              backgroundColor: Color(0xFF16A34A),
              duration: Duration(seconds: 4),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Tarik Saldo',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1A1A2E),
          ),
        ),
        centerTitle: true,
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : _pesanError != null
          ? _WidgetError(pesan: _pesanError!, onRetry: _muat)
          : RefreshIndicator(
              onRefresh: _muat,
              color: const Color(0xFF0F4B28),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _KartuSaldo(
                      saldo: _saldo!,
                      onTarik: _bukaTarikSaldo,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                      child: Text(
                        'Riwayat Penarikan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ),
                  ),
                  if (_riwayat.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Column(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 48,
                              color: Colors.grey.shade300,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Belum ada riwayat penarikan',
                              style: TextStyle(
                                color: Colors.grey.shade500,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => _KartuRiwayat(item: _riwayat[i]),
                        childCount: _riwayat.length,
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
    );
  }
}

// ─── Kartu saldo utama ───────────────────────────────────────────────────────

class _KartuSaldo extends StatelessWidget {
  final SaldoPenarikan saldo;
  final VoidCallback onTarik;

  const _KartuSaldo({required this.saldo, required this.onTarik});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    final adaPending = saldo.sedangDiajukan > 0;

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F4B28), Color(0xFF1B703F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F4B28).withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Label + ikon
            Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Saldo Siap Ditarik',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const Spacer(),
                if (adaPending)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.5),
                        width: 1,
                      ),
                    ),
                    child: const Text(
                      '⏳ Ada request pending',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Nominal saldo
            Text(
              fmt.format(saldo.saldoTersedia),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            if (adaPending)
              Text(
                '${fmt.format(saldo.sedangDiajukan)} sedang diproses admin',
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            const SizedBox(height: 16),
            // Info rekening
            if (saldo.rekeningLengkap)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.credit_card_rounded,
                      color: Colors.white60,
                      size: 14,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${saldo.bankNama} • ${saldo.noRekening} a.n. ${saldo.atasNama}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange,
                      size: 14,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Rekening bank belum diisi di Pengaturan',
                      style: TextStyle(color: Colors.orange, fontSize: 11),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            // Tombol tarik
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: adaPending ? null : onTarik,
                icon: const Icon(Icons.arrow_circle_up_rounded, size: 18),
                label: Text(
                  adaPending ? 'Menunggu Proses Admin' : 'Ajukan Penarikan',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0F4B28),
                  disabledBackgroundColor: Colors.white30,
                  disabledForegroundColor: Colors.white60,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            // Stat total dicairkan
            if (saldo.totalDicairkan > 0) ...[
              const SizedBox(height: 12),
              Text(
                'Total sudah dicairkan: ${fmt.format(saldo.totalDicairkan)}',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Form Tarik Saldo (bottom sheet) ────────────────────────────────────────

class _FormTarikSaldo extends StatefulWidget {
  final SaldoPenarikan saldo;
  final VoidCallback onBerhasil;

  const _FormTarikSaldo({required this.saldo, required this.onBerhasil});

  @override
  State<_FormTarikSaldo> createState() => _FormTarikSaldoState();
}

class _FormTarikSaldoState extends State<_FormTarikSaldo> {
  final _nominalCtrl = TextEditingController();
  final _catatanCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _mengirim = false;

  final _fmt = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void dispose() {
    _nominalCtrl.dispose();
    _catatanCtrl.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (!ensureOnlineAction(context, actionLabel: 'Mengajukan penarikan saldo')) {
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final nominal = int.tryParse(_nominalCtrl.text.replaceAll('.', '')) ?? 0;

    setState(() => _mengirim = true);
    try {
      await PenarikanSaldoService.ajukan(
        nominal: nominal,
        catatan: _catatanCtrl.text.trim().isEmpty
            ? null
            : _catatanCtrl.text.trim(),
      );
      widget.onBerhasil();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.pesan), backgroundColor: Colors.red.shade700),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal: ${e.toString()}'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saldo = widget.saldo;
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomPad),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const Text(
              'Ajukan Penarikan Saldo',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Saldo tersedia: ${_fmt.format(saldo.saldoTersedia)}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 20),

            // Nominal input
            const Text(
              'Nominal Penarikan',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nominalCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _RupiahFormatter(),
              ],
              decoration: InputDecoration(
                prefixText: 'Rp ',
                hintText: '0',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF0F4B28),
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              validator: (v) {
                final val = int.tryParse((v ?? '').replaceAll('.', '')) ?? 0;
                if (val < 25000) return 'Minimal Rp 25.000';
                if (val > saldo.saldoTersedia) {
                  return 'Melebihi saldo tersedia (${_fmt.format(saldo.saldoTersedia)})';
                }
                return null;
              },
            ),
            const SizedBox(height: 6),
            Text(
              'Minimal penarikan Rp 25.000',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
            const SizedBox(height: 12),

            // Tombol cepat
            Builder(
              builder: (_) {
                final vals =
                    <int>{25000, 50000, 100000, 200000, saldo.saldoTersedia}
                        .where((v) => v >= 25000 && v <= saldo.saldoTersedia)
                        .toList()
                      ..sort();
                return Wrap(
                  spacing: 8,
                  children: vals
                      .map<Widget>(
                        (v) => ActionChip(
                          label: Text(
                            v == saldo.saldoTersedia
                                ? 'Semua (${_fmt.format(v)})'
                                : _fmt.format(v),
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            final formatted = NumberFormat(
                              '#,###',
                              'id_ID',
                            ).format(v).replaceAll(',', '.');
                            _nominalCtrl.text = formatted;
                          },
                          padding: EdgeInsets.zero,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      )
                      .toList(),
                );
              },
            ),

            const SizedBox(height: 14),

            // Catatan opsional
            const Text(
              'Catatan (opsional)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _catatanCtrl,
              maxLength: 100,
              decoration: InputDecoration(
                hintText: 'cth: Tolong transfer sebelum Jumat',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF0F4B28),
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),

            // Info rekening tujuan
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.credit_card_rounded,
                    color: Color(0xFF16A34A),
                    size: 14,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Transfer ke: ${saldo.bankNama} ${saldo.noRekening} a.n. ${saldo.atasNama}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Tombol kirim
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _mengirim ? null : _kirim,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F4B28),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                child: _mengirim
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Ajukan Sekarang'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Kartu riwayat penarikan ─────────────────────────────────────────────────

class _KartuRiwayat extends StatelessWidget {
  final RiwayatPenarikan item;

  const _KartuRiwayat({required this.item});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final tglFmt = DateFormat('d MMM yyyy, HH:mm', 'id_ID');

    final (bgColor, textColor, dotColor) = switch (item.status) {
      'selesai' => (
        const Color(0xFFF0FDF4),
        const Color(0xFF15803D),
        const Color(0xFF16A34A),
      ),
      'diproses' => (
        const Color(0xFFEFF6FF),
        const Color(0xFF1D4ED8),
        const Color(0xFF3B82F6),
      ),
      'ditolak' => (
        const Color(0xFFFFF1F2),
        const Color(0xFFBE123C),
        const Color(0xFFE11D48),
      ),
      _ => (
        const Color(0xFFFFFBEB),
        const Color(0xFF92400E),
        const Color(0xFFF59E0B),
      ),
    };

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Ikon status
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              item.status == 'selesai'
                  ? Icons.check_circle_outline_rounded
                  : item.status == 'ditolak'
                  ? Icons.cancel_outlined
                  : item.status == 'diproses'
                  ? Icons.sync_rounded
                  : Icons.hourglass_top_rounded,
              color: dotColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      fmt.format(item.nominal),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        item.labelStatus,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.bankNama ?? '-'} • ${item.noRekening ?? '-'}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
                Text(
                  tglFmt.format(item.dibuatPada.toLocal()),
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
                ),
                if (item.catatanAdmin != null &&
                    item.catatanAdmin!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Admin: "${item.catatanAdmin}"',
                    style: TextStyle(
                      fontSize: 10,
                      color: textColor,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                if (item.buktiTransferUrl != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _tampilkanBuktiTransfer(context, item, fmt),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF15803D),
                      backgroundColor: const Color(0xFFF0FDF4),
                      side: const BorderSide(color: Color(0xFFBBF7D0)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.receipt_long_rounded, size: 14),
                    label: const Text(
                      'Lihat Bukti Transfer',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ] else if (item.status == 'selesai') ...[
                  const SizedBox(height: 6),
                  Text(
                    'Bukti transfer belum tersedia',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey.shade400,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _tampilkanBuktiTransfer(
    BuildContext context,
    RiwayatPenarikan item,
    NumberFormat fmt,
  ) {
    final url = item.buktiTransferUrl;
    if (url == null) return;

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      color: Color(0xFF15803D),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Bukti Transfer',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${fmt.format(item.nominal)} • ${item.bankNama ?? '-'}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.62,
              ),
              child: Container(
                width: double.infinity,
                color: const Color(0xFFF8FAFC),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return SizedBox(
                        height: 240,
                        child: Center(
                          child: CircularProgressIndicator(
                            value: progress.expectedTotalBytes != null
                                ? progress.cumulativeBytesLoaded /
                                      progress.expectedTotalBytes!
                                : null,
                          ),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => SizedBox(
                      height: 220,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Gagal memuat gambar bukti transfer',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.pinch_outlined,
                    size: 14,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cubit layar untuk memperbesar gambar',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Widgets kecil ───────────────────────────────────────────────────────────

class _WidgetError extends StatelessWidget {
  final String pesan;
  final VoidCallback onRetry;

  const _WidgetError({required this.pesan, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Colors.red.shade300,
            ),
            const SizedBox(height: 12),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Coba Lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F4B28),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formatter input angka jadi format titik ribuan (1.000.000)
class _RupiahFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll('.', '');
    if (digits.isEmpty) return newValue.copyWith(text: '');
    final number = int.tryParse(digits) ?? 0;
    final formatted = NumberFormat(
      '#,###',
      'id_ID',
    ).format(number).replaceAll(',', '.');
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
