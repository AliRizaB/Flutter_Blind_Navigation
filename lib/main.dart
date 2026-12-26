import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';
import 'package:get/get.dart';
import 'package:sqflite/sqflite.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dil konuşma servislerinden önce seçilir: TTS ve STT açılışta [L10n]
  // dilini kullanır.
  await Get.putAsync(() => DatabaseService().init());
  await _useSavedLanguage(Get.find<DatabaseService>().db);
  await Get.putAsync(() => TtsService().init());
  await Get.putAsync(() => SttService().init());
  // Yalnızca debug: --dart-define-from-file ile verilen saha verisini yükler.
  await runFieldSeedInDebug(Get.find<DatabaseService>().db);
  await Get.putAsync(() => NfcService().init());

  Get.lazyPut<HomeController>(() => HomeController());
  Get.lazyPut<BasicTestController>(() => BasicTestController());
  runApp(const MainApp());
}

/// Kayıtlı dil ayarını uygular; ayar yoksa ya da "sistem" ise telefonun
/// dili (Türkçe değilse İngilizce).
Future<void> _useSavedLanguage(Database db) async {
  String? saved;
  try {
    saved = await SettingsRepository(db).getString(SettingKeys.language);
  } catch (_) {}
  L10n.use(
    LanguageSetting.fromName(
      saved,
    ).resolve(PlatformDispatcher.instance.locale.languageCode),
  );
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Dil değişince (geliştirici ekranı) bütün ekran yeni dille çizilir.
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: L10n.changes,
      builder: (context, language, _) => MaterialApp(
        title: l10n.appTitle,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // Arayüz dili uygulamanın dilidir, telefonun dili değil. Flutter bu
        // dili Android'e bildirir; TalkBack etiketleri bu dilde okur.
        // Önceden `supportedLocales` yalnızca en-US olduğu için Türkçe
        // etiketler İngilizce sesle okunuyordu (ACCESSIBILITY_AUDIT L3).
        locale: language.locale,
        supportedLocales: [for (final l in AppLanguage.values) l.locale],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: KeyedSubtree(key: ValueKey(language), child: const HomePage()),
      ),
    );
  }
}
