import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/connectivity_service.dart';
import '../theme/app_theme.dart';
import 'app_widgets.dart';

/// Banner tipis di bagian atas konten saat aplikasi berada dalam mode offline
/// dan menampilkan data tersimpan (read-only) dari cache SQLite lokal.
class OfflineBanner extends StatelessWidget {
  final VoidCallback? onRetry;
  final DateTime? lastUpdatedAt;
  final EdgeInsetsGeometry margin;

  const OfflineBanner({
    super.key,
    this.onRetry,
    this.lastUpdatedAt,
    this.margin = EdgeInsets.zero,
  });

  String _formatSyncTime(DateTime? time) {
    if (time == null) return '';
    return ' (${DateFormat('dd MMM, HH:mm').format(time)})';
  }

  @override
  Widget build(BuildContext context) {
    final connectivity = ConnectivityService();
    return ListenableBuilder(
      listenable: connectivity,
      builder: (context, _) {
        if (!connectivity.isOffline) {
          return const SizedBox.shrink();
        }
        final syncTime = lastUpdatedAt ?? connectivity.lastSyncedAt;
        return Container(
          margin: margin,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.chipOrange,
            border: Border(
              bottom: BorderSide(
                color: AppColors.chipOrangeText.withValues(alpha: 0.25),
              ),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: AppColors.chipOrangeText,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Mode Offline — data tersimpan${_formatSyncTime(syncTime)}. '
                  'Hubungkan internet untuk transaksi.',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                    height: 1.3,
                  ),
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.chipOrangeText,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Coba lagi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Memastikan perangkat sedang online sebelum menjalankan aksi tulis/transaksi.
/// Mengembalikan `false` dan menampilkan pesan peringatan bila sedang offline.
bool ensureOnlineAction(
  BuildContext context, {
  String actionLabel = 'Tindakan ini',
}) {
  if (!ConnectivityService().isOffline) return true;
  pesanGagal(
    context,
    '$actionLabel membutuhkan koneksi internet. Periksa jaringan Anda lalu coba lagi.',
  );
  return false;
}
