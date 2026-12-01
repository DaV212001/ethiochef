import 'dart:convert';

import '../models/notification.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';

class NotificationService {
  Future<List<NotificationData>> fetchNotifications() async {
    final accessToken = await AuthService.getAuthorizationToken();
    final response = await ApiClient.instance.get(
      Uri.parse('${Constants.url}/user/notifications/'),
      headers: {'Authorization': 'JWT $accessToken'},
    );
    if (response.statusCode == 200) {
      final Map<String, dynamic> jsonData = json.decode(response.body);
      final List<dynamic> products = jsonData["data"];
      return products
          .map((notification) => NotificationData.fromJson(notification))
          .toList();
    } else {
      throw Exception(response.statusCode.toString());
    }
  }

  void markAllNotificationAsRead() async {
    final accessToken = await AuthService.getAuthorizationToken();
    final response = await ApiClient.instance.post(
      Uri.parse('${Constants.url}/user/notifications/read'),
      headers: {'Authorization': 'JWT $accessToken'},
    );
    if (response.statusCode != 200) {
      throw Exception(response.statusCode.toString());
    }
  }

  void markNotificationAsRead(int id) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final response = await ApiClient.instance.delete(
      Uri.parse('${Constants.url}/user/notifications/read/$id'),
      headers: {'Authorization': 'JWT $accessToken'},
    );
    if (response.statusCode != 200) {
      throw Exception(response.statusCode.toString());
    }
  }

  Future<int> getNumberOfUnreadNotification() async {
    return 5;
  }
}
