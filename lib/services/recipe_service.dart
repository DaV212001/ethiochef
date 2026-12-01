import 'dart:convert';

import 'package:http/http.dart' as http;
import '../models/recipe.dart';
import '../models/submitted_recipe.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'authorization_service.dart';

class RecipeService{
    Future<http.Response> createFood(Recipe recipe) async {
        final access_token = await AuthService.getAuthorizationToken();
        print(recipe);
        var request = http.MultipartRequest(
            'POST',
            Uri.parse("${Constants.url}/user/food-video/create"),
        );
        request.headers['Authorization'] = 'JWT $access_token';
        print(recipe.steps);
        String steps = jsonEncode(recipe.stepToCreate);
        String ingredient = jsonEncode(recipe.ingredientToCreate);
        request.fields['title'] = recipe.name!;
        request.fields['description'] = recipe.description!;
        request.fields['cooking_time'] = "0";
        request.fields['serving'] = "0";
        request.fields['steps'] = steps;
        request.fields['ingredients'] = ingredient;
        request.fields['video'] = recipe.videoUrl!;
            print("Uploading 3");
            var fileStream = http.ByteStream(recipe.image!.openRead());
            var length = await recipe.image?.length();

            var multipartFile = http.MultipartFile(
                'image',
                fileStream,
                length!,
                filename: recipe.image?.path.split('/').last,
            );
            print("Uploading 4");

            request.files.add(multipartFile);
            print("Uploading 5");


        print("Uploading 6");
        var response = await request.send();

        print("Uploading 7");
        var responseString = await response.stream.bytesToString();

        print("Response Body  == ${response.statusCode} == Response Body");
        print("Response Body  == $responseString == Response Body");

        return http.Response(responseString, response.statusCode);
    }
    Future<void> deleteUserFoodRecipe(int id) async {
      final accessToken = await AuthService.getAuthorizationToken();
      final response = await ApiClient.instance.post(
        Uri.parse('${Constants.url}/user/food-video/delete/$id'),
        headers: {'Authorization': 'JWT $accessToken'},
      );
      if (response.statusCode != 200) {
        throw Exception(response.statusCode.toString());
      }
    }

    Future<List<MySubmittedRecipe>> fetchDishes() async {
      final accessToken = await AuthService.getAuthorizationToken();
      final response = await ApiClient.instance.get(
        Uri.parse('${Constants.url}/user/food-video/'),
        headers: {'Authorization': 'JWT $accessToken'},
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonData = jsonDecode(response.body);
        final List<dynamic> dishesData = jsonData['data'];
        return dishesData
            .map((dishData) => MySubmittedRecipe.fromJson(dishData))
            .toList();
      } else {
        throw Exception('Failed to fetch dishes');
      }
    }

}