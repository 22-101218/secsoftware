import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mini_whatsapp_mobile/main.dart';

void main() {
  testWidgets('App boots and shows a loading indicator', (WidgetTester tester) async {
    await tester.pumpWidget(const SecureChatApp());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
