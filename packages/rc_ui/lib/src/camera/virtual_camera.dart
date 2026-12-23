import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sanal kameranın bu bilgisayardaki durumu.
class VirtualCameraSupport {
  const VirtualCameraSupport({
    required this.supported,
    required this.installed,
  });

  /// Windows 11.
  final bool supported;

  /// Kurulum programı kamera kaynağını kaydetmiş.
  final bool installed;
}

/// Sanal kamera açılamadı. [denied]: Windows'un gizlilik ayarı engelledi.
class VirtualCameraException implements Exception {
  const VirtualCameraException(this.message, {this.denied = false});
  final String message;
  final bool denied;
  @override
  String toString() => message;
}

/// Telefonun görüntüsünü bütün uygulamalarda kamera olarak gösterir (ADR-0061); aynı anda tek
/// görüntü.
abstract class VirtualCamera {
  Future<VirtualCameraSupport> support();

  /// [trackId] görüntü izini gösterir; olmazsa [VirtualCameraException].
  Future<void> start(String trackId);

  /// Yalnız [trackId] gösteriliyorsa kapatır.
  Future<void> stop(String trackId);
}

/// Yalnız Windows uygulaması verir; telefonda null.
final virtualCameraProvider = Provider<VirtualCamera?>((ref) => null);

final virtualCameraSupportProvider =
    FutureProvider.autoDispose<VirtualCameraSupport?>(
      (ref) async => ref.watch(virtualCameraProvider)?.support(),
      retry: (_, _) => null,
    );
