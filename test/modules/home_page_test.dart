import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

import '../support/fakes.dart';

/// Servisler init() çağrılmadan kaydedilir: donanıma/platforma dokunulmaz,
/// yalnızca Rx durum alanları kullanılır.
Future<void> pumpHome(
  WidgetTester tester, {
  bool sttAvailable = true,
  bool nfcAvailable = true,
  NfcState? nfcState,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(1080, 2220); // 360x740 dp
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  Get.put<TtsService>(FakeTts([]));
  Get.put<SttService>(FakeStt([])..isAvaliable.value = sttAvailable);
  Get.put<NfcService>(
    FakeNfc(
      state: nfcState ?? (nfcAvailable ? NfcState.enabled : NfcState.disabled),
    ),
  );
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
    // "Manuel Konum Seç" konum seçimi sanılıyordu (erişilebilirlik M2): ad
    // artık ne yaptığını söyler; konum seçimi ayrı kartta.
    expect(find.text('Listeden hedef seç'), findsOneWidget);
    expect(find.text('Gitmek istediğiniz yeri listeden seçin'), findsOneWidget);
    expect(find.text('Konumumu listeden seç'), findsOneWidget);
    expect(find.text('Hedefi söyle'), findsOneWidget);
    expect(find.textContaining('Basılı'), findsNothing);
    // Tarama uygulama açılınca kendiliğinden başlar.
    expect(find.text('NFC taraması açık: etiket bekleniyor'), findsOneWidget);
    expect(find.text('Henüz etiket okunmadı'), findsOneWidget);
    expect(find.text('Konum doğrulanmadı'), findsOneWidget);
    expect(find.text('NFC taramasını durdur'), findsOneWidget);
    expect((Get.find<NfcService>() as FakeNfc).startCalls, 1);

    expect(
      tester.getSemantics(find.bySemanticsLabel('Hedefi söyle')),
      matchesSemantics(
        label: 'Hedefi söyle',
        // İpucu kısaldı (L5); "Dokunun." TalkBack'te "iki kez dokunun" ile
        // çelişiyordu (M1).
        hint: l10n.micHintClassic,
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Listeden hedef seç')),
      matchesSemantics(
        label: 'Listeden hedef seç',
        hint: 'Gidilecek yerlerin listesini açar.',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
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
    expect(find.text("NFC kapalı: Ayarlar'dan açın"), findsOneWidget);
    final nfcButton = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('NFC taramasını başlat'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(nfcButton.onPressed, isNull);
  });

  testWidgets('2x yazı boyutunda taşma olmadan kaydırılabilir', (tester) async {
    await pumpHome(tester, textScale: 2.0);

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('NFC taramasını durdur'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'uzun/hatalı STT metni ve rota kartı mikrofon ile NFC düğmesini kaydırmaz',
    (tester) async {
      await pumpHome(tester);
      final controller = Get.find<HomeController>();
      Offset mic() => tester.getTopLeft(find.text('Hedefi söyle'));
      Offset nfc() => tester.getTopLeft(find.text('NFC taramasını durdur'));
      final micBefore = mic();
      final nfcBefore = nfc();

      // Kısa metin → çok uzun metin → rota/hata kartı.
      Get.find<SttService>().recognizedText.value = 'kü';
      await tester.pump();
      expect(mic(), micBefore);
      expect(nfc(), nfcBefore);

      Get.find<SttService>().recognizedText.value =
          'çok uzun bir tanıma sonucu ' * 10;
      await tester.pump();
      expect(nfc(), nfcBefore);

      controller.routeStatus.value = RouteStatus.notFound;
      controller.routeLines.assignAll([
        '"çok uzun" adında kayıtlı bir hedef bulunamadı.',
      ]);
      await tester.pump();
      expect(mic(), micBefore);
      expect(nfc(), nfcBefore);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('telefonda NFC yoksa bu açıkça yazılır', (tester) async {
    await pumpHome(tester, nfcState: NfcState.unsupported);
    await tester.scrollUntilVisible(
      find.text('Bu telefonda NFC yok'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bu telefonda NFC yok'), findsOneWidget);
  });

  testWidgets('TalkBack etiketi dinlerken değişmez (yeniden okunmasın)', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(tester);
    Get.find<SttService>().isListening.value = true;
    await tester.pump();

    expect(find.text('Dinlemeyi durdur'), findsOneWidget); // görünen
    expect(find.bySemanticsLabel('Hedefi söyle'), findsOneWidget); // okunan
    semantics.dispose();
  });

  testWidgets('ekranın boş yerine çift dokunmak dinlemeyi başlatır', (
    tester,
  ) async {
    await pumpHome(tester);
    final stt = Get.find<SttService>();
    final title = find.text('İç Mekân Navigasyonu');

    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(title);
    await tester.pumpAndSettle();

    expect(stt.isListening.value, isTrue);
  });
}
