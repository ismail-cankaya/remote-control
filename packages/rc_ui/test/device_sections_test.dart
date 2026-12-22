import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

List<DeviceSection> ids(List<SectionState> s) => [for (final x in s) x.def.id];

void main() {
  test('Windows ve Android bölümleri', () {
    expect(ids(visibleSections(caps(), 'windows')), [
      DeviceSection.overview,
      DeviceSection.apps, // eski ajan: yalnız İşlemler görünümü
      DeviceSection.files,
      DeviceSection.audio,
      DeviceSection.power,
    ]); // sahte Windows ajanı ekran yeteneği bildirmiyor
    expect(ids(visibleSections(androidCaps(), 'android')), [
      DeviceSection.overview,
      DeviceSection.files,
      DeviceSection.keys,
      DeviceSection.audio,
    ]);
  });

  test('desteklenmeyen listede yok, geçici olan nedeniyle listede', () {
    final s = visibleSections(androidCaps(allFiles: false), 'android');
    final files = s.singleWhere((x) => x.def.id == DeviceSection.files);
    expect(files.enabled, isFalse);
    expect(files.state, CapabilityState.noPermission);

    final audio = visibleSections(
      caps(session: false),
      'windows',
    ).singleWhere((x) => x.def.id == DeviceSection.audio);
    expect(audio.state, CapabilityState.noSession);
    expect(
      ids(visibleSections(caps(except: {Cap.fsRead}), 'windows')),
      isNot(contains(DeviceSection.files)),
    );
  });

  test('yeteneklerden biri kullanılabiliyorsa bölüm açık', () {
    // Oturum yokken kilitle ve oturumu kapat yok, kapatma var.
    final power = visibleSections(
      caps(session: false),
      'windows',
    ).singleWhere((x) => x.def.id == DeviceSection.power);
    expect(power.enabled, isTrue);
  });

  test('yetenekler bilinmiyorken yalnız Genel bakış', () {
    expect(ids(visibleSections(null, 'windows')), [DeviceSection.overview]);
    expect(ids(visibleSections(null, null)), [DeviceSection.overview]);
  });
}
