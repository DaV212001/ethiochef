import 'dart:async';
import 'dart:ui';

import 'package:ethiochef/controllers/home_controller.dart';
import 'package:ethiochef/main.dart' as app;
import 'package:ethiochef/services/ad_service.dart';
import 'package:ethiochef/services/api_client.dart';
import 'package:ethiochef/services/firsebase_service.dart';
import 'package:ethiochef/utils/constants.dart';
import 'package:ethiochef/widgets/category/category_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';

Future<void> pumpRealTime(WidgetTester tester, Duration duration) async {
  const step = Duration(milliseconds: 200);
  final steps = (duration.inMilliseconds / step.inMilliseconds).ceil();
  for (int i = 0; i < steps; i++) {
    await Future.delayed(step);
    await tester.pump();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Device Performance Benchmark on TECNO KJ6', (
    WidgetTester tester,
  ) async {
    AdService.skipAppOpenAds = true;
    FirebaseService.skipPermissionRequest = true;

    final List<FrameTiming> recordedTimings = [];
    void timingsCallback(List<FrameTiming> timings) {
      recordedTimings.addAll(timings);
    }

    SchedulerBinding.instance.addTimingsCallback(timingsCallback);

    // 1. Measure app.main() + first frame
    final swStartup = Stopwatch()..start();
    app.main();
    await tester.pump();
    swStartup.stop();
    debugPrint(
      '[DEVICE_BENCH][STARTUP] app.main() + first pump: ${swStartup.elapsedMilliseconds}ms',
    );

    // 2. Wait for HomeScreen / HomeController data to render (up to 20s)
    final swHomeReady = Stopwatch()..start();
    bool homeReady = false;
    for (int i = 0; i < 100; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
      await tester.pump();
      if (find.byType(CategoryCard).evaluate().isNotEmpty) {
        homeReady = true;
        break;
      }
      if (Get.isRegistered<HomeController>()) {
        final hc = Get.find<HomeController>();
        if (!hc.isLoading.value && hc.categories.isNotEmpty) {
          await tester.pump();
          if (find.byType(CategoryCard).evaluate().isNotEmpty) {
            homeReady = true;
            break;
          }
        }
      }
    }
    swHomeReady.stop();
    debugPrint(
      '[DEVICE_BENCH][HOME_TTI] Home content ready=$homeReady in ${swHomeReady.elapsedMilliseconds}ms (from app.main)',
    );

    // 3. Measure live vertical scroll frame timings on HomeScreen
    recordedTimings.clear();
    final scrollables = find.byType(CustomScrollView);
    if (scrollables.evaluate().isNotEmpty) {
      final center = tester.getCenter(scrollables.first);
      for (int drag = 0; drag < 4; drag++) {
        final gesture = await tester.startGesture(center);
        for (int step = 0; step < 12; step++) {
          await gesture.moveBy(const Offset(0, -45));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await pumpRealTime(tester, const Duration(milliseconds: 300));
      }
    }

    // 4. Measure live ApiClient pooled GET (cold vs warm keep-alive)
    int? coldApiMs;
    int? warmApiMs;
    try {
      final uri = Uri.parse(
        '${Constants.url}/user/category?limit=50&lang=en',
      );
      final swCold = Stopwatch()..start();
      final r1 = await ApiClient.instance.get(uri, deduplicate: false);
      swCold.stop();
      coldApiMs = swCold.elapsedMilliseconds;

      final swWarm = Stopwatch()..start();
      final r2 = await ApiClient.instance.get(uri, deduplicate: false);
      swWarm.stop();
      warmApiMs = swWarm.elapsedMilliseconds;

      debugPrint(
        '[DEVICE_BENCH][LIVE_API] GET /user/category?limit=50 -> status=${r1.statusCode}/${r2.statusCode}, 1st=${coldApiMs}ms, 2nd(keep-alive)=${warmApiMs}ms',
      );
    } catch (e) {
      debugPrint('[DEVICE_BENCH][LIVE_API] Live API call error: $e');
    }

    SchedulerBinding.instance.removeTimingsCallback(timingsCallback);

    // Compute frame timing statistics
    if (recordedTimings.isNotEmpty) {
      final buildMs =
          recordedTimings
              .map((t) => t.buildDuration.inMicroseconds / 1000.0)
              .toList()
            ..sort();
      final rasterMs =
          recordedTimings
              .map((t) => t.rasterDuration.inMicroseconds / 1000.0)
              .toList()
            ..sort();
      final totalMs =
          recordedTimings
              .map((t) => t.totalSpan.inMicroseconds / 1000.0)
              .toList()
            ..sort();

      double avg(List<double> xs) =>
          xs.reduce((a, b) => a + b) / xs.length;
      double p95(List<double> xs) =>
          xs[((xs.length - 1) * 0.95).round()];

      final jank16 = totalMs.where((ms) => ms > 16.67).length;
      final jank33 = totalMs.where((ms) => ms > 33.33).length;

      debugPrint(
        '[DEVICE_BENCH][FRAMES] count=${recordedTimings.length} | '
        'build avg=${avg(buildMs).toStringAsFixed(2)}ms p95=${p95(buildMs).toStringAsFixed(2)}ms | '
        'raster avg=${avg(rasterMs).toStringAsFixed(2)}ms p95=${p95(rasterMs).toStringAsFixed(2)}ms | '
        'total p95=${p95(totalMs).toStringAsFixed(2)}ms | '
        'jank(>16.6ms)=$jank16, severe(>33.3ms)=$jank33',
      );
    } else {
      debugPrint('[DEVICE_BENCH][FRAMES] No frame timings captured during scroll.');
    }

    expect(swStartup.elapsedMilliseconds, greaterThan(0));
  });
}
