import 'dart:convert';

import 'errors.dart';
import 'pc_models.dart';

/// Aktarılabilen en uzun pano metni (UTF-8 bayt, protocol/README.md §5.13).
const kMaxClipboardBytes = 128 << 10;

/// Metnin ağdaki hâli: satır sonu `\n`, NUL yok.
String normalizeClipboardText(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll('\u0000', '');

/// [normalizeClipboardText] sonrası sınıra sığıyor mu.
bool clipboardTextFits(String text) =>
    utf8.encode(normalizeClipboardText(text)).length <= kMaxClipboardBytes;

/// `clipboard.get` yanıtı. [text] null: panoda metin yok ya da içerik hassas ve izin
/// istenmedi ([needsConsent]). `toString` metni yazmaz.
class ClipboardContent {
  const ClipboardContent({this.text, this.sensitive = false});

  factory ClipboardContent.fromJson(Object? json) {
    final m = asObject(json, 'clipboard.get');
    final flag = m['sensitive'];
    final sensitive = flag == true;
    final text = m['text'];
    // İşareti olmayan metin "hassas değil" sayılmaz.
    if (text is String && text.isNotEmpty && flag is bool) {
      return ClipboardContent(text: text, sensitive: sensitive);
    }
    if (text == null && (sensitive || m['empty'] == true)) {
      return ClipboardContent(sensitive: sensitive);
    }
    throw const RcProtocolMismatchException('clipboard.get yanıtı geçersiz');
  }

  final String? text;

  /// Kaynak uygulama içeriği parola gibi işaretlemiş.
  final bool sensitive;

  bool get needsConsent => text == null && sensitive;

  @override
  String toString() =>
      'ClipboardContent(${text?.length ?? 0} karakter, sensitive: $sensitive)';
}

/// Bir cihazda kopyalanan son metin (`clipboard.watch`); içerik taşımaz.
class ClipboardMark {
  const ClipboardMark(this.id, this.age);

  /// `clipboard.watch` yanıtı; o cihazda kopyalanmış metin bilinmiyorsa null.
  static ClipboardMark? fromJson(Object? json) {
    final m = asObject(json, 'clipboard.watch');
    return switch ((m['id'], m['ageMs'])) {
      (null, _) => null,
      (final String id, final num age) => ClipboardMark(
        id,
        Duration(milliseconds: age.toInt()),
      ),
      _ => throw const RcProtocolMismatchException(
        'clipboard.watch yanıtı geçersiz',
      ),
    };
  }

  /// Her kopyalamada değişir.
  final String id;
  final Duration age;
}
