import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Servisler init() çağrılmadan kaydedilir: donanıma/platforma dokunulmaz,
/// yalnızca Rx durum alanları kullanılır.
Future<void> pumpHome(
  WidgetTester tester, {
  bool sttAvailable = true,
  bool nfcAvailable = true,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(1080, 2220); // 360x740 dp
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  Get.put(TtsService());
  Get.put(SttService()..isAvaliable.value = sttAvailable);
  Get.put(NfcService()..isAvaliable.value = nfcAvailable);
  Get.put(HomeController());

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const HomePage(),
    ),
  );
}

void main() {
  tearDown(Get.reset);

  testWidgets('ana ekran başlık, kart, mikrofon ve NFC durumunu gösterir', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(tester);

    expect(find.text('Dijital Kampüs Asistanı'), findsOneWidget);
    expect(find.text('Manuel Konum Seç'), findsOneWidget);
    expect(find.text('Henüz kullanılamıyor'), findsOneWidget);
    expect(find.text('Hedefi söyle'), findsOneWidget);
    expect(find.textContaining('Basılı'), findsNothing);
    expect(find.text('NFC taraması kapalı'), findsOneWidget);
    expect(find.text('Henüz etiket okunmadı'), findsOneWidget);
    expect(find.text('Konum doğrulanmadı'), findsOneWidget);
    expect(find.text('NFC taramasını başlat'), findsOneWidget);

    expect(
      tester.getSemantics(find.bySemanticsLabel('Hedefi söyle')),
      matchesSemantics(
        label: 'Hedefi söyle',
        hint: 'Dokunun ve gitmek istediğiniz yeri söyleyin.',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Manuel Konum Seç')),
      matchesSemantics(
        label: 'Manuel Konum Seç',
        hint: 'Henüz kullanılamıyor. Bu özellik sonraki sürümde eklenecek.',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('UID okunması konum doğrulamasından ayrı gösterilir', (
    tester,
  ) async {
    await pumpHome(tester);

    // Veritabanı kayıtlı değil (DatabaseService yok) → doğrulanmadı.
    Get.find<NfcService>().lastTagId.value = '04:A1:2B:9C';
    await tester.pumpAndSettle();

    expect(find.text('Okunan etiket: 04:A1:2B:9C'), findsOneWidget);
    expect(find.textContaining('Konum doğrulandı'), findsNothing);
    expect(find.textContaining('Konum doğrulanmadı'), findsOneWidget);
  });

  testWidgets('servisler yoksa durum metinle açıklanır ve düğmeler kapalı', (
    tester,
  ) async {
    await pumpHome(tester, sttAvailable: false, nfcAvailable: false);

    expect(find.text('Ses tanıma kullanılamıyor'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('NFC taramasını başlat'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('NFC kapalı veya desteklenmiyor'), findsOneWidget);
    final nfcButton = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('NFC taramasını başlat'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(nfcButton.onPressed, isNull);
  });

  testWidgets('2x yazı boyutunda taşma olmadan kaydırılabilir', (
    tester,
  ) async {
    await pumpHome(tester, textScale: 2.0);

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('NFC taramasını başlat'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });
}
