import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'transfers.dart';

/// Bekleyen ve süren aktarım sayısı (menüdeki rozet).
final activeTransfersProvider = Provider<int>(
  (ref) => ref
      .watch(transfersProvider)
      .where(
        (t) =>
            t.status == TransferStatus.queued ||
            t.status == TransferStatus.running,
      )
      .length,
);
