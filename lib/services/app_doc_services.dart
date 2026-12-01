import 'dart:convert';

import '../models/faqs.dart';
import '../models/privacy_policies.dart';
import '../models/terms_and_conditions.dart';
import '../utils/constants.dart';
import 'api_client.dart';

class AppDocServices {
  Future<List<FAQ>> fetchFaqs() async {
    final response = await ApiClient.instance.get(
      Uri.parse("${Constants.url}/user/faq"),
    );
    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      final faqsData = jsonData['data'] as List;
      return faqsData.map((d) => FAQ.fromJson(d)).toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<List<PrivacyPolicy>> fetchPrivacyPolicies() async {
    final response = await ApiClient.instance.get(
      Uri.parse("${Constants.url}/user/privacy"),
    );
    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      final privacyPoliciesData = jsonData['data'] as List;
      return privacyPoliciesData
          .map((d) => PrivacyPolicy.fromJson(d))
          .toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<List<TermsAndConditions>> fetchTermsAndConditions() async {
    final response = await ApiClient.instance.get(
      Uri.parse("${Constants.url}/user/term"),
    );
    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      final termsAndConditionsData = jsonData['data'] as List;
      return termsAndConditionsData
          .map((d) => TermsAndConditions.fromJson(d))
          .toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }
}
