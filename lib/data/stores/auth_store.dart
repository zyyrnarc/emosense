import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../core/network/api_config.dart';

class UserAccount {
  const UserAccount({
    required this.id,
    required this.name,
    required this.email,
  });

  final String id;
  final String name;
  final String email;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
    id: json['id']?.toString() ?? json['email'].toString(),
    name: json['name']?.toString() ?? '',
    email: json['email']?.toString().toLowerCase() ?? '',
  );
}

class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class _LegacyAccount {
  const _LegacyAccount(this.user, this.password);
  final UserAccount user;
  final String password;
}

/// Auth akun dilakukan backend; penyimpanan lokal hanya menyimpan sesi.
class AuthStore {
  AuthStore._();

  static const _legacyUsersKey = 'emosense.registered_users.v1';
  static const _legacySessionKey = 'emosense.active_user.v1';
  static const _tokenKey = 'emosense.access_token.v2';
  static const _accountKey = 'emosense.account.v2';
  static const _storage = FlutterSecureStorage();
  static const _timeout = Duration(seconds: 12);
  static final Map<String, _LegacyAccount> _legacyUsers = {};
  static UserAccount? _currentUser;
  static String? _token;
  static bool _initialized = false;

  static bool get hasUsers => _currentUser != null || _legacyUsers.isNotEmpty;
  static UserAccount? get currentUser => _currentUser;
  static bool get hasSession => _token != null && _currentUser != null;

  static Future<void> initialize() async {
    if (_initialized) return;

    final oldUsers = await _storage.read(key: _legacyUsersKey);
    if (oldUsers != null && oldUsers.isNotEmpty) {
      try {
        final decoded = jsonDecode(oldUsers);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is! Map) continue;
            final name = item['name'];
            final email = item['email'];
            final password = item['password'];
            if (name is! String || email is! String || password is! String) {
              continue;
            }
            final key = email.trim().toLowerCase();
            _legacyUsers[key] = _LegacyAccount(
              UserAccount(id: key, name: name, email: key),
              password,
            );
          }
        }
      } catch (_) {
        // Data lama yang rusak tidak boleh menghalangi aplikasi dibuka.
      }
    }

    _token = await _storage.read(key: _tokenKey);
    final savedAccount = await _storage.read(key: _accountKey);
    if (_token != null && savedAccount != null) {
      try {
        _currentUser = UserAccount.fromJson(
          jsonDecode(savedAccount) as Map<String, dynamic>,
        );
      } catch (_) {
        _token = null;
        await _storage.delete(key: _tokenKey);
        await _storage.delete(key: _accountKey);
      }
    }

    // Pertahankan sesi lokal lama agar pengguna tidak kehilangan akses saat
    // memperbarui aplikasi. Akun tersebut dimigrasikan saat login berikutnya.
    if (_currentUser == null) {
      final oldEmail = await _storage.read(key: _legacySessionKey);
      if (oldEmail != null) {
        _currentUser = _legacyUsers[oldEmail.toLowerCase()]?.user;
      }
    }
    _initialized = true;
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await http
          .post(
            apiUri(path),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      dynamic decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        decoded = null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded is Map ? decoded['detail']?.toString() : null;
        throw AuthApiException(
          detail ?? 'Server menolak permintaan (${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const AuthApiException('Respons login server tidak valid.');
      }
      return decoded;
    } on TimeoutException {
      throw const AuthApiException(
        'Server terlalu lama merespons. Pastikan backend sedang aktif.',
      );
    } on http.ClientException {
      throw const AuthApiException(
        'Tidak bisa terhubung ke server akun. Periksa alamat server dan jaringan.',
      );
    }
  }

  static Future<void> _saveSession(Map<String, dynamic> response) async {
    final accessToken = response['access_token'];
    final rawUser = response['user'];
    if (accessToken is! String || rawUser is! Map) {
      throw const AuthApiException(
        'Server tidak mengirim sesi akun yang valid.',
      );
    }
    final user = UserAccount.fromJson(Map<String, dynamic>.from(rawUser));
    await _storage.write(key: _tokenKey, value: accessToken);
    await _storage.write(key: _accountKey, value: jsonEncode(user.toJson()));
    await _storage.delete(key: _legacySessionKey);
    _token = accessToken;
    _currentUser = user;

    final migrated = _legacyUsers.remove(user.email.toLowerCase());
    if (migrated != null) await _persistLegacyUsers();
  }

  static Future<Map<String, dynamic>> _authorizedRequest(
    String method,
    String path, {
    Map<String, dynamic>? payload,
  }) async {
    await initialize();
    final token = _token;
    if (token == null) {
      throw const AuthApiException(
        'Sesi login tidak tersedia. Silakan masuk kembali.',
      );
    }
    try {
      final request = http.Request(method, apiUri(path))
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          if (payload != null) 'Content-Type': 'application/json',
        });
      if (payload != null) request.body = jsonEncode(payload);
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);
      dynamic decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        decoded = null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded is Map ? decoded['detail']?.toString() : null;
        throw AuthApiException(
          detail ?? 'Server menolak permintaan (${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const AuthApiException('Respons server tidak valid.');
      }
      return decoded;
    } on TimeoutException {
      throw const AuthApiException('Server terlalu lama merespons.');
    } on http.ClientException {
      throw const AuthApiException('Tidak dapat terhubung ke server.');
    }
  }

  static Future<void> updateProfile(String name) async {
    final response = await _authorizedRequest(
      'PUT',
      'api/v1/auth/profile',
      payload: {'name': name.trim()},
    );
    final rawUser = response['user'];
    if (rawUser is! Map) {
      throw const AuthApiException('Server tidak mengirim profil yang valid.');
    }
    _currentUser = UserAccount.fromJson(Map<String, dynamic>.from(rawUser));
    await _storage.write(
      key: _accountKey,
      value: jsonEncode(_currentUser!.toJson()),
    );
  }

  static Future<Map<String, dynamic>> loadSettings() async {
    final response = await _authorizedRequest('GET', 'api/v1/user/settings');
    final settings = response['settings'];
    return settings is Map ? Map<String, dynamic>.from(settings) : {};
  }

  static Future<void> saveSettings(Map<String, dynamic> settings) async {
    await _authorizedRequest(
      'PUT',
      'api/v1/user/settings',
      payload: {'settings': settings},
    );
  }

  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _authorizedRequest(
      'POST',
      'api/v1/auth/password',
      payload: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
  }

  static Future<void> requestPasswordReset(String email) async {
    await _post('api/v1/auth/forgot-password', {'email': email.trim()});
  }

  static Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _post('api/v1/auth/reset-password', {
      'email': email.trim(),
      'code': code.trim(),
      'new_password': newPassword,
    });
  }

  static Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await initialize();
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final response = await _post('api/v1/auth/register', {
        'name': name.trim(),
        'email': normalizedEmail,
        'password': password,
      });
      await _saveSession(response);
      return true;
    } on AuthApiException catch (error) {
      if (error.statusCode == 409) return false;
      rethrow;
    }
  }

  static Future<UserAccount?> signIn({
    required String email,
    required String password,
  }) async {
    await initialize();
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final response = await _post('api/v1/auth/login', {
        'email': normalizedEmail,
        'password': password,
      });
      await _saveSession(response);
      return _currentUser;
    } on AuthApiException catch (error) {
      final legacy = _legacyUsers[normalizedEmail];
      if (error.statusCode == 401 && legacy?.password == password) {
        final created = await register(
          name: legacy!.user.name,
          email: normalizedEmail,
          password: password,
        );
        if (created) return _currentUser;
      }
      if (error.statusCode == 401) return null;
      rethrow;
    }
  }

  static Future<void> signOut() async {
    final token = _token;
    if (token != null) {
      try {
        await http
            .post(
              apiUri('api/v1/auth/logout'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    _currentUser = null;
    _token = null;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _accountKey);
    await _storage.delete(key: _legacySessionKey);
  }

  static Future<void> _persistLegacyUsers() async {
    final users =
        _legacyUsers.values
            .map(
              (legacy) => {
                'name': legacy.user.name,
                'email': legacy.user.email,
                'password': legacy.password,
              },
            )
            .toList();
    if (users.isEmpty) {
      await _storage.delete(key: _legacyUsersKey);
    } else {
      await _storage.write(key: _legacyUsersKey, value: jsonEncode(users));
    }
  }
}
