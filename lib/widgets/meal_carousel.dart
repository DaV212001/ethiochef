import '../models/food.dart';
import '../widgets/category/category_card.dart';
import '../widgets/category/food_card.dart';
import '../widgets/home/image_food_card.dart';
import '../widgets/meal_card.dart';
import 'package:flutter/material.dart';


class MealCarousel extends StatelessWidget {
  final List<Food> breakfast;
  final List<Food> lunch;
  final List<Food> superMeal;
  final List<Food> dinner;
  final int type;
  const MealCarousel({
  super.key,
    required this.type,
  required this.breakfast,
  required this.lunch,
  required this.superMeal,
  required this.dinner});

  @override
  Widget build(BuildContext context) {
    double height = 220;
    double width = 175;

    return Container(
      height: height,
      child: ListView.builder(
          physics: BouncingScrollPhysics(),
          shrinkWrap: true,
          scrollDirection: Axis.horizontal,
          itemExtent: width,
          itemCount:
          type == 1?breakfast.length:
          type == 2?lunch.length:
          type == 3?superMeal.length:
          dinner.length,
          itemBuilder: (BuildContext context, int index) {
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.0),
              child: buildFoodCard(
                  food: type == 1?breakfast[index]:
                  type == 2?lunch[index]:
                  type == 3?superMeal[index]:
                  dinner[index]
              ),
            );
          }
      ),
    );
  }
  Widget buildFoodCard({required Food food}) {
    return RepaintBoundary(
      child: CategoryCard(food: food, boundedHeight: true),
    );
  }
    // if(type == ImageFoodCard.foodCardType){
    //   return ImageFoodCard(food: food);
    // }
    // else if(type == ImageHeadFoodCard.foodCardType){
    //   return ImageHeadFoodCard(food: food);
    // } else {
    //   return FoodCard(food: food);
    // }
  }
}
