import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../screens/this_device/admin_gateway.dart';
import 'app_prefs.dart';

/// Etkin ağ ölçülü mü (mobil veri, ölçülü Wi‑Fi)? Telefonda uygulama verir; PC'de sorulmaz.
final meteredProvider = Provider<Future<bool> Function()>(
  (ref) =>
      () async => false,
);

/// Aktarımdan önce mobil veri onayı gerekiyor mu? Ağ türü okunamazsa gerekir: kullanıcı
/// habersiz mobil veri harcamasın.
final mobileDataAskProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    if (!ref.read(appPrefsProvider).askOnMobileData) return false;
    try {
      return await ref
          .read(meteredProvider)()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return true;
    }
  },
);

/// Bu cihazın yerel ağ adresleri (IPv4).
final localAddressesProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return usableAddresses([
    for (final i in list)
      for (final a in i.addresses) a.address,
  ]);
}, retry: (_, _) => null);

/// Loopback ve yalnız bağlantı içi (169.254) adresler başka cihazdan kullanılamaz.
List<String> usableAddresses(Iterable<String> all) => [
  for (final a in {...all})
    if (!a.startsWith('127.') && !a.startsWith('169.254.')) a,
];

/// Bu cihazdaki ajanın dinlediği port; bilinmiyorsa null (satır gösterilmez).
/// PC'de hizmetin bildirdiği değer; telefonda uygulama verir.
final localPortProvider = FutureProvider.autoDispose<int?>((ref) async {
  try {
    return (await ref.watch(agentSettingsProvider.future))?.port;
  } catch (_) {
    return null;
  }
}, retry: (_, _) => null);
