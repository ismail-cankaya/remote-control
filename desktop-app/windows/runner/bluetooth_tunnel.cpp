#include "bluetooth_tunnel.h"

// winsock2.h, windows.h'den önce gelmelidir.
#include <winsock2.h>
#include <ws2bth.h>
#include <ws2tcpip.h>

#include <windows.h>

#include <bluetoothapis.h>

#include <memory>
#include <thread>

namespace {

// protocol/README.md §1: da425e63-2f63-460e-965d-7000eee4bd2f.
constexpr GUID kService = {
    0xda425e63, 0x2f63, 0x460e, {0x96, 0x5d, 0x70, 0x00, 0xee, 0xe4, 0xbd, 0x2f}};

// Winsock süreç boyunca açık kalır; işletim sistemi kapanışta bırakır.
bool StartWinsock() {
  static const bool ok = [] {
    WSADATA data;
    return ::WSAStartup(MAKEWORD(2, 2), &data) == 0;
  }();
  return ok;
}

// Son kopyası bırakılınca kapanan soket.
struct Socket {
  explicit Socket(SOCKET s) : s(s) {}
  ~Socket() { ::closesocket(s); }
  Socket(const Socket&) = delete;
  Socket& operator=(const Socket&) = delete;
  const SOCKET s;
};
using SocketPtr = std::shared_ptr<Socket>;

void Pump(const SocketPtr& from, const SocketPtr& to) {
  char buffer[16 * 1024];
  for (;;) {
    const int n = ::recv(from->s, buffer, sizeof(buffer), 0);
    if (n <= 0) break;
    int sent = 0;
    while (sent < n) {
      const int k = ::send(to->s, buffer + sent, n - sent, 0);
      if (k <= 0) break;
      sent += k;
    }
    if (sent < n) break;
  }
  // Bir yön bitince ikisi de biter: üstteki protokol yarım kapanma kullanmaz.
  ::shutdown(from->s, SD_BOTH);
  ::shutdown(to->s, SD_BOTH);
}

}  // namespace

uint64_t ParseBluetoothAddress(const std::string& text) {
  if (text.size() != 17) return 0;
  uint64_t value = 0;
  for (size_t i = 0; i < text.size(); ++i) {
    const char c = text[i];
    if (i % 3 == 2) {
      if (c != ':') return 0;
      continue;
    }
    int digit;
    if (c >= '0' && c <= '9') {
      digit = c - '0';
    } else if (c >= 'A' && c <= 'F') {
      digit = c - 'A' + 10;
    } else if (c >= 'a' && c <= 'f') {
      digit = c - 'a' + 10;
    } else {
      return 0;
    }
    value = value << 4 | static_cast<uint64_t>(digit);
  }
  return value;
}

std::string FormatBluetoothAddress(uint64_t address) {
  static const char kHex[] = "0123456789ABCDEF";
  std::string text;
  for (int i = 5; i >= 0; --i) {
    const unsigned b = static_cast<unsigned>(address >> (i * 8)) & 0xFF;
    if (!text.empty()) text += ':';
    text += kHex[b >> 4];
    text += kHex[b & 15];
  }
  return text;
}

std::vector<std::string> PairedPhones() {
  std::vector<std::string> phones;
  BLUETOOTH_DEVICE_SEARCH_PARAMS search = {};
  search.dwSize = sizeof(search);
  search.fReturnAuthenticated = TRUE;  // yalnız eşli olanlar; yeni aygıt aranmaz
  BLUETOOTH_DEVICE_INFO info = {};
  info.dwSize = sizeof(info);
  const HBLUETOOTH_DEVICE_FIND find = ::BluetoothFindFirstDevice(&search, &info);
  if (find == nullptr) return phones;
  do {
    if (info.fAuthenticated && GET_COD_MAJOR(info.ulClassofDevice) == COD_MAJOR_PHONE) {
      phones.push_back(FormatBluetoothAddress(info.Address.ullLong));
    }
  } while (::BluetoothFindNextDevice(find, &info));
  ::BluetoothFindDeviceClose(find);
  return phones;
}

int BridgeSocket(uintptr_t far_socket, int accept_ms) {
  const auto remote = std::make_shared<Socket>(static_cast<SOCKET>(far_socket));
  if (!StartWinsock()) return 0;
  auto server =
      std::make_shared<Socket>(::socket(AF_INET, SOCK_STREAM, IPPROTO_TCP));
  if (server->s == INVALID_SOCKET) return 0;
  const BOOL on = TRUE;
  ::setsockopt(server->s, SOL_SOCKET, SO_EXCLUSIVEADDRUSE,
               reinterpret_cast<const char*>(&on), sizeof(on));
  sockaddr_in local = {};
  local.sin_family = AF_INET;
  local.sin_addr.s_addr = ::htonl(INADDR_LOOPBACK);
  int size = sizeof(local);
  if (::bind(server->s, reinterpret_cast<sockaddr*>(&local), size) != 0 ||
      ::listen(server->s, 1) != 0 ||
      ::getsockname(server->s, reinterpret_cast<sockaddr*>(&local), &size) != 0) {
    return 0;
  }
  std::thread([server, remote, accept_ms]() mutable {
    fd_set ready;
    FD_ZERO(&ready);
    FD_SET(server->s, &ready);
    timeval wait = {accept_ms / 1000, (accept_ms % 1000) * 1000};
    if (::select(0, &ready, nullptr, nullptr, &wait) != 1) return;
    const SOCKET accepted = ::accept(server->s, nullptr, nullptr);
    server.reset();  // tek bağlantı
    if (accepted == INVALID_SOCKET) return;
    const auto near_socket = std::make_shared<Socket>(accepted);
    const BOOL no_delay = TRUE;
    ::setsockopt(accepted, IPPROTO_TCP, TCP_NODELAY,
                 reinterpret_cast<const char*>(&no_delay), sizeof(no_delay));
    std::thread([near_socket, remote] { Pump(near_socket, remote); }).detach();
    Pump(remote, near_socket);
  }).detach();
  return ::ntohs(local.sin_port);
}

int OpenBluetoothTunnel(const std::string& address) {
  const uint64_t value = ParseBluetoothAddress(address);
  if (value == 0 || !StartWinsock()) return 0;
  const SOCKET s = ::socket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
  if (s == INVALID_SOCKET) return 0;
  // Kimliği doğrulanmamış ya da şifresiz hat kabul edilmez.
  ULONG on = TRUE;
  SOCKADDR_BTH remote = {};
  remote.addressFamily = AF_BTH;
  remote.btAddr = value;
  remote.serviceClassId = kService;
  if (::setsockopt(s, SOL_RFCOMM, SO_BTH_AUTHENTICATE, reinterpret_cast<const char*>(&on), sizeof(on)) != 0 ||
      ::setsockopt(s, SOL_RFCOMM, SO_BTH_ENCRYPT, reinterpret_cast<const char*>(&on), sizeof(on)) != 0 ||
      ::connect(s, reinterpret_cast<const sockaddr*>(&remote), sizeof(remote)) != 0) {
    ::closesocket(s);
    return 0;
  }
  return BridgeSocket(static_cast<uintptr_t>(s), 10000);
}
