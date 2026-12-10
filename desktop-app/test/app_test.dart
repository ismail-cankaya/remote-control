import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';

void main() {
  testWidgets('uygulama Türkçe Cihazlar ekranıyla açılır', (t) async {
    await t.pumpWidget(const RcDesktopApp());
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
  });

  test('rc_core bağlı: protokol sürümü 1', () {
    expect(kProtocolVersion, 1);
  });
}
