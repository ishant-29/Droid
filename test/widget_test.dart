import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:droid/app.dart';
import 'package:droid/core/constants/app_constants.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ProviderScope(child: LocalShareApp()));

    // Verify that the Home Screen is loaded
    expect(find.text(AppConstants.appName), findsOneWidget);
  });
}
