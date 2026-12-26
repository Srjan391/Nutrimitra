import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  bool get isNotFound => statusCode == 404;

  @override
  String toString() => message;
}

/// Thin JSON client for the NutriMitra backend. Keeps the login token in secure storage.
class ApiClient {
  ApiClient({http.Client? httpClient, FlutterSecureStorage? storage})
      : _http = httpClient ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  static const _tokenKey = 'access_token';

  final http.Client _http;
  final FlutterSecureStorage _storage;
  String? _token;

  Future<bool> loadToken() async {
    _token = await _storage.read(key: _tokenKey);
    return _token != null;
  }

  Future<void> saveToken(String token) async {
    _token = token;
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<void> clearToken() async {
    _token = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body);

  Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final request = http.Request(method, Uri.parse('$apiBaseUrl$path').replace(queryParameters: query));
    request.headers['Accept'] = 'application/json';
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(const Duration(seconds: 20)));
    } on Exception {
      throw const ApiException(0, "Can't reach the NutriMitra server. Check your internet connection.");
    }

    final text = utf8.decode(response.bodyBytes);
    final decoded = text.isEmpty ? null : jsonDecode(text);
    if (response.statusCode >= 200 && response.statusCode < 300) return decoded;
    throw ApiException(response.statusCode, _errorMessage(decoded));
  }

  static String _errorMessage(dynamic body) {
    final detail = body is Map ? body['detail'] : null;
    if (detail is String) return detail;
    // FastAPI validation errors: a list of {loc, msg}.
    if (detail is List && detail.isNotEmpty && detail.first is Map) {
      final first = detail.first as Map;
      final field = (first['loc'] as List?)?.last;
      return field == null ? '${first['msg']}' : '$field: ${first['msg']}';
    }
    return 'Something went wrong. Please try again.';
  }
}
