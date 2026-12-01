import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/language.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';

class MealService {
  static const int _homeMealLimit = 20;

  Future<List<dynamic>> _fetchMealType(String mealPath, String label) async {
    try {
      final accessToken = await AuthService.getAuthorizationToken();
      final response = await ApiClient.instance.get(
        Uri.parse(
          '${Constants.url}/user/food/$mealPath?limit=$_homeMealLimit&lang=${Language.getLocaleCode()}',
        ),
        headers: {'Authorization': 'JWT $accessToken'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['data'] as List<dynamic>;
      } else {
        throw Exception(response.statusCode.toString());
      }
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Failed to fetch $label: $error\n$stackTrace');
      }
      throw Exception('Failed to fetch $label: $error');
    }
  }

  Future<List<dynamic>> fetchAllBreakfast() =>
      _fetchMealType('breakfast', 'breakfast');

  Future<List<dynamic>> fetchAllLunch() => _fetchMealType('lunch', 'lunch');

  Future<List<dynamic>> fetchAllSuper() => _fetchMealType('supper', 'supper');

  Future<List<dynamic>> fetchAllDinner() => _fetchMealType('dinner', 'dinner');
}
