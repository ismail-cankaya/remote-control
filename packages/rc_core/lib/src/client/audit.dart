import 'elevation.dart';
import 'errors.dart';
import 'pc_models.dart';

enum AuditResult { allowed, denied, failed }

/// Denetim günlüğünün bir satırı (`audit.list`, §5.19).
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.at,
    required this.clientId,
    required this.clientName,
    required this.action,
    this.result,
    this.detail,
  });
  final int id;
  final DateTime at;
  final String clientId;
  final String clientName;

  /// Metot adı ya da `elevation.end` gibi olay.
  final String action;

  /// null: bu sürümün tanımadığı sonuç.
  final AuditResult? result;
  final String? detail;

  static AuditEntry? tryParse(Object? json) => switch (json) {
    {
      'id': final int id,
      'at': final String at,
      'clientId': final String clientId,
      'clientName': final String name,
      'action': final String action,
    } =>
      AuditEntry(
        id: id,
        at: parseTime(at, 'audit.at'),
        clientId: clientId,
        clientName: name,
        action: action,
        result: AuditResult.values
            .where((r) => r.name == json['result'])
            .firstOrNull,
        detail: switch (json['detail']) {
          final String d when d.isNotEmpty => d,
          _ => null,
        },
      ),
    _ => null,
  };
}

class AuditPage {
  const AuditPage(this.entries, {this.more = false, this.clients = const {}});

  /// En yenisi başta.
  final List<AuditEntry> entries;
  final bool more;

  /// Günlükte geçen cihazlar (kimlik → ad); yalnız ilk sayfada.
  final Map<String, String> clients;

  factory AuditPage.fromResult(Object? r) {
    final m = asObject(r, 'audit.list');
    if (m['entries'] case final List<Object?> list) {
      return AuditPage(
        [for (final e in list) ?AuditEntry.tryParse(e)],
        more: m['more'] == true,
        clients: {
          if (m['clients'] case final List<Object?> cs)
            for (final c in cs)
              if (c case {'id': final String id, 'name': final String name})
                id: name,
        },
      );
    }
    throw const RcProtocolMismatchException('audit.list');
  }
}

/// Günlüğün son satırının özeti. Yönetici cihazı saklar: günlük silinip baştan yazılırsa
/// bilgisayarın kendi denetimi bunu göremez, bu özet gösterir.
class AuditMark {
  const AuditMark(this.id, this.at, this.hash);
  final int id;
  final String at;
  final String hash;

  static AuditMark? tryParse(Object? json) => switch (json) {
    {'id': final int id, 'at': final String at, 'hash': final String hash} =>
      AuditMark(id, at, hash),
    _ => null,
  };

  Map<String, Object?> toJson() => {'id': id, 'at': at, 'hash': hash};
}

enum AuditProblemKind { changed, missing, rewritten, unknown }

class AuditProblem {
  const AuditProblem(this.kind, this.from, this.to);
  final AuditProblemKind kind;
  final int from;
  final int to;
}

/// `audit.verify` sonucu.
class AuditReport {
  const AuditReport({
    required this.ok,
    required this.checked,
    this.problems = const [],
    this.last,
  });
  final bool ok;
  final int checked;
  final List<AuditProblem> problems;
  final AuditMark? last;

  factory AuditReport.fromResult(Object? r) {
    final m = asObject(r, 'audit.verify');
    return AuditReport(
      ok: m['ok'] == true,
      checked: switch (m['checked']) {
        final int n => n,
        _ => 0,
      },
      problems: [
        if (m['problems'] case final List<Object?> list)
          for (final p in list)
            if (p case {
              'kind': final String kind,
              'from': final int from,
              'to': final int to,
            })
              AuditProblem(
                AuditProblemKind.values.firstWhere(
                  (k) => k.name == kind,
                  orElse: () => AuditProblemKind.unknown,
                ),
                from,
                to,
              ),
      ],
      last: AuditMark.tryParse(m['last']),
    );
  }
}

/// Günlük süzgeci; boş alan süzmez. [to] dahil değildir.
class AuditFilter {
  const AuditFilter({this.from, this.to, this.clientId, this.result});
  final DateTime? from;
  final DateTime? to;
  final String? clientId;
  final AuditResult? result;
}

/// Denetim günlüğü; Yönetici Modu ister.
abstract interface class AuditApi {
  /// [before]: bu kimlikten eskiler (sonraki sayfa).
  Future<AuditPage> list(AuditFilter filter, {int? before});
  Future<AuditReport> verify({AuditMark? known});
}

class AuditClient implements AuditApi {
  AuditClient(this._request);
  final RcRequestFn _request;

  @override
  Future<AuditPage> list(AuditFilter f, {int? before}) async =>
      AuditPage.fromResult(
        await _request('audit.list', {
          'from': ?f.from?.toUtc().toIso8601String(),
          'to': ?f.to?.toUtc().toIso8601String(),
          'clientId': ?f.clientId,
          'result': ?f.result?.name,
          'before': ?before,
        }, const Duration(seconds: 20)),
      );

  @override
  Future<AuditReport> verify({AuditMark? known}) async =>
      AuditReport.fromResult(
        await _request('audit.verify', {
          'known': ?known?.toJson(),
        }, const Duration(seconds: 60)),
      );
}
