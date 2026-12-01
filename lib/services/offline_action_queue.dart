import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';

import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';

enum OfflineActionType { likeFood, unlikeFood, createComment }

/// Persists lightweight user mutations when offline and automatically replays
/// them in FIFO order when [ApiClient.isOffline] transitions to `false`.
class OfflineActionQueue {
  OfflineActionQueue._({
    ApiClient? apiClient,
    GetStorage? storage,
    String? baseUrl,
  }) : _apiClient = apiClient ?? ApiClient.instance,
       _storage = storage ?? GetStorage(),
       _baseUrl = baseUrl ?? Constants.url;

  @visibleForTesting
  factory OfflineActionQueue.forTesting({
    required ApiClient apiClient,
    GetStorage? storage,
    String? baseUrl,
  }) => OfflineActionQueue._(
    apiClient: apiClient,
    storage: storage,
    baseUrl: baseUrl,
  );

  static final OfflineActionQueue instance = OfflineActionQueue._();

  static const String _storageKey = 'offline_action_queue_v1';

  final ApiClient _apiClient;
  final GetStorage _storage;
  final String _baseUrl;
  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);

  bool _initialized = false;
  bool _isFlushing = false;

  void init() {
    if (_initialized) return;
    _initialized = true;
    final items = _readQueue();
    pendingCount.value = items.length;
    _apiClient.isOffline.addListener(_onConnectivityChanged);
    if (!_apiClient.isOffline.value && items.isNotEmpty) {
      unawaited(flush());
    }
  }

  void dispose() {
    if (!_initialized) return;
    _apiClient.isOffline.removeListener(_onConnectivityChanged);
    _initialized = false;
  }

  void _onConnectivityChanged() {
    if (!_apiClient.isOffline.value && pendingCount.value > 0) {
      unawaited(flush());
    }
  }

  Future<void> enqueue(
    OfflineActionType type,
    Map<String, dynamic> payload,
  ) async {
    final queue = _readQueue();
    queue.add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'type': type.name,
      'payload': payload,
      'createdAt': DateTime.now().toIso8601String(),
    });
    await _writeQueue(queue);
  }

  Future<int> flush() async {
    if (_isFlushing) return 0;
    final queue = _readQueue();
    if (queue.isEmpty) return 0;

    _isFlushing = true;
    int processed = 0;
    final remaining = <Map<String, dynamic>>[];
    bool networkDropped = false;

    try {
      for (int i = 0; i < queue.length; i++) {
        final item = queue[i];
        if (networkDropped) {
          remaining.add(item);
          continue;
        }
        try {
          await _dispatch(item);
          processed++;
        } on TimeoutException {
          networkDropped = true;
          remaining.add(item);
        } on SocketException {
          networkDropped = true;
          remaining.add(item);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️ [OfflineQueue] Dropping non-retryable action: $e');
          }
        }
      }
      await _writeQueue(remaining);
    } finally {
      _isFlushing = false;
    }

    return processed;
  }

  Future<void> _dispatch(Map<String, dynamic> item) async {
    final typeName = item['type'] as String?;
    final payload = Map<String, dynamic>.from(item['payload'] as Map);
    final accessToken = await AuthService.getAuthorizationToken();

    if (typeName == OfflineActionType.likeFood.name) {
      final userData = await AuthService.getUserData();
      final userDataDecoded = jsonDecode(userData ?? '{}');
      await _apiClient.post(
        Uri.parse("$_baseUrl/user/food/like"),
        headers: {
          'Content-type': 'application/json',
          'Authorization': 'JWT $accessToken',
        },
        body: jsonEncode({
          "food_id": payload['food_id'],
          "user_id": userDataDecoded['id'],
        }),
      );
    } else if (typeName == OfflineActionType.unlikeFood.name) {
      await _apiClient.delete(
        Uri.parse("$_baseUrl/user/food/unlike/${payload['food_id']}"),
        headers: {'Authorization': 'JWT $accessToken'},
      );
    } else if (typeName == OfflineActionType.createComment.name) {
      final userData = await AuthService.getUserData();
      final userDataDecoded = jsonDecode(userData ?? '{}');
      await _apiClient.post(
        Uri.parse('$_baseUrl/user/food/comment'),
        headers: {
          'Authorization': 'JWT $accessToken',
          'Content-type': 'application/json',
        },
        body: jsonEncode({
          "food_id": payload['food_id'],
          "comment": payload['comment'],
          "user_id": userDataDecoded['id'],
        }),
      );
    }
  }

  List<Map<String, dynamic>> _readQueue() {
    final raw = _storage.read(_storageKey);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }
    return <Map<String, dynamic>>[];
  }

  Future<void> _writeQueue(List<Map<String, dynamic>> queue) async {
    pendingCount.value = queue.length;
    await _storage.write(_storageKey, jsonEncode(queue));
  }
}
