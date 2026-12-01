import 'dart:convert';

import '../models/language.dart';
import '../models/sub_category.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';

class SubCategoryService {
  Future<List<SubCategory>> fetchSubCategoriesByCategoryId(
    int categoryId,
  ) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/sub-category/category/$categoryId?limit=50&lang=${Language.getLocaleCode()}',
      ),
      headers: {'Authorization': 'JWT $accessToken'},
    );

    if (response.statusCode == 200) {
      final List<dynamic> responseData = jsonDecode(response.body)['data'];
      return responseData.map((json) => SubCategory.fromJson(json)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<List<SubCategory>> fetchAllSubCategories() async {
    final accessToken = await AuthService.getAuthorizationToken();
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/sub-category?limit=100&lang=${Language.getLocaleCode()}',
      ),
      headers: {'Authorization': 'JWT $accessToken'},
    );
    if (response.statusCode == 200) {
      final List<dynamic> responseData = jsonDecode(response.body)['data'];
      return responseData.map((json) => SubCategory.fromJson(json)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }
}