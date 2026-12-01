import 'dart:convert';

import '../models/competition.dart';
import '../models/language.dart';
import '../services/user_service.dart';
import '../utils/place_holder_data.dart';
import 'package:http/http.dart' as http;

import '../models/user.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';
class CompetitionService {
  Future<List<Competition>> fetchCompetitions() async {
    final accessToken = await AuthService.getAuthorizationToken();
    List<Competition>? competitionslist;
    try {
      final res = await ApiClient.instance.get(
        Uri.parse("${Constants.url}/user/contest/competiton"),
        headers: {
          'Authorization': 'JWT $accessToken',
          'Content-type': 'application/json',
        },
      );
      final data = jsonDecode(res.body);
      if (data['message'] == 'All user video get successful') {
        final categoriesData = data['data'] as List;
        competitionslist = categoriesData
            .map((categoryData) => Competition.fromJson(categoryData))
            .toList();
      } else {
        throw Exception('Unexpected message from API: ${data['message']}');
      }
    } catch (e) {
      throw Exception(e);
    }

    return competitionslist;
  }

  Future<http.Response> sendCompetitionVideo(
    String video_string,
    int competitionId,
  ) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final body = jsonEncode({
      "video": video_string,
      "contest_id": competitionId,
    });
    return ApiClient.instance.post(
      Uri.parse("${Constants.url}/user/contest/upload"),
      headers: {
        'Authorization': 'JWT $accessToken',
        'Content-type': 'application/json',
      },
      body: body,
    );
  }

  Future<http.Response>? likeCompetition(int id) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final requestBody = jsonEncode({"contest_id": id});
    final response = await ApiClient.instance.post(
      Uri.parse("${Constants.url}/user/contest/like"),
      headers: {
        'Content-type': 'application/json',
        'Authorization': 'JWT $accessToken',
      },
      body: requestBody,
    );
    final message = jsonDecode(response.body);
    if (response.statusCode != 200) {
      throw Exception('${response.statusCode}: ${message['message']}');
    }
    return response;
  }

  Future<http.Response>? unVoteContestant(int contestant_id) async {
    final response = await ApiClient.instance.post(
      Uri.parse("${Constants.url}/user/contest/unvote/$contestant_id"),
    );
    final message = jsonDecode(response.body);
    if (response.statusCode != 200) {
      throw Exception('${response.statusCode}: ${message['message']}');
    }
    return response;
  }

  Future<http.Response>? voteContestant(
    int contestant_id,
    int contest_id,
  ) async {
    final accessToken = await AuthService.getAuthorizationToken();
    final requestBody = jsonEncode({
      "contestant_id": contestant_id,
      "contest_id": contest_id,
    });
    final response = await ApiClient.instance.post(
      Uri.parse("${Constants.url}/user/contest/vote"),
      headers: {
        'Authorization': 'JWT $accessToken',
        'Content-type': 'application/json',
      },
      body: requestBody,
    );
    final message = jsonDecode(response.body);
    if (response.statusCode != 200) {
      throw Exception('${response.statusCode}: ${message['message']}');
    }
    return response;
  }

  ///I don't think the current response from this API is correct so this is a template to be fixed
  Future<Competition> getCompetitionUsingId(int id) async {
    final response = await ApiClient.instance.get(
      Uri.parse("${Constants.url}/user/contest/$id"),
    );
    final message = jsonDecode(response.body);
    if (response.statusCode != 200) {
      throw Exception('${response.statusCode}: ${message['message']}');
    }
    return Competition.fromJson(message['data']);
  }

    Future<List<Competition>?>? getCompetitionByUserId() async {
      List<Competition>? competitionslist;
      var access_token = await AuthService.getAuthorizationToken();
      UserService userserve = UserService();
      User user = await userserve.fetchLoggedInUser();
      try {
        final response = await http
            .get(
            Uri.parse(
                "${Constants.url}/user/contest/user/${user.id}"),
            headers: {
              'Authorization': 'JWT $access_token',
            });
        print(response.body);
        if (response.statusCode == 200) {
          final jsonData = json.decode(response.body);
          print("Competitions Retrieved ${jsonData['data']}");
          var competitionData = jsonData['data'] as List;
          competitionslist = competitionData.map((subscriptionPlansData) =>
              Competition.fromJson(subscriptionPlansData))
              .toList();
        }
        else {
          throw Exception(response.statusCode.toString());
        }
      } catch (error) {
        rethrow;
      }
      return competitionslist;
    }
}
