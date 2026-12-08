// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:emosense/app.dart';
import 'package:emosense/core/routers/app_routers.dart';
import 'package:emosense/core/constants/app_strings.dart';
import 'package:camera/camera.dart';

void main() {
  testWidgets('first launch shows the welcome page without a camera', (
    WidgetTester tester,
  ) async {
    final initialRoute = AppRoutes.initialRoute(
      hasAccount: false,
      isSignedIn: false,
    );
    await tester.pumpWidget(EmoSenseApp(initialRoute: initialRoute));

    expect(find.text(AppStrings.ctaStart), findsOneWidget);
    expect(find.byType(CameraPreview), findsNothing);
  });

  test('startup routes depend on saved account and active session', () {
    expect(
      AppRoutes.initialRoute(hasAccount: false, isSignedIn: false),
      AppRoutes.welcome,
    );
    expect(
      AppRoutes.initialRoute(hasAccount: true, isSignedIn: false),
      AppRoutes.login,
    );
    expect(
      AppRoutes.initialRoute(hasAccount: true, isSignedIn: true),
      AppRoutes.dashboard,
    );
  });

  testWidgets('user login route opens the user login page', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const EmoSenseApp(initialRoute: AppRoutes.login));
    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });

}
