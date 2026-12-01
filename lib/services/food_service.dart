import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';

import '../models/food.dart';
import '../models/language.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';
import 'offline_action_queue.dart';

class FoodService {
  static const int _carouselLimit = 20;
  static final Map<String, List<Food>> _categorySessionCache = {};
  static final Map<String, Food> _foodDetailSessionCache = {};
  final GetStorage _storage = GetStorage();

  Future<List<Food>> fetchAllFood() async {
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/food?limit=100&lang=${Language.getLocaleCode()}',
      ),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final List<dynamic> foodList = data['data'];
      return foodList.map((json) => Food.fromJson(json)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<List<Food>> fetchFoodBySubCategoryId(int subCategoryId) async {
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/food/sub-category/$subCategoryId?limit=50&lang=${Language.getLocaleCode()}',
      ),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final List<dynamic> foodList = data['data'];
      return foodList.map((json) => Food.fromJson(json)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<Map<String, dynamic>> fetchFoodByCategoryIdPaginated(
    int categoryId,
    int pageKey,
  ) async {
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/food/category/$categoryId?page=$pageKey&limit=15&lang=${Language.getLocaleCode()}',
      ),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  /// Returns cached category foods immediately if available (memory or disk).
  List<Food>? getCachedFoodByCategoryId(int categoryId) {
    final lang = Language.getLocaleCode();
    final key = 'cat_foods_${categoryId}_$lang';
    final mem = _categorySessionCache[key];
    if (mem != null && mem.isNotEmpty) {
      return List<Food>.from(mem);
    }
    final cached = _storage.read(key);
    if (cached is String && cached.isNotEmpty) {
      try {
        final List<dynamic> foodList = jsonDecode(cached);
        final parsed = foodList.map((json) => Food.fromJson(json)).toList();
        _categorySessionCache[key] = parsed;
        return List<Food>.from(parsed);
      } catch (_) {}
    }
    return null;
  }

  Future<List<Food>> fetchFoodByCategoryId(
    int categoryId, {
    bool forceRefresh = false,
  }) async {
    final lang = Language.getLocaleCode();
    final cacheKey = 'cat_foods_${categoryId}_$lang';
    if (!forceRefresh && _categorySessionCache.containsKey(cacheKey)) {
      return List<Food>.from(_categorySessionCache[cacheKey]!);
    }
    try {
      final response = await ApiClient.instance.get(
        Uri.parse(
          '${Constants.url}/user/food/category/$categoryId/?limit=$_carouselLimit&lang=$lang',
        ),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> foodList = data['data'];
        _storage.write(cacheKey, jsonEncode(foodList));
        final parsed = foodList.map((json) => Food.fromJson(json)).toList();
        _categorySessionCache[cacheKey] = parsed;
        return List<Food>.from(parsed);
      } else {
        throw Exception(response.statusCode.toString());
      }
    } catch (error) {
      final cached = getCachedFoodByCategoryId(categoryId);
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }
      rethrow;
    }
  }

  Future<Food> fetchFoodById(
    int foodId, {
    bool forceRefresh = false,
  }) async {
    final currentLocale = Language.getLocaleCode();
    final detailCacheKey = 'food_detail_${foodId}_$currentLocale';
    if (!forceRefresh && _foodDetailSessionCache.containsKey(detailCacheKey)) {
      return _foodDetailSessionCache[detailCacheKey]!;
    }
    try {
      final accessToken = await AuthService.getAuthorizationToken();
      final String? userData = await AuthService.getUserData();
      dynamic userId;
      if (userData != null && userData != "none" && userData.isNotEmpty) {
        try {
          final userDataDecoded = jsonDecode(userData);
          userId = userDataDecoded['id'];
        } catch (e) {
          if (kDebugMode) debugPrint("Error parsing userData: $e");
        }
      }
      final headers = <String, String>{};
      if (accessToken != null && accessToken != "none" && accessToken.isNotEmpty) {
        headers['Authorization'] = 'JWT $accessToken';
      }
      final targetUserId = userId ?? 1551;
      var response = await ApiClient.instance.get(
        Uri.parse(
          '${Constants.url}/user/food/$foodId?user_id=$targetUserId&lang=$currentLocale',
        ),
        headers: headers,
      );

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (e) {
        data = null;
      }

      // Fallback between 'am' and 'en' if a recipe only exists in one locale
      if (response.statusCode != 200 || data == null || data['data'] == null) {
        final fallbackLocale = currentLocale == 'am' ? 'en' : 'am';
        try {
          final fallbackResponse = await ApiClient.instance.get(
            Uri.parse(
              '${Constants.url}/user/food/$foodId?user_id=$targetUserId&lang=$fallbackLocale',
            ),
            headers: headers,
          );
          if (fallbackResponse.statusCode == 200) {
            final fallbackData = jsonDecode(fallbackResponse.body);
            if (fallbackData != null && fallbackData['data'] != null) {
              data = fallbackData;
              response = fallbackResponse;
            }
          }
        } catch (e) {
          if (kDebugMode) debugPrint("Fallback to '$fallbackLocale' failed: $e");
        }
      }

      if (response.statusCode == 200 && data != null && data['data'] != null) {
        final foodData = Map<String, dynamic>.from(data['data'] as Map);
        _storage.write(detailCacheKey, jsonEncode(foodData));
        final parsed = Food.fromSingleFoodJson(foodData);
        _foodDetailSessionCache[detailCacheKey] = parsed;
        return parsed;
      } else {
        throw Exception(response.statusCode.toString());
      }
    } catch (error, s) {
      final cached = _storage.read(detailCacheKey);
      if (cached is String && cached.isNotEmpty) {
        try {
          final parsed = Food.fromSingleFoodJson(
            Map<String, dynamic>.from(jsonDecode(cached) as Map),
          );
          _foodDetailSessionCache[detailCacheKey] = parsed;
          return parsed;
        } catch (_) {}
      }
      if (kDebugMode) Logger().t(error, stackTrace: s);
      rethrow;
    }
  }

  Future<List<Food>> fetchFoodBySearch(String query, int pageKey) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final headers = <String, String>{};
    if (accessToken != null && accessToken != "none" && accessToken.isNotEmpty) {
      headers['Authorization'] = 'JWT $accessToken';
    }
    final response = await ApiClient.instance.post(
      Uri.parse(
        '${Constants.url}/user/food/search-food?limit=50&lang=${Language.getLocaleCode()}',
      ),
      headers: headers,
      body: {"context": query},
    );
    if (response.statusCode == 200) {
      final Map<String, dynamic> jsonData = json.decode(response.body);
      final List<dynamic> products = jsonData["data"];
      return products.map((food) => Food.fromCommentJson(food)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<http.Response> likeFood(int foodId) async {
    if (ApiClient.instance.isOffline.value) {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.likeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    }
    try {
      final accessToken = await AuthService.getAuthorizationToken();
      final String? userData = await AuthService.getUserData();
      final userDataDecoded = jsonDecode(userData ?? '');
      final requestBody = jsonEncode({
        "food_id": foodId,
        "user_id": userDataDecoded['id'],
      });
      return await ApiClient.instance.post(
        Uri.parse("${Constants.url}/user/food/like"),
        headers: {
          'Content-type': 'application/json',
          'Authorization': 'JWT $accessToken',
        },
        body: requestBody,
      );
    } on TimeoutException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.likeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    } on SocketException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.likeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    }
  }

  Future<http.Response> unLikeFood(int foodId) async {
    if (ApiClient.instance.isOffline.value) {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.unlikeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    }
    try {
      final accessToken = await AuthService.getAuthorizationToken();
      return await ApiClient.instance.delete(
        Uri.parse("${Constants.url}/user/food/unlike/$foodId"),
        headers: {'Authorization': 'JWT $accessToken'},
      );
    } on TimeoutException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.unlikeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    } on SocketException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.unlikeFood,
        {'food_id': foodId},
      );
      return http.Response('{"queued":true}', 202);
    }
  }
}
