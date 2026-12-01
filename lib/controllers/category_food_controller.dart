import 'package:ethiochef/controllers/theme_mode_controller.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../models/food.dart';
import '../services/food_service.dart';

class CategoryFoodController extends GetxController {
  CategoryFoodController({FoodService? foodService})
    : _foodService = foodService ?? FoodService();

  final FoodService _foodService;
  final Map<int, PagingController<int, Food>> _controllers = {};
  int? categoryId;

  PagingController<int, Food> get pagingController =>
      controllerFor(categoryId ?? 0);

  /// Returns the cached [PagingController] for [catId], creating it only on
  /// first visit so switching back to a previously loaded category never reloads.
  PagingController<int, Food> controllerFor(int catId) {
    return _controllers.putIfAbsent(catId, () {
      final ctrl = PagingController<int, Food>(firstPageKey: 1);
      ctrl.addPageRequestListener((pageKey) {
        if (catId > 0) {
          fetchPage(catId, pageKey, ctrl);
        }
      });
      return ctrl;
    });
  }

  @override
  void onInit() {
    super.onInit();
    ever(ThemeModeController.languageCode, (_) {
      clearAllCaches();
    });
  }

  Future<void> fetchPage(
    int targetCategoryId,
    int pageKey,
    PagingController<int, Food> targetController,
  ) async {
    try {
      final response = await _foodService.fetchFoodByCategoryIdPaginated(
        targetCategoryId,
        pageKey,
      );
      final List<dynamic> foodListJson = response['data'] ?? [];
      final List<Food> newItems = foodListJson
          .map((json) => Food.fromJson(json))
          .toList();

      final dynamic nextPage = response['next_page'];
      final bool isLastPage =
          nextPage == null ||
          nextPage == 0 ||
          (nextPage is bool && nextPage == false);

      if (isLastPage) {
        targetController.appendLastPage(newItems);
      } else {
        targetController.appendPage(newItems, pageKey + 1);
      }
    } catch (error) {
      targetController.error = error;
    }
  }

  void changeCategory(int newCategoryId) {
    if (categoryId == newCategoryId) return;
    categoryId = newCategoryId;
    controllerFor(newCategoryId);
  }

  void refreshData() {
    if (categoryId != null && _controllers.containsKey(categoryId)) {
      _controllers[categoryId]!.refresh();
    }
  }

  void clearAllCaches() {
    for (final ctrl in _controllers.values) {
      ctrl.refresh();
    }
  }

  @override
  void onClose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    _controllers.clear();
    super.onClose();
  }
}
