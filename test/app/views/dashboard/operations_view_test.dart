import 'package:cocoper_mobile/app/localization/localization.dart';
import 'package:cocoper_mobile/app/services/mobile_app_permissions.dart';
import 'package:cocoper_mobile/app/views/dashboard/operations_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  tearDown(MobileAppPermissions.clear);

  testWidgets('Operations does not show the removed Cash & Bank module', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(home: OperationsView()),
    );

    expect(find.text('Cash & Bank'), findsNothing);
  });

  testWidgets('Operations shows finance modules without read permission', (
    tester,
  ) async {
    MobileAppPermissions.current = const MobileAppPermissions(
      mobileAppLogin: true,
      mobileAppLabourAttendance: false,
      role: 'Worker',
    );

    await tester.pumpWidget(
      GetMaterialApp(
        translations: Localization(),
        locale: Localization.defaultLocale,
        home: const OperationsView(),
      ),
    );

    expect(find.text('Journal Entries'), findsOneWidget);
    expect(find.text('Petty Cash'), findsOneWidget);
  });
}
