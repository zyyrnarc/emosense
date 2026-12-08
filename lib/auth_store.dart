import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class UserAccount {
  const UserAccount({required this.name, required this.email});

  final String name;
  final String email;
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthStore {
  AuthStore._();

  static const _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost/emosense/backend/api',
  );
  static const _timeout = Duration(seconds: 15);

  static Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _post('register.php', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    });

    if (response.statusCode == 409) return false;
    if (response.statusCode != 201) {
      throw AuthException(_responseMessage(response, 'Pendaftaran gagal.'));
    }
    return true;
  }

  static Future<UserAccount?> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _post('login.php', {
      'email': email.trim(),
      'password': password,
    });

    if (response.statusCode == 401) return null;
    if (response.statusCode != 200) {
      throw AuthException(_responseMessage(response, 'Login gagal.'));
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>;
    return UserAccount(
      name: user['name'] as String,
      email: user['email'] as String,
    );
  }

  static Future<http.Response> _post(
    String endpoint,
    Map<String, String> body,
  ) async {
    try {
      return await http
          .post(
            Uri.parse('$_baseUrl/$endpoint'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthException(
        'Server terlalu lama merespons. Coba lagi sebentar.',
      );
    } on http.ClientException {
      throw const AuthException(
        'Tidak dapat terhubung ke API. Pastikan Apache dan MySQL XAMPP aktif, alamat API benar, dan CORS diizinkan.',
      );
    }
  }

  static String _responseMessage(http.Response response, String fallback) {
    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final message = data['message'];
      if (message is String && message.isNotEmpty) return message;
    } on FormatException {
      debugPrint('API mengembalikan respons bukan JSON (${response.statusCode}).');
    } on TypeError {
      debugPrint('Format respons API tidak valid (${response.statusCode}).');
    }
    return fallback;
  }
}
