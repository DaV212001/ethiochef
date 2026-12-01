import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ethiochef/config/storage_config.dart';
import 'package:ethiochef/models/category.dart';
import 'package:ethiochef/models/food.dart';
import 'package:ethiochef/models/promotion.dart';
import 'package:ethiochef/widgets/meal_carousel.dart';
import 'package:fast_cached_network_image/fast_cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:internet_connection_checker/internet_connection_checker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Baseline performance benchmark suite for EthioChef.
///
/// Run with:
///   flutter test test/perf/baseline_benchmark_test.dart -r expanded
///
/// Captures reproducible baseline metrics across:
///   1. JSON parsing, model mapping, and cache serialization (main isolate cost)
///   2. Simulated 2G/high-latency & hung/offline network behavior
///   3. Widget build, shrinkWrap vs lazy SliverList, and scroll frame timing
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempCacheDir;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await ConfigPreference.init();
    tempCacheDir = Directory.systemTemp.createTempSync('ethiochef_perf_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => tempCacheDir.path,
        );
    await FastCachedImageConfig.init(
      subDir: tempCacheDir.path,
      clearCacheAfter: const Duration(days: 1),
    );
  });

  tearDownAll(() async {
    try {
      if (tempCacheDir.existsSync()) {
        tempCacheDir.deleteSync(recursive: true);
      }
    } catch (_) {
      // Hive inside FastCachedImage may hold a file lock on Windows until process exit.
    }
  });

  group('1. Data Parsing & Cache Serialization Benchmarks', () {
    Map<String, dynamic> makeFoodJson(int id) => {
      'id': id,
      'subcategories_id': (id % 5) + 1,
      'category_id': (id % 12) + 1,
      'name': {'en': 'Doro Wat Special #$id', 'am': 'ዶሮ ወጥ #$id'},
      'description': {
        'en':
            'Traditional Ethiopian spicy chicken stew slow-cooked with berbere, niter kibbeh, and boiled eggs. Recipe variant #$id.',
        'am': 'ባህላዊ የኢትዮጵያ ዶሮ ወጥ #$id',
      },
      'image': '/public_html/uploads/foods/doro_wat_$id.webp',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
      'meal_time': {
        'breakfast': id % 4 == 0,
        'lunch': id % 4 == 1,
        'super': id % 4 == 2,
        'dinner': id % 4 == 3,
      },
      'cooking_time': 45,
      'serving': 4,
      'video': id % 3 == 0 ? 'https://youtu.be/dQw4w9WgXcQ' : null,
      'steps': [
        {'step': 'Slice onions finely and caramelize without oil.'},
        {'step': 'Add niter kibbeh and berbere, simmer for 20 minutes.'},
        {'step': 'Add chicken and cook until tender.'},
      ],
      'ingredients': [
        {'ingredient': 'Chicken 1kg'},
        {'ingredient': 'Red onions 4pcs'},
        {'ingredient': 'Berbere 3 tbsp'},
      ],
      'likes': [
        {'id': 1, 'user_id': 10, 'food_id': id},
      ],
      'comments': [],
      'next_page': 2,
      'prev_page': 0,
      'page': 1,
    };

    Map<String, dynamic> makeCategoryJson(int id) => {
      'id': id,
      'name': {'en': 'Category $id', 'am': 'ምድብ $id'},
      'description': {'en': 'Description $id', 'am': 'መግለጫ $id'},
      'image': '/public_html/uploads/categories/cat_$id.webp',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
      'page': 1,
    };

    Map<String, dynamic> makePromotionJson(int id) => {
      'id': id,
      'image': '/public_html/uploads/promotions/promo_$id.webp',
    };

    test('Benchmark: HomeController payload decode & model mapping (paginated vs current limit=1000)', () {
      // Paginated target: 4 x 20 = 80 foods, 12 categories, 6 promos
      final paginatedMealsRaw = jsonEncode(
        List.generate(20, (i) => makeFoodJson(i)),
      );
      // Typical large catalog: 4 x 250 = 1,000 foods
      final mediumMealsRaw = jsonEncode(
        List.generate(250, (i) => makeFoodJson(i)),
      );
      // Current ceiling (limit=1000 per meal type): 4 x 1,000 = 4,000 foods
      final ceilingMealsRaw = jsonEncode(
        List.generate(1000, (i) => makeFoodJson(i)),
      );

      final categoriesRaw = jsonEncode(
        List.generate(12, (i) => makeCategoryJson(i + 1)),
      );
      final promosRaw = jsonEncode(
        List.generate(6, (i) => makePromotionJson(i + 1)),
      );

      int measureDecodeAndMap(String mealJson, int mealTypes) {
        final sw = Stopwatch()..start();
        final List catList = jsonDecode(categoriesRaw);
        catList.map((e) => Category.fromJson(e)).toList();
        final List promoList = jsonDecode(promosRaw);
        promoList.map((e) => Promotion.fromJson(e)).toList();
        for (int t = 1; t <= mealTypes; t++) {
          final List raw = jsonDecode(mealJson);
          raw.map((e) => Food.fromMealJson(e, t, false)).toList();
        }
        sw.stop();
        return sw.elapsedMilliseconds;
      }

      // Warmup JIT
      measureDecodeAndMap(paginatedMealsRaw, 1);

      final paginatedMs = measureDecodeAndMap(paginatedMealsRaw, 4);
      final mediumMs = measureDecodeAndMap(mediumMealsRaw, 4);
      final ceilingMs = measureDecodeAndMap(ceilingMealsRaw, 4);

      final ceilingPayloadKb =
          (ceilingMealsRaw.length * 4 + categoriesRaw.length + promosRaw.length) /
          1024;
      final paginatedPayloadKb =
          (paginatedMealsRaw.length * 4 +
              categoriesRaw.length +
              promosRaw.length) /
          1024;

      debugPrint(
        '[BENCH][PARSE] Paginated (4x20=80 foods, ${paginatedPayloadKb.toStringAsFixed(1)} KB): ${paginatedMs}ms',
      );
      debugPrint(
        '[BENCH][PARSE] Medium    (4x250=1000 foods): ${mediumMs}ms',
      );
      debugPrint(
        '[BENCH][PARSE] Ceiling   (4x1000=4000 foods, ${ceilingPayloadKb.toStringAsFixed(1)} KB): ${ceilingMs}ms',
      );

      expect(paginatedMs, greaterThanOrEqualTo(0));
      expect(ceilingMs, greaterThanOrEqualTo(0));
    });

    test('Benchmark: GetStorage-style synchronous jsonEncode roundtrip on main isolate', () {
      final list250 = List.generate(250, (i) => makeFoodJson(i));
      final sw = Stopwatch()..start();
      for (int t = 0; t < 4; t++) {
        jsonEncode(list250);
      }
      sw.stop();
      debugPrint(
        '[BENCH][CACHE_WRITE] 4x250 jsonEncode sync on main isolate: ${sw.elapsedMilliseconds}ms',
      );
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(0));
    });
  });

  group('2. Low-Network, No-Network & Connection Check Benchmarks', () {
    Future<T> withRealHttp<T>(Future<T> Function() body) async {
      final prev = HttpOverrides.current;
      HttpOverrides.global = null;
      try {
        return await body();
      } finally {
        HttpOverrides.global = prev;
      }
    }

    test('Benchmark: Pooled IOClient vs unpooled IOClient per request under 150ms simulated 2G RTT', () async {
      await withRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest req) async {
          await Future.delayed(const Duration(milliseconds: 150));
          req.response.statusCode = 200;
          req.response.write('{"data":[]}');
          await req.response.close();
        });

        final uri = Uri.parse('http://127.0.0.1:${server.port}/api/test');

        // Pattern A: Current app pattern (new Client + TCP/HTTP connection per call)
        final swUnpooled = Stopwatch()..start();
        await Future.wait(
          List.generate(10, (_) async {
            final c = IOClient(HttpClient());
            try {
              await c.get(uri);
            } finally {
              c.close();
            }
          }),
        );
        swUnpooled.stop();

        // Pattern B: Single pooled IOClient (keep-alive connection reuse)
        final pooledClient = IOClient(HttpClient());
        // Warm up one keep-alive connection
        await pooledClient.get(uri);
        final swPooled = Stopwatch()..start();
        await Future.wait(List.generate(10, (_) => pooledClient.get(uri)));
        swPooled.stop();
        pooledClient.close();

        await server.close(force: true);

        debugPrint(
          '[BENCH][NET_2G] 10 parallel GETs (150ms RTT) unpooled: ${swUnpooled.elapsedMilliseconds}ms | pooled: ${swPooled.elapsedMilliseconds}ms',
        );
        expect(swUnpooled.elapsedMilliseconds, greaterThanOrEqualTo(140));
        expect(swPooled.elapsedMilliseconds, greaterThanOrEqualTo(140));
      });
    });

    test('Benchmark: Hung socket (no timeout vs bounded timeout)', () async {
      await withRealHttp(() async {
        final serverSocket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final acceptedSockets = <Socket>[];
        serverSocket.listen((socket) {
          // Accept TCP connection and intentionally never send a byte (simulates dead/captive network)
          acceptedSockets.add(socket);
        });

        final uri = Uri.parse('http://127.0.0.1:${serverSocket.port}/api/hung');
        final client = IOClient(HttpClient());

        // Current pattern: GET without timeout -> hangs past our 1000ms sentinel
        bool stalledWithoutTimeout = false;
        final swNoTimeout = Stopwatch()..start();
        try {
          await client.get(uri).timeout(const Duration(milliseconds: 1000));
        } on TimeoutException {
          stalledWithoutTimeout = true;
        }
        swNoTimeout.stop();

        // Target pattern: explicit 500ms/bounded timeout fast-fail
        bool failedFastWithTimeout = false;
        final swBounded = Stopwatch()..start();
        try {
          await client.get(uri).timeout(const Duration(milliseconds: 500));
        } on TimeoutException {
          failedFastWithTimeout = true;
        }
        swBounded.stop();

        client.close();
        for (final s in acceptedSockets) {
          s.destroy();
        }
        await serverSocket.close();

        debugPrint(
          '[BENCH][NET_HUNG] Without request timeout: stalled=$stalledWithoutTimeout at sentinel ${swNoTimeout.elapsedMilliseconds}ms (in prod hangs 60-120s OS TCP timeout)',
        );
        debugPrint(
          '[BENCH][NET_HUNG] With bounded timeout (500ms): failedFast=$failedFastWithTimeout in ${swBounded.elapsedMilliseconds}ms',
        );

        expect(stalledWithoutTimeout, isTrue);
        expect(failedFastWithTimeout, isTrue);
      });
    });

    test('Benchmark: InternetConnectionChecker per-call overhead (unreachable host)', () async {
      final checker = InternetConnectionChecker.createInstance(
        checkTimeout: const Duration(milliseconds: 400),
        addresses: [
          AddressCheckOptions(
            address: InternetAddress('192.0.2.1'),
            port: 53,
            timeout: const Duration(milliseconds: 400),
          ),
        ],
      );

      final sw = Stopwatch()..start();
      final connected = await checker.hasConnection;
      sw.stop();

      debugPrint(
        '[BENCH][CONN_CHECK] Unreachable probe (400ms cap) took ${sw.elapsedMilliseconds}ms (connected=$connected). Production default checkTimeout is 10,000ms per API call!',
      );
      expect(connected, isFalse);
    });
  });

  group('3. Widget Build, ShrinkWrap & Scroll Frame Benchmarks', () {
    List<Food> makeFoods(int count) => List.generate(
      count,
      (i) => Food(
        id: i + 1,
        subcategoriesId: 1,
        categoryId: 1,
        name: 'Ethiopian Dish #$i',
        description: 'Delicious dish #$i',
        mealTime: 1,
        thumbnail: 'https://www.ethiochef.com/uploads/test_$i.webp',
        preparationTime: 30,
        servings: 2,
      ),
    );

    testWidgets('Benchmark: MealCarousel initial build & scroll with 20 vs 200 items', (
      WidgetTester tester,
    ) async {
      Future<Map<String, int>> runCarouselBench(int itemCount) async {
        final foods = makeFoods(itemCount);
        final swBuild = Stopwatch()..start();
        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, __) => MaterialApp(
              home: Scaffold(
                body: MealCarousel(
                  type: 1,
                  breakfast: foods,
                  lunch: const [],
                  superMeal: const [],
                  dinner: const [],
                ),
              ),
            ),
          ),
        );
        swBuild.stop();

        final swScroll = Stopwatch()..start();
        final listFinder = find.byType(ListView);
        await tester.drag(listFinder, const Offset(-600, 0));
        await tester.pump();
        swScroll.stop();

        return {
          'buildMs': swBuild.elapsedMilliseconds,
          'scrollMs': swScroll.elapsedMilliseconds,
        };
      }

      final res20 = await runCarouselBench(20);
      final res200 = await runCarouselBench(200);

      // Drain any Dio/FastCachedImage timers before test exit
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));

      debugPrint(
        '[BENCH][WIDGET] MealCarousel(20 items): build=${res20['buildMs']}ms, drag+pump=${res20['scrollMs']}ms',
      );
      debugPrint(
        '[BENCH][WIDGET] MealCarousel(200 items): build=${res200['buildMs']}ms, drag+pump=${res200['scrollMs']}ms',
      );
      expect(res20['buildMs'], greaterThanOrEqualTo(0));
    });

    testWidgets('Benchmark: shrinkWrap ListView inside CustomScrollView vs lazy SliverList.builder (15 categories)', (
      WidgetTester tester,
    ) async {
      int shrinkWrapBuilds = 0;
      int sliverBuilds = 0;

      // Pattern A: Current CategoryCarousel pattern (ListView.builder shrinkWrap: true inside SliverToBoxAdapter)
      final swShrink = Stopwatch()..start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 15,
                    itemBuilder: (context, index) {
                      shrinkWrapBuilds++;
                      return SizedBox(
                        height: 240,
                        child: Text('Category Section $index'),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      swShrink.stop();

      // Pattern B: Lazy SliverList.builder
      final swSliver = Stopwatch()..start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverList.builder(
                  itemCount: 15,
                  itemBuilder: (context, index) {
                    sliverBuilds++;
                    return SizedBox(
                      height: 240,
                      child: Text('Category Section $index'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
      swSliver.stop();

      debugPrint(
        '[BENCH][SLIVER] shrinkWrap (15 categories): built=$shrinkWrapBuilds/15 sections eagerly in ${swShrink.elapsedMilliseconds}ms',
      );
      debugPrint(
        '[BENCH][SLIVER] SliverList.builder (15 categories): built=$sliverBuilds/15 visible sections lazily in ${swSliver.elapsedMilliseconds}ms',
      );

      expect(shrinkWrapBuilds, equals(15));
      expect(sliverBuilds, lessThan(15));
    });
  });
}
