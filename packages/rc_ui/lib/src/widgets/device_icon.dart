import 'package:material_ui/material_ui.dart';

/// Cihaz türünün simgesi; tür henüz bilinmiyorsa (eski kayıt) genel cihaz simgesi.
IconData deviceIcon(String? platform) => switch (platform) {
  'windows' => Icons.computer,
  'android' => Icons.smartphone,
  _ => Icons.devices_other,
};
