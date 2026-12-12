import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:rc_core/rc_core.dart';
import 'package:uuid/uuid.dart';

/// Eşleşmiş ajanların (token dahil) ve kumandanın kalıcı kimliğinin deposu.
abstract class PairedAgentStore {
  Future<List<PairedAgent>> load();
  Future<void> save(List<PairedAgent> agents);

  /// Kumandanın kalıcı UUID'si; ilk çağrıda üretilir.
  Future<String> clientId();

  /// Kullanıcının verdiği kumanda adı; verilmemişse null.
  Future<String?> clientName();
  Future<void> setClientName(String name);
}

/// İşletim sisteminin güvenli deposu (Android Keystore, Windows Kimlik Yöneticisi).
class SecurePairedAgentStore implements PairedAgentStore {
  SecurePairedAgentStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _agentsKey = 'rc.pairedAgents.v1';
  static const _clientIdKey = 'rc.clientId.v1';
  static const _clientNameKey = 'rc.clientName.v1';

  @override
  Future<List<PairedAgent>> load() async {
    final raw = await _s.read(key: _agentsKey);
    if (raw == null) return [];
    final list = jsonDecode(raw);
    if (list is! List) return [];
    final out = <PairedAgent>[];
    for (final e in list) {
      try {
        out.add(PairedAgent.fromJson((e as Map).cast<String, Object?>()));
      } catch (_) {
        // bozuk kayıt atlanır; diğerleri korunur
      }
    }
    return out;
  }

  @override
  Future<void> save(List<PairedAgent> agents) => _s.write(
    key: _agentsKey,
    value: jsonEncode([for (final a in agents) a.toJson()]),
  );

  @override
  Future<String> clientId() async {
    final id = await _s.read(key: _clientIdKey);
    if (id != null && id.isNotEmpty) return id;
    final created = const Uuid().v4();
    await _s.write(key: _clientIdKey, value: created);
    return created;
  }

  @override
  Future<String?> clientName() async {
    final n = await _s.read(key: _clientNameKey);
    return (n == null || n.trim().isEmpty) ? null : n;
  }

  @override
  Future<void> setClientName(String name) =>
      _s.write(key: _clientNameKey, value: name);
}
