import 'package:flutter/foundation.dart';
import 'package:flutter_blind_navigation/l10n/app_strings.dart';
import 'package:flutter_blind_navigation/l10n/strings_en.dart';
import 'package:flutter_blind_navigation/l10n/strings_tr.dart';

export 'package:flutter_blind_navigation/l10n/app_strings.dart';

/// Uygulamanın konuştuğu ve ekranda yazdığı dil.
enum AppLanguage {
  tr('tr', 'tr-TR', 'Türkçe'),
  en('en', 'en-US', 'English');

  /// ISO dil kodu; STT dil listesinde bununla başlayan ilk yerel seçilir.
  final String code;

  /// TTS dili.
  final String ttsLocale;

  /// Dilin kendi dilindeki adı (geliştirici menüsü).
  final String nativeName;

  const AppLanguage(this.code, this.ttsLocale, this.nativeName);

  static AppLanguage? fromCode(String? code) =>
      AppLanguage.values.where((l) => l.code == code).firstOrNull;
}

/// Kayıtlı dil ayarı: telefonun dili ya da sabit bir dil.
enum LanguageSetting {
  system,
  tr,
  en;

  static LanguageSetting fromName(String? name) =>
      LanguageSetting.values.where((s) => s.name == name).firstOrNull ??
      LanguageSetting.system;

  /// Ayarı dile çevirir. "Sistem": telefon Türkçeyse Türkçe, değilse
  /// İngilizce.
  AppLanguage resolve(String systemLanguageCode) => switch (this) {
    LanguageSetting.tr => AppLanguage.tr,
    LanguageSetting.en => AppLanguage.en,
    LanguageSetting.system =>
      systemLanguageCode.toLowerCase() == 'tr'
          ? AppLanguage.tr
          : AppLanguage.en,
  };
}

/// Geçerli dil ve metinleri. Varsayılan Türkçe (testler de Türkçe çalışır);
/// `main.dart` açılışta ayara göre [use] çağırır.
abstract final class L10n {
  static AppLanguage _language = AppLanguage.tr;
  static AppStrings _current = const TrStrings();

  static AppLanguage get language => _language;
  static AppStrings get current => _current;

  /// Dil değişince ekranın yeniden çizilmesi için (`MainApp` dinler).
  static final changes = ValueNotifier<AppLanguage>(AppLanguage.tr);

  static void use(AppLanguage language) {
    _language = language;
    _current = switch (language) {
      AppLanguage.tr => const TrStrings(),
      AppLanguage.en => const EnStrings(),
    };
    changes.value = language;
  }
}

/// Geçerli dildeki metinler: `l10n.onRoute`, `l10n.arrived(name)`.
AppStrings get l10n => L10n.current;
