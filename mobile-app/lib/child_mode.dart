import 'package:digital_balance_phone/digital_balance_phone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';

/// Telefonun çocuk modu sayfasına uygulamanın verdikleri (ADR-0099).
final mobileChildMode = childModePhoneProvider.overrideWith(
  (ref) => RcChildModePhone(ref.watch(agentControlProvider)),
);

class RcChildModePhone extends ChildModePhone {
  const RcChildModePhone(this._agent, {this.control = const PhoneChildMode()});
  final AgentControl _agent;
  @override
  final ChildModeControl control;

  @override
  Stream<void> get permissionsChanged => _agent.permissionsChanged;

  @override
  Future<List<ChildModeApp>> apps() async => [
    for (final a in await _agent.notificationApps())
      (package: a.package, label: a.label),
  ];

  @override
  Future<void> openAccess() => _agent.openPermission('accessibility');

  @override
  Widget page(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Scaffold(
    body: PageFrame(
      title: title,
      leading: SquareButton(
        icon: Icons.arrow_back,
        tooltip: RcLocalizations.of(context).goBack,
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: child,
    ),
  );

  @override
  double padding(BuildContext context) => pagePadding(context);

  @override
  String errorText(String language, Object error) =>
      describeActionError(lookupRcLocalizations(Locale(language)), error);
}
