import 'package:apex_void/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders fallback message and invokes onRetry once when tapped', (
    tester,
  ) async {
    var retryCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: ApexTheme.dark(),
        home: UnsupportedDeviceScreen(
          error: StateError('Vulkan missing'),
          onRetry: () => retryCount++,
        ),
      ),
    );

    expect(find.text('DEVICE NOT SUPPORTED'), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);

    await tester.tap(find.text('RETRY'));
    await tester.pump();

    expect(retryCount, 1);
  });
}
