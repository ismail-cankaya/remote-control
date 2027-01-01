import 'dart:io';

import '../protocol/message.dart';
import 'audit.dart';
import 'automation_models.dart';
import 'channel.dart';
import 'balance.dart';
import 'lock.dart';
import 'netguard.dart';
import 'elevation.dart';
import 'message.dart';
import 'paired_agent.dart';
import 'errors.dart';
import 'screen_models.dart';
import 'support.dart';

/// `admin.pairing.start` parametreleri.
Map<String, Object?> pairingParams(Duration? guest) => {
  'guestMinutes': ?guest?.inMinutes,
};

/// `admin.pairing.start` yanıtı.
class PairingOffer {
  const PairingOffer({
    required this.code,
    required this.qrUri,
    required this.expiresAt,
    this.guest,
  });
  final String code;
  final String qrUri;
  final DateTime expiresAt;

  /// Kod misafir içinse erişimin süresi (ADR-0097).
  final Duration? guest;

  /// `admin.pairing.start` sonucu; biçim dışıysa [RcPairingException].
  factory PairingOffer.fromResult(Object? r, {Duration? guest}) {
    if (r case {
      'code': final String code,
      'qrUri': final String uri,
      'expiresAt': final String exp,
    }) {
      return PairingOffer(
        code: code,
        qrUri: uri,
        expiresAt: DateTime.parse(exp),
        guest: guest,
      );
    }
    throw const RcPairingException('protocol');
  }
}

/// Ajandaki eşleşmiş bir kumanda.
class PairedClient {
  const PairedClient({
    required this.clientId,
    required this.name,
    required this.platform,
    required this.pairedAt,
    required this.lastSeenAt,
    this.guestUntil,
  });
  final String clientId;
  final String name;
  final String platform;
  final DateTime pairedAt;
  final DateTime lastSeenAt;

  /// Doluysa misafirdir; erişimi o an biter (ADR-0097).
  final DateTime? guestUntil;

  /// `admin.devices.list` sonucu; biçim dışıysa [RcPairingException].
  static List<PairedClient> listFromResult(Object? r) => _pairedClients(r);
}

/// Yerel servisin yönetim kanalı (`ws://127.0.0.1:47801/admin`, ADR-0019).
class AdminClient {
  AdminClient._(this._ch);
  final RpcChannel _ch;

  /// Servis çalışmıyorsa veya token yanlışsa [RcUnreachableException].
  static Future<AdminClient> connect({
    String host = '127.0.0.1',
    int port = 47801,
    required String token,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final ws = await WebSocket.connect(
        'ws://$host:$port/admin',
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(timeout);
      return AdminClient._(RpcChannel(ws));
    } catch (e) {
      throw RcUnreachableException(host, port, e);
    }
  }

  Stream<RcEvent> get events => _ch.events;

  /// Denetim günlüğü; Yönetici Modu ister.
  late final AuditClient audit = AuditClient(_ch.request);

  /// Kumandalarla konuşmalar (ADR-0066); Yönetici Modu istemez.
  Future<List<ChatConversation>> conversations() =>
      MessageClient.conversations(_ch.request);
  MessageClient chat(String clientId) =>
      MessageClient(_ch.request, _ch.events, clientId: clientId);

  /// Kabul edilen görüşmeye katılma (ADR-0067).
  late final SupportPcApi support = SupportClient(_ch.request, _ch.events);

  /// Dijital denge (ADR-0099).
  late final BalanceChannel balance = BalanceChannel(_ch.request, _ch.events);

  /// Ayar kilidi (ADR-0105).
  late final LocalLockApi lock = LockClient(_ch.request, _ch.events);

  /// Güvenlik ağı (ADR-0085); kanıt bu bağlantıyla biter.
  late final NetguardApi netguard = NetguardClient(_ch.request, _ch.events);

  /// Yönetici Modu (ADR-0063); yetki bu bağlantıyla biter.
  late final ElevationClient elevation = ElevationClient(
    _ch.request,
    _ch.events,
  );
  Future<void> get done => _ch.done;

  /// [guest] verilirse kod misafir içindir ve erişim o kadar sürer.
  Future<PairingOffer> startPairing({Duration? guest}) async =>
      PairingOffer.fromResult(
        await _ch.request('admin.pairing.start', pairingParams(guest)),
        guest: guest,
      );

  Future<void> cancelPairing() => _ch.request('admin.pairing.cancel');
  Future<void> decide(bool approve) =>
      _ch.request('admin.pairing.decide', {'approve': approve});
  Future<void> revoke(String clientId) =>
      _ch.request('admin.devices.revoke', {'clientId': clientId});

  Future<List<PairedClient>> listDevices() async =>
      PairedClient.listFromResult(await _ch.request('admin.devices.list'));

  /// `admin.settings.get` (Faz 5).
  Future<AgentSettings> settings() async =>
      AgentSettings.fromJson(await _ch.request('admin.settings.get'));

  /// `admin.settings.set`; ajan `config.json`'a kaydeder.
  Future<AgentSettings> setElevationMethod(ElevationMethod m) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {'elevationMethod': m.name}),
      );

  /// Yönetici Modu'nun boşta kalma süresi (5, 10, 15, 30, 60 dk).
  Future<AgentSettings> setElevationIdle(int minutes) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {
          'elevationIdleMinutes': minutes,
        }),
      );

  /// Yönetici bağlantısında göstergeyi gizleme izni (ADR-0029); varsayılan kapalı.
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {
          'allowHiddenIndicator': allow,
        }),
      );

  /// Uzaktan Ctrl+Alt+Del izni (ADR-0035); varsayılan kapalı.
  Future<AgentSettings> setAllowSas(bool allow) async => AgentSettings.fromJson(
    await _ch.request('admin.settings.set', {'allowSas': allow}),
  );

  /// Bilgisayarın sesini sormadan dinleme izni (ADR-0047); varsayılan kapalı.
  Future<AgentSettings> setAllowAudio(bool allow) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {'allowAudio': allow}),
      );

  /// Yönetici Modu açık kumandanın görüşmesini sormadan başlatma izni (ADR-0116).
  Future<AgentSettings> setAllowDirectCall(bool allow) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {'allowDirectCall': allow}),
      );

  /// Ajanın pencerelerinin dili (`tr`, `en`; ADR-0093).
  Future<AgentSettings> setLanguage(String language) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.language.set', {'language': language}),
      );

  /// Bluetooth'tan bağlanma izni (ADR-0042); varsayılan açık.
  Future<AgentSettings> setAllowBluetooth(bool allow) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {'allowBluetooth': allow}),
      );

  /// Pano paylaşımı izni (ADR-0038); varsayılan açık.
  Future<AgentSettings> setAllowClipboard(bool allow) async =>
      AgentSettings.fromJson(
        await _ch.request('admin.settings.set', {'allowClipboard': allow}),
      );

  /// Sıkı mod (ADR-0065); varsayılan kapalı.
  Future<AgentSettings> setStrictMode(bool on) async => AgentSettings.fromJson(
    await _ch.request('admin.settings.set', {'strictMode': on}),
  );

  /// Otomasyonlar (ADR-0055).
  Future<Automations> automations() async =>
      Automations.fromResult(await _ch.request('admin.automations.list'));
  Future<Automations> saveAutomation(AutomationRule rule) async =>
      Automations.fromResult(
        await _ch.request('admin.automations.save', {'rule': rule.toJson()}),
      );
  Future<Automations> removeAutomation(String id) async =>
      Automations.fromResult(
        await _ch.request('admin.automations.remove', {'id': id}),
      );

  Future<List<AutomationEntry>> automationHistory() async =>
      AutomationEntry.listFromResult(
        await _ch.request('admin.automations.history'),
      );

  /// Bekleyen kapatmayı iptal eder.
  Future<void> cancelShutdown() => _ch.request('admin.power.cancel');

  Future<void> close() => _ch.close();
}

/// `admin.devices.list` sonucu; biçim dışıysa [RcPairingException].
List<PairedClient> _pairedClients(Object? r) {
  if (r case {'devices': final List<Object?> list}) {
    return [
      for (final d in list)
        if (d
            case final Map<String, Object?> m &&
                {
                  'clientId': final String id,
                  'name': final String name,
                  'platform': final String platform,
                  'pairedAt': final String p,
                  'lastSeenAt': final String l,
                })
          PairedClient(
            clientId: id,
            name: name,
            platform: platform,
            pairedAt: DateTime.parse(p),
            lastSeenAt: DateTime.parse(l),
            guestUntil: parseGuestUntil(m),
          ),
    ];
  }
  throw const RcPairingException('protocol');
}

/// `%ProgramData%\RemoteControl\admin.token` dosyasını okur.
Future<String> readAdminToken({String? programData}) async {
  final base =
      programData ?? Platform.environment['ProgramData'] ?? r'C:\ProgramData';
  return (await File(
    '$base\\RemoteControl\\admin.token',
  ).readAsString()).trim();
}
