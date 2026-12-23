import 'errors.dart';

/// Kural tetiği (protocol/README.md §5.3, ADR-0055); [name] protokoldeki `kind`.
enum AutomationTrigger { left, arrived, time, battery }

/// Kural eylemi; [name] protokoldeki `action`.
enum AutomationAction { lock, sleep, shutdown, mute, unmute }

/// Bu bilgisayardaki tek otomasyon kuralı.
class AutomationRule {
  const AutomationRule({
    this.id = '',
    this.enabled = true,
    required this.trigger,
    required this.action,
    this.clientId = '',
    this.minutes = 0,
    this.time = '',
    this.days = const [],
    this.percent = 0,
  });

  /// Boş: yeni kural.
  final String id;
  final bool enabled;
  final AutomationTrigger trigger;
  final AutomationAction action;
  final String clientId;

  /// [AutomationTrigger.left]: cihaz bu kadar dakikadır yok.
  final int minutes;

  /// [AutomationTrigger.time]: "SS:DD" ve günler (1 pazartesi … 7 pazar).
  final String time;
  final List<int> days;

  /// [AutomationTrigger.battery]: prizde değilken bu yüzdeye inince.
  final int percent;

  AutomationRule copyWith({bool? enabled}) => AutomationRule(
    id: id,
    enabled: enabled ?? this.enabled,
    trigger: trigger,
    action: action,
    clientId: clientId,
    minutes: minutes,
    time: time,
    days: days,
    percent: percent,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'enabled': enabled,
    'trigger': {
      'kind': trigger.name,
      if (clientId.isNotEmpty) 'clientId': clientId,
      if (minutes > 0) 'minutes': minutes,
      if (time.isNotEmpty) 'time': time,
      if (days.isNotEmpty) 'days': days,
      if (percent > 0) 'percent': percent,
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
        time: switch (t['time']) {
          final String s => s,
          _ => '',
        },
        days: switch (t['days']) {
          final List<Object?> l => l.whereType<int>().toList(),
          _ => const [],
        },
        percent: switch (t['percent']) {
          final int p => p,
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
  const Automations({
    this.rules = const [],
    this.presence = const {},
    this.battery = false,
    this.shutdownAt,
  });
  final List<AutomationRule> rules;
  final Map<String, DevicePresence> presence;

  /// Bilgisayarın pili var.
  final bool battery;

  /// Bekleyen kapatma ya da yeniden başlatma.
  final DateTime? shutdownAt;

  factory Automations.fromResult(Object? r) {
    if (r case {'rules': final List<Object?> rules}) {
      return Automations(
        battery: r['battery'] == true,
        shutdownAt: switch (r['shutdownAt']) {
          final String s => DateTime.tryParse(s),
          _ => null,
        },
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

/// Bir kuralın tek çalışması.
class AutomationEntry {
  const AutomationEntry(this.at, this.rule, {this.error});
  final DateTime at;

  /// Çalıştığı andaki kural; [AutomationRule.id] boştur.
  final AutomationRule rule;

  /// null: yapıldı; `no_session` ya da `failed`.
  final String? error;

  /// `admin.automations.history` sonucu, en yenisi başta; tanınmayanlar atlanır.
  static List<AutomationEntry> listFromResult(Object? r) => [
    if (r case {'entries': final List<Object?> list})
      for (final x in list)
        if (x case {'at': final String at})
          if ((
                DateTime.tryParse(at),
                AutomationRule.fromJson({...x, 'id': '', 'enabled': true}),
              )
              case (final DateTime t, final AutomationRule rule))
            AutomationEntry(
              t,
              rule,
              error: switch (x['error']) {
                final String e => e,
                _ => null,
              },
            ),
  ];
}
