import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Shared, connection-pooled HTTP client with bounded timeouts, in-flight GET
/// deduplication, and jittered exponential backoff for transient network faults.
class ApiClient {
  ApiClient._({HttpClient? httpClient})
    : _ioHttpClient =
          httpClient ??
          (HttpClient()
            ..connectionTimeout = const Duration(seconds: 8)
            ..idleTimeout = const Duration(seconds: 15)
            ..maxConnectionsPerHost = 6) {
    _client = IOClient(_ioHttpClient);
  }

  /// Creates an isolated instance (useful for testing against local servers).
  @visibleForTesting
  factory ApiClient.forTesting({HttpClient? httpClient}) =>
      ApiClient._(httpClient: httpClient);

  static final ApiClient instance = ApiClient._();

  final HttpClient _ioHttpClient;
  late final http.Client _client;
  final Map<String, Future<http.Response>> _inFlightGets = {};
  final Random _random = Random();

  /// Passive connectivity indicator updated by actual request outcomes.
  final ValueNotifier<bool> isOffline = ValueNotifier<bool>(false);

  static const Duration defaultTimeout = Duration(seconds: 12);

  /// Performs a pooled HTTP GET with optional in-flight deduplication and
  /// bounded retries on transient network/5xx errors.
  Future<http.Response> get(
    Uri uri, {
    Map<String, String>? headers,
    Duration timeout = defaultTimeout,
    int maxRetries = 2,
    bool deduplicate = true,
  }) {
    final authKey = headers?['Authorization'] ?? '';
    final dedupKey = '${uri.toString()}|$authKey';

    if (deduplicate && _inFlightGets.containsKey(dedupKey)) {
      return _inFlightGets[dedupKey]!;
    }

    final future = _executeGetWithRetry(
      uri,
      headers: headers,
      timeout: timeout,
      maxRetries: maxRetries,
    );

    if (deduplicate) {
      _inFlightGets[dedupKey] = future;
      future.whenComplete(() => _inFlightGets.remove(dedupKey)).ignore();
    }

    return future;
  }

  Future<http.Response> _executeGetWithRetry(
    Uri uri, {
    Map<String, String>? headers,
    required Duration timeout,
    required int maxRetries,
  }) async {
    final mergedHeaders = <String, String>{
      'Accept': 'application/json',
      'Accept-Encoding': 'gzip',
      if (headers != null) ...headers,
    };

    int attempt = 0;
    while (true) {
      try {
        final response = await _client
            .get(uri, headers: mergedHeaders)
            .timeout(timeout);

        if (isOffline.value) {
          isOffline.value = false;
        }

        if (_isRetryableStatus(response.statusCode) && attempt < maxRetries) {
          attempt++;
          await Future.delayed(_backoffDelay(attempt));
          continue;
        }

        return response;
      } on TimeoutException {
        isOffline.value = true;
        if (attempt >= maxRetries) rethrow;
        attempt++;
        await Future.delayed(_backoffDelay(attempt));
      } on SocketException {
        isOffline.value = true;
        if (attempt >= maxRetries) rethrow;
        attempt++;
        await Future.delayed(_backoffDelay(attempt));
      } on http.ClientException {
        isOffline.value = true;
        if (attempt >= maxRetries) rethrow;
        attempt++;
        await Future.delayed(_backoffDelay(attempt));
      }
    }
  }

  /// Performs a pooled HTTP POST with a bounded timeout (no automatic retry).
  Future<http.Response> post(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration timeout = const Duration(seconds: 15),
  }) => _sendMutation(
    () => _client.post(
      uri,
      headers: _mergeHeaders(headers),
      body: body,
      encoding: encoding,
    ),
    timeout: timeout,
  );

  /// Performs a pooled HTTP PUT with a bounded timeout (no automatic retry).
  Future<http.Response> put(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration timeout = const Duration(seconds: 15),
  }) => _sendMutation(
    () => _client.put(
      uri,
      headers: _mergeHeaders(headers),
      body: body,
      encoding: encoding,
    ),
    timeout: timeout,
  );

  /// Performs a pooled HTTP DELETE with a bounded timeout (no automatic retry).
  Future<http.Response> delete(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration timeout = const Duration(seconds: 15),
  }) => _sendMutation(
    () => _client.delete(
      uri,
      headers: _mergeHeaders(headers),
      body: body,
      encoding: encoding,
    ),
    timeout: timeout,
  );

  Map<String, String> _mergeHeaders(Map<String, String>? headers) => {
    'Accept': 'application/json',
    'Accept-Encoding': 'gzip',
    if (headers != null) ...headers,
  };

  Future<http.Response> _sendMutation(
    Future<http.Response> Function() request, {
    required Duration timeout,
  }) async {
    try {
      final response = await request().timeout(timeout);
      if (isOffline.value) {
        isOffline.value = false;
      }
      return response;
    } on TimeoutException {
      isOffline.value = true;
      rethrow;
    } on SocketException {
      isOffline.value = true;
      rethrow;
    }
  }

  bool _isRetryableStatus(int code) =>
      code == 429 || code == 502 || code == 503 || code == 504;

  Duration _backoffDelay(int attempt) {
    final baseMs = 250 * (1 << (attempt - 1));
    final jitterMs = _random.nextInt(150);
    return Duration(milliseconds: baseMs + jitterMs);
  }

  void close() {
    _client.close();
  }
}
