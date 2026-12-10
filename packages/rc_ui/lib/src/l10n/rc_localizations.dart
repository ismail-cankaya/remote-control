import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'rc_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of RcLocalizations
/// returned by `RcLocalizations.of(context)`.
///
/// Applications need to include `RcLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/rc_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: RcLocalizations.localizationsDelegates,
///   supportedLocales: RcLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the RcLocalizations.supportedLocales
/// property.
abstract class RcLocalizations {
  RcLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static RcLocalizations of(BuildContext context) {
    return Localizations.of<RcLocalizations>(context, RcLocalizations)!;
  }

  static const LocalizationsDelegate<RcLocalizations> delegate =
      _RcLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('tr')];

  /// Uygulama ve pencere başlığı
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan Kontrol'**
  String get appTitle;

  /// Cihaz listesi ekranının başlığı
  ///
  /// In tr, this message translates to:
  /// **'Cihazlar'**
  String get devicesTitle;

  /// Hiç eşleşmiş cihaz yokken gösterilen metin
  ///
  /// In tr, this message translates to:
  /// **'Henüz eşleşmiş cihaz yok'**
  String get devicesEmpty;
}

class _RcLocalizationsDelegate extends LocalizationsDelegate<RcLocalizations> {
  const _RcLocalizationsDelegate();

  @override
  Future<RcLocalizations> load(Locale locale) {
    return SynchronousFuture<RcLocalizations>(lookupRcLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_RcLocalizationsDelegate old) => false;
}

RcLocalizations lookupRcLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'tr':
      return RcLocalizationsTr();
  }

  throw FlutterError(
    'RcLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
