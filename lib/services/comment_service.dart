import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/comment.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';
import 'offline_action_queue.dart';

class CommentService {
  Future<List<Comments>> fetchComments(int food_id) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final headers = <String, String>{};
    if (accessToken != null && accessToken != "none" && accessToken.isNotEmpty) {
      headers['Authorization'] = 'JWT $accessToken';
    }
    try {
      final response = await ApiClient.instance.get(
        Uri.parse('${Constants.url}/user/food/comment/$food_id'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        final jsonData = json.decode(response.body);
        final List<dynamic> commentsData = jsonData['data'] ?? [];
        return commentsData.map((comment) => Comments.fromJson(comment)).toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint("Error fetching comments: $e");
      }
    }
    return <Comments>[];
  }

  Future<bool> createComment(int food_id, String comment) async {
    if (ApiClient.instance.isOffline.value) {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.createComment,
        {'food_id': food_id, 'comment': comment},
      );
      return true;
    }
    try {
      final userData = await AuthService.getUserData();
      final userDataJson = jsonDecode(userData!);
      final requestBody = jsonEncode({
        "food_id": food_id,
        "comment": comment,
        "user_id": userDataJson["id"],
      });
      final accessToken = await AuthService.getAuthorizationToken();
      final response = await ApiClient.instance.post(
        Uri.parse('${Constants.url}/user/food/comment'),
        headers: {
          'Authorization': 'JWT $accessToken',
          'Content-type': 'application/json',
        },
        body: requestBody,
      );
      if (response.statusCode == 200) {
        return true;
      }
    } on TimeoutException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.createComment,
        {'food_id': food_id, 'comment': comment},
      );
      return true;
    } on SocketException {
      await OfflineActionQueue.instance.enqueue(
        OfflineActionType.createComment,
        {'food_id': food_id, 'comment': comment},
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint("Error creating comment: $e");
      }
      return false;
    }
    return false;
  }

  Future<http.Response> updateComment(
    int comment_id,
    int food_id,
    String comment,
  ) async {
    final accessToken = await AuthService.getAuthorizationToken();
    return ApiClient.instance.put(
      Uri.parse('${Constants.url}/user/food/comment/$comment_id'),
      headers: {
        'Authorization': 'JWT $accessToken',
        'Content-type': 'application/json',
      },
      body: jsonEncode({"food_id": food_id, "comment": comment}),
    );
  }

  Future<http.Response> deleteComment(int food_id) async {
    final accessToken = await AuthService.getAuthorizationToken();
    return ApiClient.instance.delete(
      Uri.parse('${Constants.url}/user/food/comment/$food_id'),
      headers: {'Authorization': 'JWT $accessToken'},
    );
  }
}
