import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hızlı işlemlerin parmak izi ya da ekran kilidiyle onayı (5.6.7, ADR-0076). Anahtar telefondan
/// çıkmaz; her imza yeniden onay ister.
abstract interface class QuickApprover {
  /// Telefonda parmak izi ya da ekran kilidi var.
  Future<bool> available();

  /// Kayıtlı bir parmak izi var; yalnız onunla açılan anahtar üretilebilir.
  Future<bool> fingerprint();

  /// Telefon şifresi de onay sayılabilir (Android 11 ve sonrası).
  Future<bool> pin();

  /// Bu bilgisayar için anahtar var.
  Future<bool> has(String deviceId);

  /// Yeni anahtarın açık yarısı (base64 SPKI). [onlyFingerprint]: telefon şifresi geçmez.
  Future<String> create(String deviceId, {bool onlyFingerprint = false});
  Future<void> delete(String deviceId);

  /// [text]'in imzası (base64); null: vazgeçildi. Anahtar geçersizse [QuickApproverException].
  Future<String?> sign(
    String deviceId,
    String text, {
    required String title,
    required String cancel,
    String? subtitle,
  });
}

class QuickApproverException implements Exception {
  const QuickApproverException();
}

/// Telefon uygulaması override eder; null ise (bilgisayar) her işlem parola sorar.
final quickApproverProvider = Provider<QuickApprover?>((_) => null);

/// Bu telefonda onay kullanılabilir mi.
final quickApproverReadyProvider = FutureProvider.autoDispose<bool>((
  ref,
) async {
  try {
    return await ref.watch(quickApproverProvider)?.available() ?? false;
  } on QuickApproverException {
    return false;
  }
});
