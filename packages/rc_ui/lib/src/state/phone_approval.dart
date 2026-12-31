import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import 'app_prefs.dart';
import 'providers.dart';
import 'quick_approver.dart';

/// Bir bilgisayarın parolası yerine telefonun parmak izi (7.6.0, ADR-0114). Anahtarı parola bir kez
/// tanıtır; parola telefonda saklanmaz.
class PhoneApproval {
  PhoneApproval._(this._ref, this._approver, this.api, this.deviceId);

  final ProviderContainer _ref;
  final QuickApprover _approver;
  final ElevationKeyApi api;
  final String deviceId;

  /// Bu telefonda ve [deviceId]'deki bilgisayarda kullanılabiliyorsa. [st] bilgisayarın durumudur.
  static PhoneApproval? of(
    ProviderContainer ref,
    String? deviceId,
    ElevationApi api,
    ElevationStatus st,
  ) {
    final approver = ref.read(quickApproverProvider);
    final off = ref.read(appPrefsProvider).approveBy == ApproveBy.off;
    return deviceId == null ||
            approver == null ||
            off ||
            st.key == null ||
            api is! ElevationKeyApi
        ? null
        : PhoneApproval._(ref, approver, api, deviceId);
  }

  static const _maxTask = 200; // bayt; bilgisayarın sınırı

  /// Yönetici Modu'nu parmak iziyle açar. false: parola sorulmalı.
  Future<bool> begin(RcLocalizations l10n, String? title) async {
    try {
      if (!await _approver.has(deviceId)) return false;
      final text = title ?? l10n.elevationTitle;
      final task = utf8.encode(text).length > _maxTask ? '' : text;
      final signature = await _approver.sign(
        deviceId,
        elevationSignText(deviceId, await api.nonce(), task),
        title: text,
        subtitle: _ref.read(pairedAgentProvider(deviceId))?.displayName,
        cancel: l10n.fingerUsePassword,
      );
      if (signature == null) return false;
      await api.beginSigned(signature, task);
      return true;
    } on QuickApproverException {
      return false; // anahtar geçersiz ya da parmak izi okunamadı
    } on RcRemoteException catch (e) {
      if (e.reason == 'bad_signature') return false;
      rethrow;
    }
  }

  /// Yeni anahtar üretir ve parolayla tanıtır. Olmazsa anahtar kalmaz.
  Future<void> introduce(String password, String? account) async {
    try {
      final key = await _approver.create(
        deviceId,
        onlyFingerprint:
            _ref.read(appPrefsProvider).approveBy == ApproveBy.fingerprint,
      );
      await api.setKey(key, password: password, account: account);
    } catch (_) {
      await _forget(_approver, deviceId);
      rethrow;
    }
    _ref.invalidate(approvalKeyProvider(deviceId));
  }
}

/// Parola başka bir yoldan (hızlı işlem, Güvenlik ağı) kabul edilince telefonun anahtarını onunla
/// tanıtır. Olmazsa sonraki parolada yeniden denenir. true: tanıtıldı.
Future<bool> introduceApproval(
  ProviderContainer ref,
  String deviceId,
  ElevationApi? api,
  String password,
  String? account,
) async {
  if (api is! ElevationKeyApi) return false;
  try {
    final approval = PhoneApproval.of(ref, deviceId, api, await api.status());
    if (approval == null) return false;
    await approval.introduce(password, account);
    return true;
  } catch (_) {
    return false;
  }
}

/// Dijital denge ya da Güvenlik ağı sayfasındaki eski anahtar açıldı: ayar da açılır.
Future<void> turnOnApproval(ProviderContainer ref) async {
  if (ref.read(appPrefsProvider).approveBy != ApproveBy.off) return;
  try {
    final pin = await ref.read(quickApproverProvider)?.pin() ?? false;
    await ref
        .read(appPrefsProvider.notifier)
        .change(
          (p) => p.copyWith(
            approveBy: pin ? ApproveBy.any : ApproveBy.fingerprint,
          ),
        );
  } catch (_) {} // o bilgisayardaki anahtar yine çalışır
}

Future<void> _forget(QuickApprover approver, String deviceId) async {
  try {
    await approver.delete(deviceId);
  } on QuickApproverException {
    // anahtar zaten yok ya da okunamıyor
  }
}

/// Telefonda [deviceId] için onay anahtarı var.
final approvalKeyProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  id,
) async {
  try {
    return await ref.watch(quickApproverProvider)?.has(id) ?? false;
  } on QuickApproverException {
    return false;
  }
});

/// Anahtarı telefondan siler, bağlıysa bilgisayardan da kaldırır. Bilgisayarda kalan yarısıyla onay
/// verilemez.
Future<void> forgetApproval(
  ProviderContainer ref,
  String deviceId,
  ElevationApi? api,
) async {
  if (ref.read(quickApproverProvider) case final a?) {
    await _forget(a, deviceId);
  }
  if (api is ElevationKeyApi) {
    try {
      await api.setKey('');
    } catch (_) {} // eski sürüm ya da kopan bağlantı
  }
  ref.invalidate(approvalKeyProvider(deviceId));
}
