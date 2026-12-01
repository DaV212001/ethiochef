import 'dart:convert';

import '../utils/constants.dart';
import 'api_client.dart';

class PromotionService {
  Future<List<dynamic>> fetchPromotions() async {
    final response = await ApiClient.instance.get(
      Uri.parse('${Constants.url}/user/promotion'),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['data'] as List<dynamic>;
    } else {
      throw Exception('Failed to fetch promotions');
    }
  }

  Future<List<dynamic>> fetchSecondLevelPromotions() async {
    final response = await ApiClient.instance.get(
      Uri.parse('${Constants.url}/user/second-level-promotion'),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['data'] as List<dynamic>;
    } else {
      throw Exception('Failed to fetch second level promotions');
    }
  }
}
