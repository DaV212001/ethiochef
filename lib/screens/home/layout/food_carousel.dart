import 'package:carousel_slider/carousel_controller.dart' as c;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';

import '../../../models/food.dart';
import '../../../services/food_service.dart';
import '../../../utils/screen_utils.dart';
import '../../../widgets/category/category_card.dart';
import '../../../widgets/error_card.dart';
import '../../../widgets/main_button.dart';
import '../../../widgets/shimmer_box.dart';

class FoodCarousel extends StatefulWidget {
  final int categoryId;

  const FoodCarousel({super.key, required this.categoryId});

  @override
  State<FoodCarousel> createState() => _FoodCarouselState();
}

class _FoodCarouselState extends State<FoodCarousel> {
  Future<List<Food>>? _future;
  List<Food>? _cachedInitial;
  final c.CarouselSliderController carouselController =
      c.CarouselSliderController();
  int currentIndex = 0;

  @override
  void initState() {
    super.initState();
    final cached = FoodService().getCachedFoodByCategoryId(widget.categoryId);
    if (cached != null) {
      cached.removeWhere(
        (element) => element.name == null || element.name == "null",
      );
      _cachedInitial = cached;
    }
    _future = fetchData();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<List<Food>> fetchData() async {
    final foodService = FoodService();
    final subCategoryData = await foodService.fetchFoodByCategoryId(
      widget.categoryId,
    );
    subCategoryData.removeWhere(
      (element) => element.name == null || element.name == "null",
    );
    return subCategoryData;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Food>>(
      initialData: _cachedInitial,
      future: _future,
      builder: (context, AsyncSnapshot<List<Food>> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const FoodCarouselSkeleton();
        }
        if (snapshot.hasError && !snapshot.hasData) {
          return Center(
            child: ErrorCard(
              isFood: true,
              errorType: snapshot.error.toString(),
              refresh: () {
                setState(() {
                  _future = fetchData();
                });
              },
            ),
          );
        }
        return buildFoodScreen(snapshot.data ?? const <Food>[]);
      },
    );
  }

  Widget buildFoodScreen(List<Food> food) {
    Widget buildButton() {
      return MainButton(
        width: 200.w,
        text: "refresh",
        onPress: () {
          setState(() {
            _future = fetchData();
          });
        }!,
      );
    }

    final bool isTablet = ScreenUtils.isTablet(context);
    ThemeData theme = Theme.of(context);
    if (food.length == 0) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              "assets/images/errors/empty_food.svg",
              width: isTablet ? 250.w : 300.w,
              height: isTablet ? 80.h : 80.h,
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 8.w),
              child: Text(
                "empty_food".tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: isTablet ? 18.sp : 20.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 8.w),
              child: Text(
                "no_food_in_this_category".tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.unselectedWidgetColor,
                  fontSize: isTablet ? 12.sp : 15.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            // SizedBox(height: 10.h),
            // buildButton()
          ],
        ),
      );
    }
    double height = 220;
    double width = 175;
    return Container(
      height: height,
      child: ListView.builder(
        physics: BouncingScrollPhysics(),
        shrinkWrap: true,
        scrollDirection: Axis.horizontal,
        itemExtent: width,
        itemCount: food.length,
        itemBuilder: (BuildContext context, int index) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: 4.w),
            child: CategoryCard(food: food[index]),
          );
        },
      ),
    );
  }
}
