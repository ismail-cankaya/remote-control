import 'package:flutter_test/flutter_test.dart';
import 'package:rc_mobile/app.dart';

void main() {
  testWidgets('uygulama Türkçe Cihazlar ekranıyla açılır', (t) async {
    await t.pumpWidget(const RcMobileApp());
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
  });
}
