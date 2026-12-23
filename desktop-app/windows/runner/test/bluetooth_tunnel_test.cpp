// Bluetooth köprüsünün testleri: adres çevirisi ve yerel kapı (radyo gerekmez).
#include "../bluetooth_tunnel.h"

#include <winsock2.h>
#include <ws2tcpip.h>

#include <windows.h>

#include <cstdio>
#include <string>

namespace {
int failures = 0;
void Check(bool ok, const char* what) {
  if (!ok) {
    ++failures;
    std::printf("HATA: %s\n", what);
  }
}

SOCKET Connect(int port) {
  const SOCKET s = ::socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  sockaddr_in a = {};
  a.sin_family = AF_INET;
  a.sin_addr.s_addr = ::htonl(INADDR_LOOPBACK);
  a.sin_port = ::htons(static_cast<u_short>(port));
  if (::connect(s, reinterpret_cast<sockaddr*>(&a), sizeof(a)) != 0) {
    ::closesocket(s);
    return INVALID_SOCKET;
  }
  const DWORD ms = 3000;
  ::setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char*>(&ms), sizeof(ms));
  return s;
}

// Bluetooth ucunun yerine geçen bağlı soket çifti.
void Pair(SOCKET* a, SOCKET* b) {
  const SOCKET l = ::socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  sockaddr_in at = {};
  at.sin_family = AF_INET;
  at.sin_addr.s_addr = ::htonl(INADDR_LOOPBACK);
  int n = sizeof(at);
  ::bind(l, reinterpret_cast<sockaddr*>(&at), n);
  ::listen(l, 1);
  ::getsockname(l, reinterpret_cast<sockaddr*>(&at), &n);
  *a = Connect(::ntohs(at.sin_port));
  *b = ::accept(l, nullptr, nullptr);
  ::closesocket(l);
}

std::string Read(SOCKET s, size_t want) {
  std::string out;
  char buffer[4096];
  while (out.size() < want) {
    const int n = ::recv(s, buffer, sizeof(buffer), 0);
    if (n <= 0) break;
    out.append(buffer, static_cast<size_t>(n));
  }
  return out;
}
}  // namespace

int main() {
  WSADATA data;
  ::WSAStartup(MAKEWORD(2, 2), &data);
  Check(ParseBluetoothAddress("C0:ff:EE:00:00:01") == 0xC0FFEE000001ULL, "adres okunur");
  Check(FormatBluetoothAddress(0xC0FFEE000001ULL) == "C0:FF:EE:00:00:01", "adres yazilir");
  for (const char* bad : {"", "C0:FF:EE:00:00", "C0-FF-EE-00-00-01", "C0:FF:EE:00:00:0G"}) {
    Check(ParseBluetoothAddress(bad) == 0, "bozuk adres");
  }

  SOCKET far_end, phone;
  Pair(&far_end, &phone);
  const DWORD ms = 3000;
  ::setsockopt(phone, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char*>(&ms), sizeof(ms));
  const int port = BridgeSocket(static_cast<uintptr_t>(far_end), 3000);
  Check(port != 0, "kapi acilir");
  const SOCKET app = Connect(port);
  const std::string big(200000, 'x');
  ::send(app, big.data(), static_cast<int>(big.size()), 0);
  Check(Read(phone, big.size()) == big, "uygulamadan telefona");
  ::send(phone, "merhaba", 7, 0);
  Check(Read(app, 7) == "merhaba", "telefondan uygulamaya");
  Check(Connect(port) == INVALID_SOCKET, "ikinci baglanti alinmaz");
  ::closesocket(app);
  char c;
  Check(::recv(phone, &c, 1, 0) <= 0 && ::WSAGetLastError() != WSAETIMEDOUT, "kopunca obur uc kapanir");
  ::closesocket(phone);

  Pair(&far_end, &phone);
  ::setsockopt(phone, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char*>(&ms), sizeof(ms));
  BridgeSocket(static_cast<uintptr_t>(far_end), 50);
  Check(::recv(phone, &c, 1, 0) <= 0 && ::WSAGetLastError() != WSAETIMEDOUT, "kimse baglanmazsa birakilir");
  ::closesocket(phone);

  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures;
}
