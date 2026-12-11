import 'message.dart';

/// Tek bir WebSocket mesajının en büyük boyutu (protocol/README.md §1).
const int kMaxMessageBytes = 1048576;

/// JSON iç içe derinlik sınırı; kök nesne 1 sayılır.
const int kMaxDepth = 64;

/// Ham metinde dize dışındaki `{`/`[` sayarak derinliği ayrıştırmadan önce denetler.
/// Go tarafındaki `checkDepth` ile aynı algoritma.
void checkDepth(String raw) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (final c in raw.codeUnits) {
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == 0x5C) {
        escaped = true;
      } else if (c == 0x22) {
        inString = false;
      }
      continue;
    }
    switch (c) {
      case 0x22:
        inString = true;
      case 0x7B || 0x5B:
        if (++depth > kMaxDepth) {
          throw const RcProtocolException(
            'İç içe derinlik $kMaxDepth sınırını aşıyor',
          );
        }
      case 0x7D || 0x5D:
        depth--;
    }
  }
}
