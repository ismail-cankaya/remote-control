import 'errors.dart';

/// Kural tetiği (protocol/README.md §5.3, ADR-0055); [name] protokoldeki `kind`.
enum AutomationTrigger { left, arrived }

/// Kural eylemi; [name] protokoldeki `action`.
enum AutomationAction { lock, sleep, mute, unmute }

/// Bu bilgisayardaki tek otomasyon kuralı.
class AutomationRule {
  const AutomationRule({
    this.id = '',
    this.enabled = true,
    required this.trigger,
    required this.action,
    this.clientId = '',
    this.minutes = 0,
  });

  /// Boş: yeni kural.
  final String id;
  final bool enabled;
  final AutomationTrigger trigger;
  final AutomationAction action;
  final String clientId;

  /// [AutomationTrigger.left]: cihaz bu kadar dakikadır yok.
  final int minutes;

  AutomationRule copyWith({bool? enabled}) => AutomationRule(
    id: id,
    enabled: enabled ?? this.enabled,
    trigger: trigger,
    action: action,
    clientId: clientId,
    minutes: minutes,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'enabled': enabled,
    'trigger': {
      'kind': trigger.name,
      if (clientId.isNotEmpty) 'clientId': clientId,
      if (minutes > 0) 'minutes': minutes,
    },
    'action': action.name,
  };

  /// Tanınmayan tetik ya da eylem (yeni servis): null.
  static AutomationRule? fromJson(Object? j) {
    if (j case {
      'id': final String id,
      'enabled': final bool enabled,
      'trigger': final Map<Object?, Object?> t,
      'action': final String action,
    }) {
      final trigger = AutomationTrigger.values.asNameMap()[t['kind']];
      final a = AutomationAction.values.asNameMap()[action];
      if (trigger == null || a == null) return null;
      return AutomationRule(
        id: id,
        enabled: enabled,
        trigger: trigger,
        action: a,
        clientId: switch (t['clientId']) {
          final String s => s,
          _ => '',
        },
        minutes: switch (t['minutes']) {
          final int m => m,
          _ => 0,
        },
      );
    }
    return null;
  }
}

/// Cihaz ağda mı; [unknown]: henüz görülmedi, [seen]: görüldü ama şu an yoklanmıyor.
enum DevicePresence { unknown, seen, present, away }

/// `admin.automations.*` sonucu.
class Automations {
  const Automations({this.rules = const [], this.presence = const {}});
  final List<AutomationRule> rules;
  final Map<String, DevicePresence> presence;

  factory Automations.fromResult(Object? r) {
    if (r case {'rules': final List<Object?> rules}) {
      return Automations(
        rules: [for (final x in rules) ?AutomationRule.fromJson(x)],
        presence: {
          if (r['presence'] case final Map<Object?, Object?> p)
            for (final MapEntry(:key, :value) in p.entries)
              if (key is String)
                key:
                    DevicePresence.values.asNameMap()[value] ??
                    DevicePresence.unknown,
        },
      );
    }
    throw const RcProtocolMismatchException('admin.automations geçersiz');
  }
}
