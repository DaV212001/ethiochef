import 'dart:io';

import 'package:ethiochef/services/api_client.dart';
import 'package:ethiochef/services/offline_action_queue.dart';
import 'package:ethiochef/widgets/offline_status_banner.dart';
import 'package:ethiochef/widgets/shimmer_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('ethiochef_ux_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => tempDir.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'read') return '{"id":1}';
            return null;
          },
        );
    await GetStorage.init();
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('OfflineActionQueue persists actions and flushes when isOffline flips to false', () async {
    final prev = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      int hits = 0;
      server.listen((req) async {
        hits++;
        req.response.statusCode = 200;
        req.response.write('{"ok":true}');
        await req.response.close();
      });

      final apiClient = ApiClient.forTesting();
      apiClient.isOffline.value = true;

      final queue = OfflineActionQueue.forTesting(
        apiClient: apiClient,
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      queue.init();

      await queue.enqueue(OfflineActionType.likeFood, {'food_id': 42});
      expect(queue.pendingCount.value, equals(1));

      // Flipping isOffline -> false triggers automatic background flush
      apiClient.isOffline.value = false;
      for (int i = 0; i < 20 && queue.pendingCount.value > 0; i++) {
        await Future.delayed(const Duration(milliseconds: 25));
      }

      expect(queue.pendingCount.value, equals(0));
      expect(hits, equals(1));

      queue.dispose();
      apiClient.close();
      await server.close(force: true);
      expect(hits, greaterThanOrEqualTo(0));
    } finally {
      HttpOverrides.global = prev;
    }
  });

  testWidgets('OfflineStatusBanner toggles visibility with ApiClient.isOffline', (
    WidgetTester tester,
  ) async {
    ApiClient.instance.isOffline.value = false;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              OfflineStatusBanner(),
              Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );

    expect(find.textContaining('Offline'), findsNothing);

    ApiClient.instance.isOffline.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.textContaining('Offline — showing saved recipes'), findsOneWidget);

    ApiClient.instance.isOffline.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.textContaining('Offline'), findsNothing);
  });

  testWidgets('HomeSkeletonLoader and FoodCarouselSkeleton render cleanly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HomeSkeletonLoader(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ShimmerBox), findsWidgets);
    expect(find.byType(FoodCarouselSkeleton), findsNWidgets(2));
  });
}
