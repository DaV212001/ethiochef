import 'package:flutter_test/flutter_test.dart';
import 'package:ethiochef/models/food.dart';

void main() {
  test('Food.parseVideoUrl tests', () {
    print('Testing Food.parseVideoUrl:');

    // Case 1: Backend sends "0" (e.g. food 397 ክሬም ካራሜል)
    expect(Food.parseVideoUrl("0"), isNull);
    expect(Food.parseVideoUrl(0), isNull);
    expect(Food.parseVideoUrl(" 0 "), isNull);

    // Case 2: Backend sends null or falsy
    expect(Food.parseVideoUrl(null), isNull);
    expect(Food.parseVideoUrl(""), isNull);
    expect(Food.parseVideoUrl("null"), isNull);
    expect(Food.parseVideoUrl("false"), isNull);
    expect(Food.parseVideoUrl("none"), isNull);
    expect(Food.parseVideoUrl("undefined"), isNull);

    // Case 3: Backend sends a PDF URL (suspected by user)
    expect(Food.parseVideoUrl("recipe.pdf"), isNull);
    expect(Food.parseVideoUrl("https://api.ethiochef.com/doc.pdf"), isNull);
    expect(Food.parseVideoUrl("https://api.ethiochef.com/doc.pdf?dl=1"), isNull);
    expect(Food.parseVideoUrl("https://www.ethiochef.com/0"), isNull);

    // Case 4: Non-video files (images, documents)
    expect(Food.parseVideoUrl("image.jpg"), isNull);
    expect(Food.parseVideoUrl("image.png"), isNull);
    expect(Food.parseVideoUrl("recipe.docx"), isNull);

    // Case 5: Valid YouTube URLs
    expect(Food.parseVideoUrl("https://youtu.be/bf9ZXAYJytw"), "https://youtu.be/bf9ZXAYJytw");
    expect(Food.parseVideoUrl("https://www.youtube.com/watch?v=4WqAHhDYUVM"), "https://www.youtube.com/watch?v=4WqAHhDYUVM");
    expect(Food.parseVideoUrl("bf9ZXAYJytw"), "https://www.youtube.com/watch?v=bf9ZXAYJytw");

    // Case 6: Valid relative and direct video files
    expect(Food.parseVideoUrl("/uploads/recipes/cooking.mp4"), "https://www.ethiochef.com/uploads/recipes/cooking.mp4");
    expect(Food.parseVideoUrl("uploads/recipes/cooking.mp4"), "https://www.ethiochef.com/uploads/recipes/cooking.mp4");

    print('ALL TESTS PASSED SUCCESSFULLY! 🎉');
  });
}
