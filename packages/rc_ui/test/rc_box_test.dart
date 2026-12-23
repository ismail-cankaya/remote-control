import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  testWidgets('pasif kutu: neden yazılır, dokunma çalışmaz, okuyucuya kapalı', (
    t,
  ) async {
    final h = t.ensureSemantics();
    var taps = 0;
    Widget box(String? reason) => app(
      Scaffold(
        body: RcBox(
          title: 'Dosyalar',
          subtitle: '3 sürücü',
          onTap: () => taps++,
          disabledReason: reason,
        ),
      ),
    );
    await t.pumpWidget(box('Telefonda izin verilmedi'));
    expect(find.text('Telefonda izin verilmedi'), findsOneWidget);
    expect(find.text('3 sürücü'), findsNothing);
    await t.tap(find.text('Dosyalar'));
    expect(taps, 0);
    expect(
      t.getSemantics(find.byType(RcBox)),
      isSemantics(
        label: 'Dosyalar\nTelefonda izin verilmedi',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(box(null));
    await t.tap(find.text('Dosyalar'));
    expect(taps, 1);
    h.dispose();
  });

  testWidgets('durum noktası yazısıyla; kısa hâlinde ipucuyla', (t) async {
    await t.pumpWidget(
      app(
        const Scaffold(
          body: Column(
            children: [
              StatusDot(Presence.connected),
              StatusDot(Presence.onNetwork),
              StatusDot(Presence.notSeen),
              StatusDot(Presence.unknown, compact: true),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Wi-Fi ile bağlı'), findsOneWidget);
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.text('Ağda görünmüyor'), findsOneWidget);
    expect(find.text('Durum bilinmiyor'), findsNothing);
    expect(find.byTooltip('Durum bilinmiyor'), findsOneWidget);
  });
}
