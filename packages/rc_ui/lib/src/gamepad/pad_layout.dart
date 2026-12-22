import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Hazır oyun profilleri (ADR-0040 §2).
enum PadProfile { general, race, shooter, flight, fight }

enum PadKind { button, dpad, stick, pedal }

/// Ekrandaki kol parçaları. Yarışta [gas] ve [brake], uçuşta [throttle] tetikleri kademeli sürer;
/// [center] yalnız telefondadır (eğmenin sıfırı).
enum PadControl {
  ls(PadKind.stick),
  rs(PadKind.stick),
  dpad(PadKind.dpad),
  a(PadKind.button),
  b(PadKind.button),
  x(PadKind.button),
  y(PadKind.button),
  lb(PadKind.button),
  rb(PadKind.button),
  lt(PadKind.button),
  rt(PadKind.button),
  l3(PadKind.button),
  r3(PadKind.button),
  back(PadKind.button),
  start(PadKind.button),
  guide(PadKind.button),
  gas(PadKind.pedal),
  brake(PadKind.pedal),
  throttle(PadKind.pedal),
  center(PadKind.button);

  const PadControl(this.kind);
  final PadKind kind;
}

/// Bir parçanın yeri: [x], [y] güvenli alanın oranı (0–1), [w], [h] tasarım ölçüsü
/// ([padDesignSize]), [scale] kullanıcının büyütmesi.
@immutable
class PadPlace {
  const PadPlace(
    this.x,
    this.y,
    this.w,
    this.h, {
    this.scale = 1,
    this.hidden = false,
  });
  final double x, y, w, h, scale;
  final bool hidden;

  static const minScale = 0.6, maxScale = 2.0;

  PadPlace copyWith({double? x, double? y, double? scale, bool? hidden}) =>
      PadPlace(
        (x ?? this.x).clamp(0, 1).toDouble(),
        (y ?? this.y).clamp(0, 1).toDouble(),
        w,
        h,
        scale: (scale ?? this.scale).clamp(minScale, maxScale).toDouble(),
        hidden: hidden ?? this.hidden,
      );

  @override
  bool operator ==(Object other) =>
      other is PadPlace &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h &&
      other.scale == scale &&
      other.hidden == hidden;

  @override
  int get hashCode => Object.hash(x, y, w, h, scale, hidden);
}

/// Yerleşimlerin çizildiği tuval; daha küçük ekranda parçalar oranlı küçülür.
const padDesignSize = Size(760, 360);

/// Dokunma alanının alt sınırı.
const kMinPadTarget = 44.0;

/// Bir kol düzeni: hazır profil ([custom] false) ya da kullanıcının oyun adıyla kaydettiği.
@immutable
class PadLayout {
  const PadLayout({
    required this.id,
    required this.profile,
    required this.places,
    this.name,
    this.opacity = 1,
    this.stickSens = 1,
    this.tiltMax = 40,
    this.gyroSensX = 1,
    this.gyroSensY = 1,
    this.gyroAlways = false,
    this.invertY = false,
  });

  /// Hazır profilde profil adı, kullanıcının düzeninde rastgele kimlik.
  final String id;

  /// Kullanıcının verdiği ad (oyun); hazır profilde null.
  final String? name;

  /// Hareketin nasıl kullanıldığı ve "İlk hâline döndür"ün kaynağı.
  final PadProfile profile;
  final Map<PadControl, PadPlace> places;
  final double opacity;

  /// Dokunmatik çubuk: büyük değerde daha az parmak hareketi yeter.
  final double stickSens;

  /// Çubuğu sonuna götüren eğim (derece).
  final double tiltMax;

  /// Nişanın yatay ve dikey hassasiyeti.
  final double gyroSensX, gyroSensY;

  /// Nişan: true her zaman, false yalnız LT basılıyken.
  final bool gyroAlways;
  final bool invertY;

  static const minOpacity = 0.3;
  static const minSens = 0.5, maxSens = 2.0;
  static const minTilt = 15.0, maxTilt = 60.0;
  static const minGyro = 0.3, maxGyro = 3.0;

  bool get custom => name != null;

  bool get usesTilt =>
      profile == PadProfile.race || profile == PadProfile.flight;
  bool get usesGyro => profile == PadProfile.shooter;

  factory PadLayout.preset(PadProfile p) => PadLayout(
    id: p.name,
    profile: p,
    places: {..._hidden, ..._presets[p]!},
    tiltMax: p == PadProfile.flight ? 30 : 40,
  );

  PadLayout copyWith({
    String? id,
    String? name,
    Map<PadControl, PadPlace>? places,
    double? opacity,
    double? stickSens,
    double? tiltMax,
    double? gyroSensX,
    double? gyroSensY,
    bool? gyroAlways,
    bool? invertY,
  }) => PadLayout(
    id: id ?? this.id,
    name: name ?? this.name,
    profile: profile,
    places: places ?? this.places,
    opacity: (opacity ?? this.opacity).clamp(minOpacity, 1).toDouble(),
    stickSens: (stickSens ?? this.stickSens).clamp(minSens, maxSens).toDouble(),
    tiltMax: (tiltMax ?? this.tiltMax).clamp(minTilt, maxTilt).toDouble(),
    gyroSensX: (gyroSensX ?? this.gyroSensX).clamp(minGyro, maxGyro).toDouble(),
    gyroSensY: (gyroSensY ?? this.gyroSensY).clamp(minGyro, maxGyro).toDouble(),
    gyroAlways: gyroAlways ?? this.gyroAlways,
    invertY: invertY ?? this.invertY,
  );

  PadLayout place(PadControl c, PadPlace p) =>
      copyWith(places: {...places, c: p});

  /// Algılayıcısı olmayan telefonda eğmenin yerini sol çubuk alır.
  PadLayout withoutMotion() {
    if (!usesTilt) return this;
    final p = {...places};
    p[PadControl.center] = p[PadControl.center]!.copyWith(hidden: true);
    if (p[PadControl.ls]!.hidden) {
      p[PadControl.ls] = const PadPlace(.5, .42, 120, 120);
    }
    return copyWith(places: p);
  }

  /// Adı ve kimliği korur, gerisi hazır profile döner.
  PadLayout reset() => PadLayout.preset(profile).copyWith(id: id, name: name);

  /// Görünen parçaların [area] içindeki dikdörtgenleri; hiçbiri dışarı taşmaz.
  Map<PadControl, Rect> rects(Size area) => {
    for (final MapEntry(:key, :value) in places.entries)
      if (!value.hidden) key: rectOf(value, area),
  };

  /// Eni boyuna eşit parça yuvarlaktır (kayan nokta payıyla).
  static bool isRound(Rect r) => (r.width - r.height).abs() < 0.5;

  static Rect rectOf(PadPlace p, Size area) {
    final u = min(
      area.width / padDesignSize.width,
      area.height / padDesignSize.height,
    );
    double side(double v, double limit) =>
        min(max(v * u * p.scale, kMinPadTarget), limit);
    final w = side(p.w, area.width), h = side(p.h, area.height);
    return Rect.fromLTWH(
      (p.x * area.width - w / 2).clamp(0, area.width - w).toDouble(),
      (p.y * area.height - h / 2).clamp(0, area.height - h).toDouble(),
      w,
      h,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': ?name,
    'profile': profile.name,
    'opacity': opacity,
    'stickSens': stickSens,
    'tiltMax': tiltMax,
    'gyroSensX': gyroSensX,
    'gyroSensY': gyroSensY,
    'gyroAlways': gyroAlways,
    'invertY': invertY,
    'places': {
      for (final MapEntry(:key, :value) in places.entries)
        key.name: [value.x, value.y, value.scale, value.hidden],
    },
  };

  /// Kimliği, adı ya da profili okunamayan düzen null; bozuk parça hazır profildeki yerindedir.
  static PadLayout? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], name = json['name'];
    final profile = PadProfile.values
        .where((p) => p.name == json['profile'])
        .firstOrNull;
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.trim().isEmpty || profile == null) return null;
    final base = PadLayout.preset(profile);
    double? n(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final raw = json['places'];
    return base.copyWith(
      id: id,
      name: name,
      opacity: n(json['opacity']),
      stickSens: n(json['stickSens']),
      tiltMax: n(json['tiltMax']),
      gyroSensX: n(json['gyroSensX']),
      gyroSensY: n(json['gyroSensY']),
      gyroAlways: json['gyroAlways'] == true,
      invertY: json['invertY'] == true,
      places: {
        for (final MapEntry(:key, :value) in base.places.entries)
          key: switch (raw is Map ? raw[key.name] : null) {
            [final x, final y, final s, final bool hidden]
                when n(x) != null && n(y) != null && n(s) != null =>
              value.copyWith(x: n(x), y: n(y), scale: n(s), hidden: hidden),
            _ => value,
          },
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PadLayout &&
      other.id == id &&
      other.name == name &&
      other.profile == profile &&
      other.opacity == opacity &&
      other.stickSens == stickSens &&
      other.tiltMax == tiltMax &&
      other.gyroSensX == gyroSensX &&
      other.gyroSensY == gyroSensY &&
      other.gyroAlways == gyroAlways &&
      other.invertY == invertY &&
      mapEquals(other.places, places);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    profile,
    opacity,
    stickSens,
    tiltMax,
    gyroSensX,
    gyroSensY,
    gyroAlways,
    invertY,
  );
}

/// Seçili düzen: kullanıcınınki, hazır profil ya da (silinmişse) Genel.
PadLayout padLayoutById(String? id, List<PadLayout> custom) =>
    custom.where((l) => l.id == id).firstOrNull ??
    PadLayout.preset(
      PadProfile.values.where((p) => p.name == id).firstOrNull ??
          PadProfile.general,
    );

/// Profilde kullanılmayan parçalar gizlidir; düzenleyicide açılınca burada belirir.
const _hidden = {
  PadControl.ls: PadPlace(.13, .48, 130, 130, hidden: true),
  PadControl.rs: PadPlace(.68, .78, 116, 116, hidden: true),
  PadControl.dpad: PadPlace(.32, .78, 116, 116, hidden: true),
  PadControl.a: PadPlace(.87, .615, 52, 52, hidden: true),
  PadControl.b: PadPlace(.938, .47, 52, 52, hidden: true),
  PadControl.x: PadPlace(.802, .47, 52, 52, hidden: true),
  PadControl.y: PadPlace(.87, .325, 52, 52, hidden: true),
  PadControl.lb: PadPlace(.21, .09, 84, 46, hidden: true),
  PadControl.rb: PadPlace(.79, .09, 84, 46, hidden: true),
  PadControl.lt: PadPlace(.075, .09, 84, 46, hidden: true),
  PadControl.rt: PadPlace(.925, .09, 84, 46, hidden: true),
  PadControl.l3: PadPlace(.1, .86, 46, 46, hidden: true),
  PadControl.r3: PadPlace(.9, .86, 46, 46, hidden: true),
  PadControl.back: PadPlace(.4, .09, 56, 44, hidden: true),
  PadControl.start: PadPlace(.6, .09, 56, 44, hidden: true),
  PadControl.guide: PadPlace(.5, .32, 46, 46, hidden: true),
  PadControl.gas: PadPlace(.89, .64, 110, 210, hidden: true),
  PadControl.brake: PadPlace(.11, .64, 110, 210, hidden: true),
  PadControl.throttle: PadPlace(.075, .6, 84, 220, hidden: true),
  PadControl.center: PadPlace(.5, .42, 84, 46, hidden: true),
};

const _face = {
  PadControl.a: PadPlace(.87, .615, 52, 52),
  PadControl.b: PadPlace(.938, .47, 52, 52),
  PadControl.x: PadPlace(.802, .47, 52, 52),
  PadControl.y: PadPlace(.87, .325, 52, 52),
};

const _menu = {
  PadControl.back: PadPlace(.4, .09, 56, 44),
  PadControl.start: PadPlace(.6, .09, 56, 44),
};

const _presets = <PadProfile, Map<PadControl, PadPlace>>{
  PadProfile.general: {
    ..._face,
    ..._menu,
    PadControl.ls: PadPlace(.13, .48, 130, 130),
    PadControl.rs: PadPlace(.68, .78, 116, 116),
    PadControl.dpad: PadPlace(.32, .78, 116, 116),
    PadControl.lb: PadPlace(.21, .09, 84, 46),
    PadControl.rb: PadPlace(.79, .09, 84, 46),
    PadControl.lt: PadPlace(.075, .09, 84, 46),
    PadControl.rt: PadPlace(.925, .09, 84, 46),
    PadControl.l3: PadPlace(.1, .86, 46, 46),
    PadControl.r3: PadPlace(.9, .86, 46, 46),
    PadControl.guide: PadPlace(.5, .32, 46, 46),
  },
  // İki elle direksiyon gibi: pedallar baş parmaklarda, vites yanlarda.
  PadProfile.race: {
    ..._menu,
    PadControl.brake: PadPlace(.11, .64, 110, 210),
    PadControl.gas: PadPlace(.89, .64, 110, 210),
    PadControl.lb: PadPlace(.09, .1, 100, 50),
    PadControl.rb: PadPlace(.91, .1, 100, 50),
    PadControl.a: PadPlace(.74, .8, 64, 64),
    PadControl.b: PadPlace(.74, .5, 56, 56),
    PadControl.x: PadPlace(.26, .8, 64, 64),
    PadControl.y: PadPlace(.26, .5, 56, 56),
    PadControl.dpad: PadPlace(.5, .78, 116, 116),
    PadControl.center: PadPlace(.5, .42, 84, 46),
  },
  PadProfile.shooter: {
    ..._face,
    ..._menu,
    PadControl.ls: PadPlace(.13, .5, 130, 130),
    PadControl.rs: PadPlace(.68, .78, 116, 116),
    PadControl.dpad: PadPlace(.32, .78, 116, 116),
    PadControl.lt: PadPlace(.08, .12, 100, 62),
    PadControl.rt: PadPlace(.92, .12, 100, 62),
    PadControl.lb: PadPlace(.225, .09, 84, 46),
    PadControl.rb: PadPlace(.775, .09, 84, 46),
    PadControl.l3: PadPlace(.1, .86, 46, 46),
    PadControl.r3: PadPlace(.9, .86, 46, 46),
  },
  PadProfile.flight: {
    ..._face,
    ..._menu,
    PadControl.throttle: PadPlace(.075, .6, 84, 220),
    PadControl.lt: PadPlace(.075, .09, 84, 46),
    PadControl.lb: PadPlace(.21, .09, 84, 46),
    PadControl.rb: PadPlace(.79, .09, 84, 46),
    PadControl.dpad: PadPlace(.29, .72, 116, 116),
    PadControl.rs: PadPlace(.68, .78, 116, 116),
    PadControl.r3: PadPlace(.9, .86, 46, 46),
    PadControl.center: PadPlace(.5, .42, 84, 46),
  },
  PadProfile.fight: {
    ..._menu,
    PadControl.dpad: PadPlace(.17, .6, 170, 170),
    PadControl.x: PadPlace(.64, .42, 72, 72),
    PadControl.y: PadPlace(.76, .42, 72, 72),
    PadControl.rb: PadPlace(.88, .42, 72, 72),
    PadControl.a: PadPlace(.64, .74, 72, 72),
    PadControl.b: PadPlace(.76, .74, 72, 72),
    PadControl.rt: PadPlace(.88, .74, 72, 72),
    PadControl.lt: PadPlace(.075, .09, 84, 46),
    PadControl.lb: PadPlace(.21, .09, 84, 46),
  },
};
