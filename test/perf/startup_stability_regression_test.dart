import 'package:ethiochef/services/scheduled_notification_service.dart';
import 'package:ethiochef/utils/update_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Startup stability regression guards', () {
    test('UpdateManager.isVersionNewer handles malformed and build-suffixed versions safely', () {
      final manager = UpdateManager();

      expect(manager.isVersionNewer('4.0.26', '4.0.30'), isTrue);
      expect(manager.isVersionNewer('4.0.30+99', '4.0.31'), isTrue);
      expect(manager.isVersionNewer('4.0.30', '1.0.0'), isFalse);

      // Previously threw FormatException via int.parse on "null" or empty strings
      expect(manager.isVersionNewer('4.0.30', 'null'), isFalse);
      expect(manager.isVersionNewer('4.0.30', ''), isFalse);
      expect(manager.isVersionNewer('invalid', '4.0.30'), isFalse);
      expect(manager.isVersionNewer('4.0.30', 'abc.def'), isFalse);
    });

    test('UpdateManager.checkForUpdate never throws on platform/channel failure', () async {
      final manager = UpdateManager();
      final status = await manager.checkForUpdate();
      expect(status, equals(UpdateManager.statusNoUpdate));
    });

    testWidgets('Notification background and select handlers tolerate null payload and null navigator context', (tester) async {
      backGroundhandler(
        const NotificationResponse(
          notificationResponseType: NotificationResponseType.selectedNotification,
          payload: null,
        ),
      );

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final context = tester.element(find.byType(SizedBox));
      onSelectNotification(null, context);
      onSelectNotification('', context);
    });
  });
}
