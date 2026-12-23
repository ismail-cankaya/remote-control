#ifndef RUNNER_BLUETOOTH_TUNNEL_H_
#define RUNNER_BLUETOOTH_TUNNEL_H_

#include <cstdint>
#include <string>
#include <vector>

// Eşli telefona Bluetooth (RFCOMM) bağlantısı (ADR-0042). Çevre taranmaz; köprü yalnız bayt
// taşır, TLS ve parmak izi denetimi Dart ile telefon arasındadır.

// Windows'la eşli telefonların adresleri ("AA:BB:CC:DD:EE:FF").
std::vector<std::string> PairedPhones();

// Telefona bağlanır ve 127.0.0.1'de tek bağlantı alan kapıyı açar; açılamazsa 0. Saniyelerce
// sürebilir: arayüz iş parçacığında çağrılmaz.
int OpenBluetoothTunnel(const std::string& address);

// Bağlı far soketini yerel kapıya bağlar; soketi sahiplenir. Açılamazsa 0 (testler için açık).
int BridgeSocket(uintptr_t far_socket, int accept_ms);

// Adres çevirileri (testler için açık); bozuk metinde 0.
uint64_t ParseBluetoothAddress(const std::string& text);
std::string FormatBluetoothAddress(uint64_t address);

#endif  // RUNNER_BLUETOOTH_TUNNEL_H_
