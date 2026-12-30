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

typedef _CreateFileC = IntPtr Function(
  Pointer<Utf16> name,
  Uint32 access,
  Uint32 share,
  Pointer<Void> security,
  Uint32 disposition,
  Uint32 flags,
  IntPtr template,
);
typedef _CreateFile = int Function(
  Pointer<Utf16> name,
  int access,
  int share,
  Pointer<Void> security,
  int disposition,
  int flags,
  int template,
);
typedef _DeviceIoControlC = Int32 Function(
  IntPtr file,
  Uint32 code,
  Pointer<Void> input,
  Uint32 inputSize,
  Pointer<Void> output,
  Uint32 outputSize,
  Pointer<Uint32> returned,
  Pointer<Void> overlapped,
);
typedef _DeviceIoControl = int Function(
  int file,
  int code,
  Pointer<Void> input,
  int inputSize,
  Pointer<Void> output,
  int outputSize,
  Pointer<Uint32> returned,
  Pointer<Void> overlapped,
);

/// Dosyayı seyrek yapar: sonuna yazınca Windows aradaki yeri doldurmaz. Olmazsa (FAT) dosya
/// olduğu gibi kalır.
Future<void> makeSparse(File file) async => using((arena) {
  final k = DynamicLibrary.open('kernel32.dll');
  final h = k.lookupFunction<_CreateFileC, _CreateFile>('CreateFileW')(
    file.absolute.path.toNativeUtf16(allocator: arena),
    0x40000000, // GENERIC_WRITE
    7, // okuma, yazma, silme paylaşılır
    nullptr,
    3, // OPEN_EXISTING
    0,
    0,
  );
  if (h == -1) return;
  k.lookupFunction<_DeviceIoControlC, _DeviceIoControl>('DeviceIoControl')(
    h,
    0x000900C4, // FSCTL_SET_SPARSE
    nullptr,
    0,
    nullptr,
    0,
    arena<Uint32>(),
    nullptr,
  );
  k.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle')(h);
});

/// Önbellekteki dosyayı (`%LOCALAPPDATA%\RemoteControl\view`) Windows'un varsayılan
/// uygulamasıyla açar. Dosya internetten gelmiş sayılır: Office Korumalı Görünüm'de açar.
class WindowsFileOpener implements LocalFileOpener {
  WindowsFileOpener({Directory? root})
    : cache = ViewCache(() async => root ?? _defaultRoot(), sparse: makeSparse);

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
