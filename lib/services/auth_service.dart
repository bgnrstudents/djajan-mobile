import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';

import 'api_service.dart';
import 'cart_service.dart';
import 'connectivity_service.dart';
import 'favorite_service.dart';
import 'local_database_service.dart';
import 'order_service.dart';

enum AuthRole { pelanggan, umkm }

class AuthSession {
  final AuthRole role;
  final Map<String, dynamic> data;

  const AuthSession({required this.role, required this.data});
}

class GoogleSignInResult {
  final AuthSession? session;
  final bool requiresOtp;
  final String? email;
  final String? nama;
  final String? idToken;

  const GoogleSignInResult({
    this.session,
    this.requiresOtp = false,
    this.email,
    this.nama,
    this.idToken,
  });
}

class AuthService extends ChangeNotifier {
  static const _tokenKey = 'djajan_auth_token';
  static const _roleKey = 'djajan_auth_role';
  static const _emailKey = 'djajan_auth_email';
  static const _namaKey = 'djajan_auth_nama';

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: kIsWeb ? ApiConfig.googleServerClientId : null,
    serverClientId: ApiConfig.googleServerClientId,
    scopes: ['email', 'profile'],
  );
  bool _loading = false;
  String? _errorMessage;
  AuthSession? _session;

  AuthService() {
    ApiService.onUnauthorized = _handleUnauthorized;
  }

  bool get loading => _loading;
  String? get errorMessage => _errorMessage;
  AuthSession? get session => _session;
  bool get isLoggedIn => _session != null;
  bool get isPelanggan => _session?.role == AuthRole.pelanggan;
  bool get isUmkm => _session?.role == AuthRole.umkm;

  Future<AuthSession?> restoreSession() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString(_tokenKey);
    final roleName = preferences.getString(_roleKey);
    if (token == null || token.isEmpty || roleName == null) return null;

    ApiService.setToken(token);
    try {
      final endpoint = roleName == AuthRole.umkm.name
          ? 'profil_get'
          : 'pelanggan/profil';
      final data = await ApiService.get(endpoint);
      final sessionData = Map<String, dynamic>.from(data as Map);
      sessionData['token'] = token;
      sessionData['role'] = roleName;
      return await _setSession(sessionData, logActivity: false);
    } on ApiException catch (error) {
      if (error.code == 'network_error') {
        final offlineSession = await _restoreOfflineSession(token, roleName);
        if (offlineSession != null) {
          ConnectivityService().markOffline();
          return offlineSession;
        }
        rethrow;
      }
      if (error.code == 'server_error') {
        rethrow;
      }
      await _clearSession();
      return null;
    }
  }

  Future<AuthSession?> _restoreOfflineSession(
    String token,
    String roleName,
  ) async {
    final raw = await LocalDatabaseService()
        .cacheGet(LocalDatabaseService.cacheKeySession);
    if (raw == null) return null;

    try {
      final sessionData = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      sessionData['token'] = token;
      sessionData['role'] = roleName;
      final role = roleName == AuthRole.umkm.name
          ? AuthRole.umkm
          : AuthRole.pelanggan;
      _session = AuthSession(role: role, data: sessionData);
      if (role == AuthRole.pelanggan) {
        await CartService().loadForCustomer(
          sessionData['id_pelanggan']?.toString() ?? '',
        );
      }
      notifyListeners();
      return _session;
    } catch (_) {
      return null;
    }
  }

  Future<void> updateCustomerProfile({
    required String name,
    required String email,
    required String phone,
  }) async {
    final data = await ApiService.post('pelanggan/profil_update', {
      'nama': name.trim(),
      'email': email.trim(),
      'no_telp': phone.trim(),
    }) as Map<String, dynamic>;
    if (_session != null) {
      final merged = {..._session!.data, ...data};
      _session = AuthSession(
        role: _session!.role,
        data: merged,
      );
      await LocalDatabaseService().cacheSet(
        LocalDatabaseService.cacheKeySession,
        jsonEncode(merged),
      );
      notifyListeners();
    }
  }

  Future<AuthSession> switchToUmkm() async {
    final data = await ApiService.post('pelanggan/mode_umkm', {});
    return await _setSession(
      data as Map<String, dynamic>,
      action: 'switch_role',
    );
  }

  Future<AuthSession> switchToCustomer() async {
    final data = await ApiService.post('pelanggan/mode_pelanggan', {});
    return await _setSession(
      data as Map<String, dynamic>,
      action: 'switch_role',
    );
  }

  Future<AuthSession> login(String identifier, String password) async {
    return _run(() async {
      try {
        final data = await ApiService.post('pelanggan/login', {
          'identifier': identifier.trim(),
          'password': password,
        });
        return await _setSession(data as Map<String, dynamic>);
      } on ApiException catch (customerError) {
        if (customerError.field != null ||
            customerError.code != 'account_not_found') {
          rethrow;
        }
        final data = await ApiService.post('login', {
          'identifier': identifier.trim(),
          'password': password,
        });
        return await _setSession(data as Map<String, dynamic>);
      }
    });
  }

  Future<void> register({
    required String nama,
    required String noTelp,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _run(() async {
        final data = await ApiService.post('pelanggan/register', {
          'nama': nama.trim(),
          'no_telp': noTelp.trim(),
          'email': email.trim(),
          'password': password,
          'password_confirmation': passwordConfirmation,
        });
        await LocalDatabaseService().saveRegisteredUser(
          nama: nama,
          email: email,
          noTelp: noTelp,
        );
        return data;
      });
    } catch (_) {
      rethrow;
    }
  }

  Future<GoogleSignInResult> registerStep({
    required String nama,
    required String noTelp,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    return _run(() async {
      final data = await ApiService.post('pelanggan/register', {
        'nama': nama.trim(),
        'no_telp': noTelp.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      });
      final map = Map<String, dynamic>.from(data as Map);
      await LocalDatabaseService().saveRegisteredUser(
        nama: nama,
        email: email,
        noTelp: noTelp,
        remoteId: map['id_pelanggan']?.toString(),
      );
      if (map['requires_otp'] == true) {
        return GoogleSignInResult(
          requiresOtp: true,
          email: map['email']?.toString(),
          nama: map['nama']?.toString(),
        );
      }
      final session = await _setSession(map);
      return GoogleSignInResult(session: session);
    });
  }

  Future<AuthSession> verifyRegisterOtp({
    required String email,
    required String otp,
  }) async {
    return _run(() async {
      final data = await ApiService.post('pelanggan/register/verify-otp', {
        'email': email.trim(),
        'otp': otp.trim(),
      });
      return await _setSession(Map<String, dynamic>.from(data as Map));
    });
  }

  Future<void> resendRegisterOtp({
    required String nama,
    required String noTelp,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    await _run(() async {
      await ApiService.post('pelanggan/register', {
        'nama': nama.trim(),
        'no_telp': noTelp.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      });
    });
  }

  Future<GoogleSignInResult> loginWithGoogleStep() async {
    return _run(() async {
      if (ApiConfig.googleServerClientId.isEmpty) {
        throw ApiException(
          'Google Login belum dikonfigurasi. '
          'Set GOOGLE_SERVER_CLIENT_ID saat menjalankan Flutter dan '
          'GOOGLE_CLIENT_ID di .env Laravel dengan OAuth Web Client ID yang sama.',
        );
      }

      try {
        await _googleSignIn.signOut();
        final account = await _googleSignIn.signIn();
        if (account == null) {
          throw ApiException('Login Google dibatalkan.');
        }

        final authentication = await account.authentication;
        final idToken = authentication.idToken;
        if (idToken == null || idToken.isEmpty) {
          throw ApiException('Google tidak memberikan ID token yang valid.');
        }

        final data = await ApiService.post('auth/google', {
          'id_token': idToken,
        });
        final map = Map<String, dynamic>.from(data as Map);
        if (map['requires_otp'] == true) {
          return GoogleSignInResult(
            requiresOtp: true,
            email: map['email']?.toString(),
            nama: map['nama']?.toString(),
            idToken: idToken,
          );
        }
        final session = await _setSession(map, action: 'google_login');
        return GoogleSignInResult(session: session);
      } on ApiException {
        rethrow;
      } on PlatformException catch (error) {
        throw ApiException(_googleErrorMessage(error));
      } catch (error) {
        throw ApiException('Google Login gagal: $error');
      }
    });
  }

  Future<AuthSession> verifyGoogleOtp({
    required String idToken,
    required String otp,
  }) async {
    return _run(() async {
      final data = await ApiService.post('auth/google/verify-otp', {
        'id_token': idToken,
        'otp': otp.trim(),
      });
      return await _setSession(
        Map<String, dynamic>.from(data as Map),
        action: 'google_login',
      );
    });
  }

  Future<void> resendGoogleOtp(String idToken) async {
    await _run(() async {
      await ApiService.post('auth/google', {'id_token': idToken});
    });
  }

  Future<AuthSession> loginWithGoogle() async {
    final result = await loginWithGoogleStep();
    if (result.session != null) return result.session!;
    throw ApiException(
      'Verifikasi OTP diperlukan untuk menyelesaikan pendaftaran Google.',
      code: 'requires_otp',
    );
  }

  String _googleErrorMessage(PlatformException error) {
    switch (error.code) {
      case 'sign_in_canceled':
      case 'canceled':
        return 'Login Google dibatalkan.';
      case 'sign_in_failed':
        return 'Google Login gagal. Periksa package Android, SHA-1, dan OAuth Client.';
      case 'network_error':
        return 'Google Login membutuhkan koneksi internet.';
      default:
        return 'Google Login gagal (${error.code}). ${error.message ?? ''}'
            .trim();
    }
  }

  Future<void> logout() async {
    try {
      if (ApiService.hasToken) {
        final endpoint = _session?.role == AuthRole.umkm
            ? 'logout'
            : 'pelanggan/logout';
        await ApiService.post(endpoint, {});
      }
    } catch (_) {
      // Logout lokal tetap berjalan meskipun server tidak dapat dijangkau.
    } finally {
      await LocalDatabaseService().logLogout(
        email: _session?.data['email']?.toString(),
        role: _session?.role.name,
      );
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
      FavoriteService().clear();
      OrderService().clear();
      await _clearSession();
    }
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    _loading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      return await action();
    } on ApiException catch (error) {
      _errorMessage = error.pesan;
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<AuthSession> _setSession(
    Map<String, dynamic> data, {
    String action = 'login',
    bool logActivity = true,
  }) async {
    final role = data['role'] == 'umkm' ? AuthRole.umkm : AuthRole.pelanggan;
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw ApiException('Server tidak mengembalikan token login.');
    }
    ApiService.setToken(token);
    _session = AuthSession(role: role, data: data);
    await _saveSession(token, role, data: data);
    await LocalDatabaseService().cacheSet(
      LocalDatabaseService.cacheKeySession,
      jsonEncode(data),
    );
    await LocalDatabaseService().saveLoginSession(
      data,
      action: action,
      logActivity: logActivity,
    );
    if (role == AuthRole.pelanggan) {
      await CartService().loadForCustomer(
        data['id_pelanggan']?.toString() ?? '',
      );
    }
    return _session!;
  }

  Future<void> _saveSession(
    String token,
    AuthRole role, {
    Map<String, dynamic>? data,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_tokenKey, token);
    await preferences.setString(_roleKey, role.name);
    final email = data?['email']?.toString().trim();
    if (email != null && email.isNotEmpty) {
      await preferences.setString(_emailKey, email);
    }
    final nama =
        (data?['nama'] ?? data?['nama_pemilik'] ?? data?['nama_umkm'])
            ?.toString()
            .trim();
    if (nama != null && nama.isNotEmpty) {
      await preferences.setString(_namaKey, nama);
    }
  }

  Future<void> _clearSession() async {
    ApiService.setToken(null);
    _session = null;
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_tokenKey);
    await preferences.remove(_roleKey);
    await preferences.remove(_emailKey);
    await preferences.remove(_namaKey);
    await LocalDatabaseService().clearPrivateCache();
    notifyListeners();
  }

  void _handleUnauthorized() {
    if (_session == null && !ApiService.hasToken) return;
    _clearSession();
  }
}
