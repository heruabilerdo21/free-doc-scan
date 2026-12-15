import 'package:flutter_test/flutter_test.dart';

import 'package:free_doc_scan/main.dart';

void main() {
  testWidgets('FreeDocScanApp renders', (WidgetTester tester) async {
    await tester.pumpWidget(const FreeDocScanApp());
    expect(find.text('FreeDoc Scan'), findsOneWidget);
  });
}
