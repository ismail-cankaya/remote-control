import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:rc_ui/rc_ui.dart';

typedef _ShellExecuteC = IntPtr Function(
  IntPtr hwnd,
  Pointer<Utf16> verb,
  Pointer<Utf16> file,
  Pointer<Utf16> args,
  Pointer<Utf16> dir,
  Int32 show,
);
typedef _ShellExecute = int Function(
  int hwnd,
  Pointer<Utf16> verb,
  Pointer<Utf16> file,
  Pointer<Utf16> args,
  Pointer<Utf16> dir,
  int show,
);

/// Önbellekteki dosyayı (`%LOCALAPPDATA%\RemoteControl\view`) Windows'un varsayılan
/// uygulamasıyla açar. Dosya internetten gelmiş sayılır: Office Korumalı Görünüm'de açar.
class WindowsFileOpener implements LocalFileOpener {
  WindowsFileOpener({Directory? root})
    : cache = ViewCache(() async => root ?? _defaultRoot());

  @override
  final ViewCache cache;

  static Directory _defaultRoot() {
    final base =
        Platform.environment['LOCALAPPDATA'] ??
        '${Platform.environment['USERPROFILE']}\\AppData\\Local';
    return Directory('$base\\RemoteControl\\view');
  }

  @override
  Future<bool> open(File file) async {
    // Çağıran da denetler; yanlışlıkla program çalışmasın.
    if (openKindOf(file.path) == OpenKind.blocked) return false;
    try {
      await File('${file.path}:Zone.Identifier')
          .writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
    } on FileSystemException {
      // NTFS değil: işaret konamaz
    }
    return using((arena) {
      final shellExecute = DynamicLibrary.open('shell32.dll')
          .lookupFunction<_ShellExecuteC, _ShellExecute>('ShellExecuteW');
      final r = shellExecute(
        0,
        nullptr, // varsayılan eylem
        file.path.toNativeUtf16(allocator: arena),
        nullptr,
        nullptr,
        1, // SW_SHOWNORMAL
      );
      return r > 32; // belgelenmiş başarı eşiği
    });
  }
}
