import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phone_app_client/app.dart';

void main() {
  testWidgets('shows onboarding screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: PhoneApp()),
    );

    expect(find.text('Secure Chat'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });
}
