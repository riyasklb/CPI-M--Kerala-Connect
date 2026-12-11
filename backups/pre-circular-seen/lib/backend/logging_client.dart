import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';

/// Logs every HTTP call the app makes through Supabase — database (REST),
/// storage, Edge Functions and sign-in — the way the Dio `LoggerInterceptor`
/// does: method, URL, headers and a trimmed body on the way out; status,
/// duration and a trimmed body on the way back; errors in red.
///
/// Supabase uses `package:http`, not Dio, so this is a wrapping
/// [http.BaseClient] passed to `Supabase.initialize(httpClient: …)`.
/// Realtime (live updates) runs over a WebSocket and is not logged here.
///
/// Secrets never reach the log: the session token, API key, cookies,
/// signed-URL tokens, passwords and the one-time login code are replaced
/// with `<redacted>`, and phone numbers are masked to their last two digits.
/// Backend.init only uses this in debug builds — bodies can hold party
/// members' records.
class LoggingClient extends http.BaseClient {
  LoggingClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  static const int _maxStringLength = 500;
  static const int _maxCollectionPreview = 6;
  static const int _maxMapKeys = 12;

  /// Response bodies larger than this (or not text) are passed through
  /// untouched and only their size is logged.
  static const int _maxBufferedBytes = 1024 * 1024;

  final Logger _logger = Logger(
    // No colour codes: the Xcode and `flutter run` consoles print them as
    // text. Errors are still marked with ⛔.
    printer: PrettyPrinter(methodCount: 0, errorMethodCount: 0, colors: false),
  );

  // ------------------------------------------------------------ Redaction

  static const _sensitiveHeaders = {
    'authorization',
    'apikey',
    'cookie',
    'set-cookie',
  };

  static const _sensitiveQuery = {
    'token', // storage signed URLs
    'access_token',
    'refresh_token',
    'id_token',
  };

  static const _sensitiveKeys = {
    'password',
    'passwordenc',
    'pin',
    'new_pin',
    'token', // the SMS login code sent to /auth/v1/verify
    'access_token',
    'refresh_token',
    'provider_token',
    'provider_refresh_token',
  };

  /// One-time login codes are 6 digits.
  /// Postgres error codes (42501, P0001, 23505…) stay visible.
  static final _oneTimeCode = RegExp(r'^\d{6}$');

  /// Fields holding a phone number: only the last two digits are logged.
  static const _phoneKeys = {'phone', 'new_phone'};

  static String _maskPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length <= 2) return '<redacted>';
    return '•' * (digits.length - 2) + digits.substring(digits.length - 2);
  }

  Map<String, String> _safeHeaders(Map<String, String> headers) =>
      headers.map((key, value) => MapEntry(
          key,
          _sensitiveHeaders.contains(key.toLowerCase())
              ? '<redacted>'
              : value));

  Uri _safeUri(Uri uri) {
    if (!uri.hasQuery) return uri;
    final safeQuery = uri.queryParametersAll.map((key, values) => MapEntry(
        key,
        _sensitiveQuery.contains(key.toLowerCase())
            ? ['<redacted>']
            : values));
    return uri.replace(queryParameters: safeQuery);
  }

  bool _isSensitive(String key, Object? value) {
    final k = key.toLowerCase();
    if (_sensitiveKeys.contains(k)) return true;
    return k == 'code' && value is String && _oneTimeCode.hasMatch(value);
  }

  Object? _safeData(Object? value, {int depth = 0}) {
    if (value == null || value is num || value is bool) return value;
    if (value is String) {
      if (value.length <= _maxStringLength) return value;
      return '${value.substring(0, _maxStringLength)}… '
          '[${value.length - _maxStringLength} characters omitted]';
    }
    if (value is List<int>) return {'type': 'bytes', 'length': value.length};
    if (value is List) {
      if (depth >= 2) return {'type': 'List', 'length': value.length};
      return {
        'type': 'List',
        'length': value.length,
        'preview': value
            .take(_maxCollectionPreview)
            .map((item) => _safeData(item, depth: depth + 1))
            .toList(),
      };
    }
    if (value is Map) {
      final entries = value.entries.take(_maxMapKeys);
      if (depth >= 2) {
        return {
          'type': 'Map',
          'length': value.length,
          'keys': entries.map((entry) => entry.key.toString()).toList(),
        };
      }
      return {
        for (final entry in entries)
          entry.key.toString(): _isSensitive(entry.key.toString(), entry.value)
              ? '<redacted>'
              : _phoneKeys.contains(entry.key.toString().toLowerCase()) &&
                      entry.value is String
                  ? _maskPhone(entry.value as String)
                  : _safeData(entry.value, depth: depth + 1),
        if (value.length > _maxMapKeys)
          '_omitted_keys': value.length - _maxMapKeys,
      };
    }
    return value.runtimeType.toString();
  }

  /// JSON bodies are parsed so keys can be redacted; anything else is
  /// trimmed (text) or summarised (bytes).
  Object? _safeBody(List<int> bytes, String? contentType) {
    if (bytes.isEmpty) return null;
    final type = contentType?.toLowerCase() ?? '';
    final isText = type.contains('json') ||
        type.startsWith('text/') ||
        type.contains('x-www-form-urlencoded');
    if (!isText) {
      return {'type': type.isEmpty ? 'bytes' : type, 'length': bytes.length};
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    if (type.contains('json')) {
      try {
        return _safeData(jsonDecode(text));
      } catch (_) {
        // Not valid JSON after all — fall through to plain text.
      }
    }
    if (type.contains('x-www-form-urlencoded')) {
      return _safeData(Uri.splitQueryString(text));
    }
    return _safeData(text);
  }

  Object? _requestData(http.BaseRequest request) {
    if (request is http.Request) {
      return _safeBody(request.bodyBytes, request.headers['content-type']);
    }
    if (request is http.MultipartRequest) {
      return {
        'type': 'Multipart',
        'fields': request.fields.keys.toList(),
        'files': [
          for (final f in request.files)
            '${f.filename ?? f.field} (${f.length} bytes)',
        ],
      };
    }
    // Streamed uploads (e.g. storage files): only the size is known.
    return request.contentLength == null
        ? request.runtimeType.toString()
        : {'type': 'stream', 'length': request.contentLength};
  }

  // ------------------------------------------------------------- Sending

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final start = DateTime.now();
    final url = _safeUri(request.url);

    _logger.d(
      '----- HTTP Logger Request -----\n'
      'Method: ${request.method}\n'
      'URL: $url\n'
      'Headers: ${_safeHeaders(request.headers)}\n'
      'Data: ${_requestData(request)}\n',
    );

    final http.StreamedResponse response;
    try {
      response = await _inner.send(request);
    } catch (e) {
      _logger.e(
        '----- HTTP Logger Error -----\n'
        'URL: $url\n'
        'Status: null\n'
        'Duration: ${DateTime.now().difference(start).inMilliseconds} ms\n'
        'Message: $e\n',
      );
      rethrow;
    }

    final type = response.headers['content-type']?.toLowerCase() ?? '';
    final textual = type.contains('json') || type.startsWith('text/');
    final small = (response.contentLength ?? 0) <= _maxBufferedBytes;

    // Big files and binary downloads go straight through, unread.
    if (!textual || !small) {
      _log(response, url, start,
          {'type': type.isEmpty ? 'bytes' : type, 'length': response.contentLength});
      return response;
    }

    // Read the body to log it, then hand an identical response back.
    final Uint8List bytes;
    try {
      bytes = await response.stream.toBytes();
    } catch (e) {
      _logger.e(
        '----- HTTP Logger Error -----\n'
        'URL: $url\n'
        'Status: ${response.statusCode}\n'
        'Message: body could not be read: $e\n',
      );
      rethrow;
    }
    _log(response, url, start, _safeBody(bytes, type));

    return http.StreamedResponse(
      http.ByteStream.fromBytes(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  void _log(http.StreamedResponse response, Uri url, DateTime start,
      Object? data) {
    final duration = DateTime.now().difference(start).inMilliseconds;
    if (response.statusCode >= 400) {
      // Same as Dio's onError: failed calls are logged as errors.
      _logger.e(
        '----- HTTP Logger Error -----\n'
        'URL: $url\n'
        'Status: ${response.statusCode}\n'
        'Duration: $duration ms\n'
        'Message: ${response.reasonPhrase}\n'
        'Response: $data\n',
      );
      return;
    }
    _logger.d(
      '----- HTTP Logger Response -----\n'
      'URL: $url\n'
      'Status Code: ${response.statusCode}\n'
      'Duration: $duration ms\n'
      'Data: $data\n',
    );
  }

  @override
  void close() => _inner.close();
}
