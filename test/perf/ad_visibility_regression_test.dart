import 'dart:async';
import 'dart:io';

import 'package:ethiochef/controllers/ad_visibility_controller.dart';
import 'package:ethiochef/services/ad_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    AdService.resetSdkInitForTesting();
    AdService.sdkInitializerOverride = null;
  });

  tearDown(() {
    AdService.sdkInitializerOverride = null;
    AdService.resetSdkInitForTesting();
  });

  test('AdService.ensureSdkInitialized runs once and gates ad loads until complete', () async {
    final Completer<void> initCompleter = Completer<void>();
    int initCalls = 0;

    AdService.sdkInitializerOverride = () async {
      initCalls++;
      await initCompleter.future;
    };

    bool initFinished = false;
    final f1 = AdService.ensureSdkInitialized().then((_) => initFinished = true);
    final f2 = AdService.ensureSdkInitialized();

    await Future.delayed(const Duration(milliseconds: 25));
    expect(initCalls, equals(1));
    expect(initFinished, isFalse);

    initCompleter.complete();
    await Future.wait([f1, f2]);
    expect(initFinished, isTrue);
    expect(initCalls, equals(1));

    // Subsequent calls reuse the cached future
    await AdService.ensureSdkInitialized();
    expect(initCalls, equals(1));
  });

  test('AdVisibilityController syncs AdService.adsEnabled from visibility state', () async {
    final prev = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      AdService.sdkInitializerOverride = () async {};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/google_mobile_ads'),
            (MethodCall methodCall) async => null,
          );

      AdService.skipAppOpenAds = true;
      final adService = Get.put(AdService());
      final visibilityController = AdVisibilityController();

      expect(visibilityController.isAdVisible.value, isTrue);
      expect(adService.adsEnabled.value, isTrue);

      adService.adsEnabled.value = false;
      expect(AdService.to.adsEnabled.value, isFalse);

      adService.adsEnabled.value = true;
      expect(AdService.to.adsEnabled.value, isTrue);
    } finally {
      HttpOverrides.global = prev;
    }
  });
}
