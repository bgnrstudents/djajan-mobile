import 'package:flutter/foundation.dart';

/// Atur host, port, dan mode jaringan backend untuk target lokal atau tunnel.
class ApiConfig {
  /// Port backend (umumnya 8000 untuk Artisan atau 80 untuk Laragon).
  static const int port = 8000;

  /// IP laptop saat aplikasi dijalankan di HP pada jaringan Wi-Fi yang sama.
  static const String ipLaptop = '192.168.1.46';

  /// Gunakan [ipLaptop] untuk perangkat fisik; selain itu host dipilih otomatis.
  static const bool pakaiHpAsli = true;

  /// URL publik untuk pengujian via tunnel; kosongkan untuk memakai host lokal.
  static const String publicBaseUrl = 'https://e-djajan.my.id';

  /// Web OAuth client ID; dapat dioverride dengan `--dart-define`.
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '539340491260-6jjauv51linhhukv05rdostsbtnid6ak.apps.googleusercontent.com',
  );

  static String _susun(String host) {
    if (port == 80) {
      return 'http://$host/Djajan-Website/public';
    }
    return 'http://$host:$port';
  }

  /// Base URL final yang dipakai seluruh aplikasi (TANPA akhiran /api).
  static String get baseUrl {
    if (publicBaseUrl.isNotEmpty) return publicBaseUrl;
    if (pakaiHpAsli) return _susun(ipLaptop);
    if (kIsWeb) return _susun('localhost');
    return defaultTargetPlatform == TargetPlatform.android
        ? _susun('10.0.2.2')
        : _susun('localhost');
  }

  static String get apiUrl => '$baseUrl/api';

  /// Batas waktu menunggu server sebelum dianggap gagal.
  static const Duration timeout = Duration(seconds: 15);
}
