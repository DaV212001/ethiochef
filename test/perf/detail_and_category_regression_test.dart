import 'dart:io';

import 'package:ethiochef/config/storage_config.dart';
import 'package:ethiochef/controllers/category_food_controller.dart';
import 'package:ethiochef/models/food.dart';
import 'package:ethiochef/screens/category/layout/vertical_food_list.dart';
import 'package:ethiochef/services/ad_service.dart';
import 'package:ethiochef/services/food_service.dart';
import 'package:fast_cached_network_image/fast_cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFoodService extends FoodService {
  final Map<int, int> fetchCounts = {};

  @override
  Future<Map<String, dynamic>> fetchFoodByCategoryIdPaginated(
    int categoryId,
    int pageKey,
  ) async {
    fetchCounts[categoryId] = (fetchCounts[categoryId] ?? 0) + 1;
    return {
      'data': [
        {
          'id': categoryId * 100 + pageKey,
          'subcategories_id': 1,
          'category_id': categoryId,
          'name': {'en': 'Dish $categoryId-$pageKey', 'am': 'ምግብ $categoryId'},
          'description': {'en': 'Desc', 'am': 'መግለጫ'},
          'image': '/public_html/uploads/test.webp',
          'meal_time': {'breakfast': true, 'lunch': false, 'super': false, 'dinner': false},
          'cooking_time': 20,
          'serving': 2,
          'likes': [],
          'comments': [],
          'created_at': '2026-01-01T00:00:00.000Z',
          'updated_at': '2026-01-01T00:00:00.000Z',
        },
      ],
      'next_page': null,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'language': 'am'});
    await ConfigPreference.init();
    tempDir = Directory.systemTemp.createTempSync('ethiochef_reg_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => tempDir.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/google_mobile_ads'),
          (MethodCall methodCall) async => null,
        );
    await FastCachedImageConfig.init(
      subDir: tempDir.path,
      clearCacheAfter: const Duration(days: 1),
    );
    Get.put(AdService()..adsEnabled.value = false);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('Recipe Detail Parsing Regression (Amharic & Null Safety)', () {
    test('Food.fromSingleFoodJson parses Amharic response and edge-case nulls cleanly', () {
      // Mirrors live /user/food/459?lang=am response
      final amharicJson = {
        'id': 459,
        'subcategories-id': 3,
        'category_id': 5,
        'name': 'የቡላ ገንፎ በክትፎ',
        'description': 'የቡላ ገንፎ በክትፎ',
        'cooking_time': '',
        'serving': '4',
        'image': '/uploads/test.jpg',
        'video': '0',
        'steps': [
          {'step': 'ድስት ላይ ውሃ አድርጎ ማፍላት'},
          'ቀጥሎ ማማሰል',
        ],
        'ingredients': [
          {'ingredient': 'የተዘፈዘፈ ቡላ'},
          'ጨው',
        ],
        'likes': [],
        'similar_recipies': null,
      };

      final food = Food.fromSingleFoodJson(amharicJson);
      expect(food.id, equals(459));
      expect(food.name, equals('የቡላ ገንፎ በክትፎ'));
      expect(food.subcategoriesId, equals(3));
      expect(food.preparationTime, equals(0));
      expect(food.servings, equals(4));
      expect(food.stepsList?.length, equals(2));
      expect(food.ingredients?.length, equals(2));
      expect(food.related_recipe, isEmpty);
      expect(food.hasVideo, isFalse);
    });

    test('Food.fromSingleFoodJson handles null image, null meal_time, and Amharic-only related recipes', () {
      final edgeJson = {
        'id': '535',
        'category_id': '5',
        'name': {'am': 'የጉበትና ኩላሊት ጥብስ', 'en': null},
        'description': {'am': 'መግለጫ', 'en': null},
        'image': null,
        'meal_time': null,
        'steps': {'0': 'Step 1'},
        'ingredients': {'0': 'Ingredient 1'},
        'similar_recipies': [
          {
            'id': 10,
            'subcategories_id': 3,
            'category_id': 5,
            'name': {'am': 'ተዛማጅ ምግብ', 'en': null},
            'description': {'am': null, 'en': null},
            'image': null,
            'meal_time': null,
          },
        ],
      };

      final food = Food.fromSingleFoodJson(edgeJson);
      expect(food.id, equals(535));
      expect(food.name, equals('የጉበትና ኩላሊት ጥብስ'));
      expect(food.related_recipe?.length, equals(1));
      expect(food.related_recipe!.first.name, equals('ተዛማጅ ምግብ'));
    });
  });

  group('Category Caching Regression (No Reload on Tab Switch)', () {
    test('CategoryFoodController preserves loaded categories when switching back and forth', () async {
      final fakeService = _FakeFoodService();
      final controller = CategoryFoodController(foodService: fakeService);

      // 1. Load Category 1
      controller.changeCategory(1);
      final ctrl1 = controller.controllerFor(1);
      await controller.fetchPage(1, 1, ctrl1);
      expect(fakeService.fetchCounts[1], equals(1));
      expect(ctrl1.itemList?.length, equals(1));

      // 2. Switch to Category 2 and load it
      controller.changeCategory(2);
      final ctrl2 = controller.controllerFor(2);
      await controller.fetchPage(2, 1, ctrl2);
      expect(fakeService.fetchCounts[2], equals(1));
      expect(ctrl2.itemList?.length, equals(1));

      // 3. Switch back to Category 1 -> MUST reuse cached controller without reloading
      controller.changeCategory(1);
      final ctrl1Again = controller.controllerFor(1);
      expect(identical(ctrl1Again, ctrl1), isTrue);
      expect(ctrl1Again.itemList?.length, equals(1));
      expect(fakeService.fetchCounts[1], equals(1));

      // 4. Explicit refreshData() refreshes only current category
      controller.refreshData();
      expect(ctrl1Again.itemList, isNull);

      controller.onClose();
    });

    testWidgets('VerticalFoodList does not re-request page 1 when mounted with already-loaded PagingController', (
      WidgetTester tester,
    ) async {
      int pageRequests = 0;
      final pagingController = PagingController<int, Food>(firstPageKey: 1);
      pagingController.addPageRequestListener((_) {
        pageRequests++;
      });
      pagingController.appendLastPage([
        Food(
          id: 1,
          subcategoriesId: 1,
          categoryId: 5,
          name: 'Cached Food',
          description: 'Desc',
          mealTime: 1,
          thumbnail: 'https://www.ethiochef.com/uploads/test.webp',
        ),
      ]);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, __) => MaterialApp(
            home: Scaffold(
              body: VerticalFoodList(
                pagingController: pagingController,
                isSearchList: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(pageRequests, equals(0));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      pagingController.dispose();
    });
  });
}
