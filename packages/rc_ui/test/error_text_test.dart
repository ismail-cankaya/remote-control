import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/l10n/rc_localizations_tr.dart';

void main() {
  final l10n = RcLocalizationsTr();

  /// Her [RcClientException] alt türünden ve her [RcErrorCode]'dan bir örnek.
  final samples = <RcClientException>[
    for (final code in RcErrorCode.all) RcRemoteException(code, ''),
    const RcNoSessionException(''),
    const RcTransferConflict(''),
    const RcTimeoutException('pc.info'),
    const RcConnectionClosedException(),
    const RcUnreachableException('10.0.0.2', 47470, 'SocketException: refused'),
    const RcPinMismatchException('aa', 'bb'),
    const RcPairingException('revoked'),
    const RcPairingException('commitment'),
    const RcPairingException('protocol'),
    const RcProtocolMismatchException('pc.info.cpu: int bekleniyordu'),
  ];

  /// Metin ham hata dökümü değil, Türkçe bir cümle ve bir öneri içeriyor.
  void expectHumane(String text, Object e) {
    expect(text, isNot(l10n.errUnexpected), reason: '$e eşlenmemiş');
    expect(text, isNot(contains('Exception')), reason: '$e');
    expect(text, isNot(contains('_')), reason: '$e: ham kod görünüyor');
    expect(text, isNot(contains('SocketException')), reason: '$e');
    expect(
      '.'.allMatches(text).length,
      greaterThanOrEqualTo(2),
      reason: '$e: "ne oldu + ne yapılmalı" iki cümle olmalı: $text',
    );
  }

  test('bütün hata türleri ve kodları eşlenmiş', () {
    for (final e in samples) {
      expectHumane(describeError(l10n, e), e);
      expectHumane(describePairingError(l10n, e), e);
      expectHumane(describeActionError(l10n, e), e);
    }
  });

  test('eşleştirme dışında unauthorized "eşleşme kaldırılmış" demek', () {
    const e = RcRemoteException('unauthorized', 'bu cihaz eşleşmemiş');
    expect(describeError(l10n, e), l10n.errNotPaired);
    expect(describePairingError(l10n, e), l10n.errRejected);
    expect(
      describePairingError(
        l10n,
        const RcRemoteException('unauthorized', 'yanlış kod', {
          'remainingAttempts': 2,
        }),
      ),
      l10n.errWrongCode(2),
    );
  });

  test('unavailable: eşleştirmede meşgul, başka yerde şu an yapılamıyor', () {
    const e = RcRemoteException('unavailable', '');
    expect(describePairingError(l10n, e), l10n.errBusy);
    expect(describeError(l10n, e), l10n.errUnavailable);
    expect(
      describeError(
        l10n,
        const RcRemoteException('unavailable', '', {'reason': 'no_session'}),
      ),
      l10n.errNoSession,
    );
  });

  test('eylem hatası ajanın kullanıcıya yönelik açıklamasını gösterir', () {
    expect(
      describeActionError(
        l10n,
        const RcRemoteException('permission_denied', 'Bu konuma erişim yasak'),
      ),
      'Bu konuma erişim yasak',
    );
    // Teknik açıklamalar gösterilmez.
    for (final code in [
      'invalid_params',
      'unknown_method',
      'invalid_message',
    ]) {
      expect(
        describeActionError(
          l10n,
          RcRemoteException(code, 'params çözülemedi: json: cannot unmarshal'),
        ),
        l10n.errBadRequest,
      );
    }
    expect(
      describeActionError(
        l10n,
        const RcRemoteException(
          'unsupported_version',
          'desteklenen protokol sürümü 1',
        ),
      ),
      l10n.errVersion,
    );
  });

  test('bilinmeyen hata ham metin göstermez', () {
    expect(describeError(l10n, StateError('x')), l10n.errUnexpected);
    expect(describeError(l10n, const FormatException('x')), l10n.errInvalidQr);
    expect(
      describeError(l10n, const RcRemoteException('gelecek_kod', 'x')),
      l10n.errUnexpected,
    );
  });

  test('Ctrl+Alt+Del: izin kapalı, eski sürüm ve diğer hatalar', () {
    String text(String code, [Map<String, Object?>? d]) =>
        describeSasError(l10n, RcRemoteException(code, 'ham', d));
    expect(
      text('permission_denied', {'reason': 'sas_not_allowed'}),
      l10n.errSasNotAllowed,
    );
    expect(text('unknown_method'), l10n.errSasUnsupported);
    expect(text('permission_denied'), 'ham');
  });
}
