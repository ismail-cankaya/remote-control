import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rc_ui/rc_ui.dart';

/// Önbellekteki dosyayı (`<cache>/view`) Android'in o tür için varsayılan uygulamasıyla, yalnız
/// okuma izniyle açar.
class AndroidFileOpener implements LocalFileOpener {
  static const channel = MethodChannel('io.rcontrol.mobile/downloads');

  @override
  final cache = ViewCache(() async {
    final base = await getApplicationCacheDirectory();
    return Directory('${base.path}/view');
  });

  @override
  Future<bool> open(File file) async {
    if (openKindOf(file.path) == OpenKind.blocked) return false;
    try {
      return await channel.invokeMethod<bool>('openFile', {
            'path': file.path,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }
}
