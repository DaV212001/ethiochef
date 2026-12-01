import 'dart:convert';

import '../models/language.dart';
import '../utils/constants.dart';
import 'api_client.dart';

class CategoryService {
  Future<List<dynamic>> fetchCategories() async {
    final response = await ApiClient.instance.get(
      Uri.parse(
        '${Constants.url}/user/category?limit=50&lang=${Language.getLocaleCode()}',
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body)['data'] as List<dynamic>;
    } else {
      throw Exception(response.statusCode.toString());
    }
  }
}
