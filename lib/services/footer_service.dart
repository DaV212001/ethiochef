import 'dart:convert';

import '../models/footer_data.dart';
import '../utils/constants.dart';
import 'api_client.dart';

class FooterService {
  Future<FooterData> getFooterData() async {
    final response = await ApiClient.instance.get(
      Uri.parse("${Constants.url}/user/footer"),
      headers: {"Content-type": "application/json"},
    );
    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      return FooterData.fromJson(jsonData["data"]);
    } else {
      throw Exception(response.statusCode.toString());
    }
  }
}
