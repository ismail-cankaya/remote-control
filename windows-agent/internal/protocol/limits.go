package protocol

const (
	// MaxMessageBytes, tek bir WebSocket mesajının en büyük boyutudur (protocol/README.md §1).
	MaxMessageBytes = 1 << 20
	// MaxDepth, JSON iç içe derinlik sınırıdır; kök nesne 1 sayılır.
	MaxDepth = 64
)

// checkDepth, ham metinde dize dışındaki { ve [ sayarak derinliği ayrıştırmadan önce denetler.
// Böylece Go ve Dart aynı sınırı uygular ve derin girdi yığını zorlamaz.
func checkDepth(raw []byte) error {
	depth := 0
	inString, escaped := false, false
	for _, c := range raw {
		if inString {
			switch {
			case escaped:
				escaped = false
			case c == '\\':
				escaped = true
			case c == '"':
				inString = false
			}
			continue
		}
		switch c {
		case '"':
			inString = true
		case '{', '[':
			depth++
			if depth > MaxDepth {
				return invalid("iç içe derinlik %d sınırını aşıyor", MaxDepth)
			}
		case '}', ']':
			depth--
		}
	}
	return nil
}
