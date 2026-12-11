import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const _commitLabel = 'rcontrol-commit-v1';
const _sasLabel = 'rcontrol-sas-v1';

/// `SHA-256("rcontrol-commit-v1" ‖ Na)` — protocol/README.md §6.
Uint8List computeCommitment(List<int> na) => Uint8List.fromList(
  sha256.convert([...utf8.encode(_commitLabel), ...na]).bytes,
);

/// İki ekranda karşılaştırılan 6 haneli kod:
/// `HMAC-SHA256(Na ‖ Nc, "rcontrol-sas-v1" ‖ parmak izi ‖ clientId)` → ilk 4 bayt (big-endian) mod 10^6.
String computeSas({
  required List<int> na,
  required List<int> nc,
  required List<int> fingerprint,
  required String clientId,
}) {
  final mac = Hmac(sha256, [...na, ...nc]).convert([
    ...utf8.encode(_sasLabel),
    ...fingerprint,
    ...utf8.encode(clientId),
  ]);
  final first4 = ByteData.sublistView(
    Uint8List.fromList(mac.bytes),
    0,
    4,
  ).getUint32(0);
  return (first4 % 1000000).toString().padLeft(6, '0');
}
