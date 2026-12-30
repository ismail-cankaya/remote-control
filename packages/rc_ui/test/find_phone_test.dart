import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/device/find_phone_box.dart';

import 'fakes.dart';

void main() {
  Future<FakeAgentSession> open(WidgetTester t, Capabilities c) async {
    final s = FakeAgentSession(info: androidInfo, capabilities: c);
    await t.pumpWidget(
      app(
        Consumer(
          builder: (context, ref, _) {
            ref.watch(agentSessionProvider('tel'));
            return Scaffold(
              body: FindPhoneBox(deviceId: 'tel', caps: c),
            );
          },
        ),
        store: FakeStore([agent('tel')]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return s;
  }

  testWidgets('çaldırır, telefonda susturulunca düğme döner', (t) async {
    final s = await open(t, androidCaps());
    await t.tap(find.text('Çaldır'));
    await settle(t);
    expect(s.calls, contains('ring:true'));
    expect(find.text('Sustur'), findsOneWidget);
    s.ringing = false; // telefonda susturuldu
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(find.text('Çaldır'), findsOneWidget);
    await t.tap(find.text('Çaldır'));
    await settle(t);
    await t.tap(find.text('Sustur'));
    await settle(t);
    expect(s.ringing, isFalse);
    expect(find.text('Çaldır'), findsOneWidget);
  });

  testWidgets('telefonda kapalıysa nedeni yazar; eski ajanda yok', (t) async {
    final c = androidCaps();
    c.states[Cap.androidRing] = CapabilityState.noPermission;
    await open(t, c);
    expect(find.text('Çaldır'), findsNothing);
    expect(find.textContaining('bu özellik kapalı'), findsOneWidget);
    c.states.remove(Cap.androidRing);
    expect(hasFindPhone(c), isFalse);
  });
}
