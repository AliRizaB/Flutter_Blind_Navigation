import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/haptics.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// Kalıcı erişilebilirlik testleri (ACCESSIBILITY_FIX_REPORT.md):
// - üç düzen × üç yazı boyutu (1.0 / 1.3 / 2.0) × dört ekran (ana ekran,
//   onay, merdiven/asansör seçimi, adım ekranı): Android/iOS dokunma alanı,
//   etiketli düğmeler, yazı kontrastı, taşma ve TalkBack okuma sırası;
// - düğme yazıları büyük yazıda küçülmez (gerçek Roboto ile ölçülür);
// - hedef/konum listeleri, sessiz kalan hatalar, TalkBack açık/kapalı.
//
// Okuma sırası, TalkBack'in izlediği semantik ağaçtan (traversal order)
// alınır; ekrandaki yer değil, okunacak sıradır.

/// Flutter SDK'daki Roboto: test yazı tipi her harfi 1 em genişliğinde
/// çizdiği için sığdırma ölçümleri gerçekçi olmaz.
final String _fontDir =
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}'
    '/bin/cache/artifacts/material_fonts';
final bool _roboto = File('$_fontDir/roboto-regular.ttf').existsSync();

const _scales = [1.0, 1.3, 2.0];

void main() {
  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late HomeController controller;
  late List<HapticCue> haptics;
  var now = DateTime(2026);

  setUpAll(() async {
    if (!_roboto) return;
    final loader = FontLoader('Roboto');
    for (final name in [
      'roboto-regular',
      'roboto-medium',
      'roboto-bold',
      'roboto-black',
    ]) {
      final file = File('$_fontDir/$name.ttf');
      if (file.existsSync()) {
        loader.addFont(
          Future.value(ByteData.sublistView(file.readAsBytesSync())),
        );
      }
    }
    await loader.load();
  });

  void useTables(Map<String, List<Map<String, Object?>>> tables) {
    final log = <String>[];
    db = FakeDatabase(tables);
    stt = FakeStt(log);
    tts = FakeTts(log);
    nfc = FakeNfc()..clock = () => now;
    haptics = [];
    Haptics.play = (cue) async => haptics.add(cue);
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController())..screenReaderOn = () => false;
  }

  tearDown(() {
    Get.reset();
    Haptics.reset();
  });

  // --- Yardımcılar ---------------------------------------------------------

  /// TalkBack'in okuyacağı adlar, okuma sırasıyla (etiket ya da ipucu
  /// balonu; üst öğeyle birleşenler ayrıca sayılmaz).
  List<String> readingOrder(WidgetTester tester) {
    final root = tester
        .renderObject(find.byType(HomePage))
        .owner!
        .semanticsOwner!
        .rootSemanticsNode!;
    final names = <String>[];
    void visit(SemanticsNode node) {
      final data = node.getSemanticsData();
      final name = data.label.isNotEmpty ? data.label : data.tooltip;
      if (!node.isMergedIntoParent && name.isNotEmpty) {
        names.add(name.replaceAll('\n', ' '));
      }
      node
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .forEach(visit);
    }

    visit(root);
    return names;
  }

  /// [expected] adları (baş kısımları) bu sırayla okunur; ilki ekranda
  /// okunan ilk şeydir. [debugLast]: geliştirici düğmesi en sonda;
  /// `false`: hiç okunmaz (üstte açılan pencere onu gizler).
  void expectOrder(
    WidgetTester tester,
    List<String> expected, {
    bool debugLast = true,
  }) {
    final names = readingOrder(tester);
    final reason = 'okuma sırası: $names';
    var at = -1;
    for (final prefix in expected) {
      final next = names.indexWhere((n) => n.startsWith(prefix), at + 1);
      expect(
        next,
        greaterThan(at),
        reason:
            '"$prefix" yok ya da yerinde '
            'değil; $reason',
      );
      if (at == -1) expect(next, 0, reason: 'ilk okunan "$prefix"; $reason');
      at = next;
    }
    if (debugLast) {
      expect(names.last, l10n.debugTooltip, reason: reason);
    } else {
      expect(names, isNot(contains(l10n.debugTooltip)), reason: reason);
    }
  }

  Future<void> meetsAllGuidelines(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  /// Yazının ekranda çizildiği boyut (dp): yazı ölçeği ve sığdırma dahil.
  double fontOf(WidgetTester tester, String text) {
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(text).first,
    );
    final size = paragraph.text.style!.fontSize!;
    return paragraph.textScaler.scale(size) *
        paragraph.getTransformTo(null).getMaxScaleOnAxis();
  }

  /// 360 × 640 dp telefon, [scale] yazı boyutu, [layout] düzeni.
  Future<void> pumpHome(
    WidgetTester tester,
    HomeLayout layout, {
    double scale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3.0;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final tables = await tester.runAsync(
      () => pilotTables(uids: fieldTestUids),
    );
    useTables(tables!);
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomePage()),
    );
    await tester.pumpAndSettle();
    // Ayarlar yüklendikten sonra: yüklenince düzen ayarı uygulanır.
    controller.layout.value = layout;
    await tester.pumpAndSettle();
    tts.spoken.clear();
  }

  Future<void> scanWest(WidgetTester tester) async {
    now = now.add(const Duration(seconds: 3));
    nfc.reportTag(testUids['Z_BATI_GIRIS']!);
    await tester.pumpAndSettle();
  }

  Future<void> say(WidgetTester tester, String text) async {
    stt.say(text);
    await tester.pumpAndSettle();
  }

  // Beklenen okuma sırası, düzen ve ekran başına.
  final micFirst = ['Hedefi söyle'];
  Map<String, List<String>> ordersFor(HomeLayout layout) => switch (layout) {
    HomeLayout.classic => {
      'home': [
        ...micFirst,
        'NFC ile konum',
        'Dijital Kampüs Asistanı',
        l10n.manualSelect,
        l10n.pickLocation,
      ],
      'confirm': [...micFirst, 'Rota', 'P220', 'NFC ile konum'],
      'choice': [
        ...micFirst,
        'Rota',
        'Merdiven ile git',
        'Asansör ile git',
        'NFC ile konum',
      ],
    },
    HomeLayout.bigMic => {
      'home': [...micFirst, l10n.manualSelect, 'Tekrar et', 'Konum'],
      'confirm': [...micFirst, 'Hayır', 'Evet', 'Konum: Batı giriş'],
      'choice': [...micFirst, 'Merdiven', 'Asansör', 'Konum: Batı giriş'],
    },
    HomeLayout.quadrants => {
      'home': [
        ...micFirst,
        'Tekrar et',
        'Neredeyim',
        l10n.manualSelect,
        'Konum',
      ],
      'confirm': ['Seçim ekranı', 'Vazgeç', 'P220', 'Hayır', 'Evet'],
      'choice': ['Seçim ekranı', 'Vazgeç', 'P220', 'Merdiven', 'Asansör'],
    },
  };
  const stepOrder = [
    'Adım ekranı',
    'Sonraki adım',
    'Önceki adım',
    'Konuş',
    'Neredeyim',
    'Adım ekranını kapat',
    '1. adım / 2',
  ];

  // --- Üç düzen × üç yazı boyutu × dört ekran ------------------------------

  for (final layout in HomeLayout.values) {
    for (final scale in _scales) {
      testWidgets('${layout.name}, yazı ×$scale: ana ekran, onay, merdiven '
          'seçimi ve adım ekranı kurallara uyar; mikrofon önce, geliştirici '
          'düğmesi en son okunur', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpHome(tester, layout, scale: scale);
        final orders = ordersFor(layout);
        // Popup'lı düzende (C) seçim penceresi geliştirici düğmesini örter.
        final overlay = layout == HomeLayout.quadrants;

        expectOrder(tester, orders['home']!);
        await meetsAllGuidelines(tester);

        await scanWest(tester);
        await say(tester, 'P220');
        expect(controller.routeStatus.value, RouteStatus.confirming);
        expectOrder(tester, orders['confirm']!, debugLast: !overlay);
        await meetsAllGuidelines(tester);

        await say(tester, 'evet');
        expect(controller.transitionOptions, isNotEmpty);
        expectOrder(tester, orders['choice']!, debugLast: !overlay);
        await meetsAllGuidelines(tester);

        await say(tester, 'merdiven');
        expect(controller.stepPanelOpen.value, isTrue);
        expectOrder(tester, stepOrder, debugLast: false);
        await meetsAllGuidelines(tester);
        semantics.dispose();
      });
    }
  }

  // --- Büyük yazı: düğme yazıları küçülmez ----------------------------------

  group('büyük yazı (Roboto ile ölçülür)', () {
    /// Her yazı boyutunda [labels] ölçülür; ilk ölçüm ×1.0'dır.
    Future<List<Map<String, double>>> measure(
      WidgetTester tester,
      List<String> labels,
    ) async {
      final sizes = <Map<String, double>>[];
      for (final scale in _scales) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        sizes.add({for (final l in labels) l: fontOf(tester, l)});
      }
      return sizes;
    }

    /// Büyük yazıda hiçbir düğme yazısı ×1.0 boyutundan küçük çizilmez.
    void expectNoShrink(List<Map<String, double>> sizes) {
      for (final label in sizes.first.keys) {
        for (var i = 1; i < sizes.length; i++) {
          expect(
            sizes[i][label],
            greaterThanOrEqualTo(sizes.first[label]! - 0.5),
            reason: '"$label" ×${_scales[i]}: $sizes',
          );
        }
      }
    }

    for (final layout in [HomeLayout.bigMic, HomeLayout.quadrants]) {
      testWidgets('${layout.name}: büyük düğmeler en az 24 dp, yazı '
          'büyüdükçe küçülmez; kısa yazılar büyür', (tester) async {
        await pumpHome(tester, layout);
        final labels = [
          'Hedefi söyle',
          'Tekrar et',
          l10n.manualSelect,
          if (layout == HomeLayout.quadrants) 'Neredeyim',
        ];
        final sizes = await measure(tester, labels);
        for (final label in labels) {
          expect(sizes.first[label], greaterThanOrEqualTo(24), reason: label);
        }
        expectNoShrink(sizes);
        // Önceden sığdırma kutusu yazıyı her boyutta aynı tutuyordu.
        expect(
          sizes.last['Tekrar et']!,
          greaterThan(sizes.first['Tekrar et']! * 1.3),
        );
      }, skip: !_roboto);
    }

    testWidgets('klasik: mikrofon ve liste kartları yazıyla büyür; 2× '
        'yazıda da mikrofon okunur (kaydırılabilir alan hepsini kurar)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, HomeLayout.classic);
      final labels = ['Hedefi söyle', l10n.manualSelect, l10n.pickLocation];
      final sizes = await measure(tester, labels);
      for (final label in labels) {
        expect(sizes.last[label]!, greaterThan(sizes.first[label]! * 1.8));
      }
      // Son ölçüm ×2.0'da: mikrofon ilk okunan.
      expectOrder(tester, ordersFor(HomeLayout.classic)['home']!);
      semantics.dispose();
    }, skip: !_roboto);

    testWidgets('adım ekranı: Kapat ve Neredeyim en az 22 dp, diğerleri en '
        'az 26 dp; yazı büyüdükçe küçülmez', (tester) async {
      await pumpHome(tester, HomeLayout.classic);
      await scanWest(tester);
      await say(tester, 'P220');
      await say(tester, 'evet');
      await say(tester, 'merdiven');
      final labels = [
        'Kapat',
        'Neredeyim',
        'Konuş',
        'Önceki adım',
        'Sonraki adım',
      ];
      final sizes = await measure(tester, labels);
      for (final label in labels) {
        final min = label == 'Kapat' || label == 'Neredeyim' ? 22.0 : 26.0;
        expect(sizes.first[label], greaterThanOrEqualTo(min), reason: label);
      }
      expectNoShrink(sizes);
    }, skip: !_roboto);
  });

  // --- Hedef ve konum listeleri ---------------------------------------------

  group('listeler', () {
    /// Klasik ekranda boş yere çift dokunma mikrofonu açar; tek dokunuş
    /// çift dokunma süresi dolunca işlenir.
    Future<void> tapCard(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
    }

    Future<void> pick(WidgetTester tester, String text) async {
      await tester.scrollUntilVisible(find.textContaining(text), 200);
      final tile = find.textContaining(text).first;
      // TalkBack kapalı: ilk dokunuş adı okur, ikincisi seçer.
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('yazı ×$scale: hedef listesi ve konum listesi kurallara '
          'uyar; açılınca sesle tanıtılır', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpHome(tester, HomeLayout.classic, scale: scale);

        await tapCard(tester, l10n.manualSelect);
        expect(find.text(l10n.pickerTitle), findsOneWidget);
        await meetsAllGuidelines(tester);
        expect(tts.spoken, isNotEmpty, reason: 'liste tanıtımı');
        await tester.tap(find.byTooltip(l10n.back));
        await tester.pumpAndSettle();

        tts.spoken.clear();
        await tapCard(tester, l10n.pickLocation);
        expect(find.text(l10n.locationPickerTitle), findsOneWidget);
        await meetsAllGuidelines(tester);
        expect(tts.spoken, isNotEmpty, reason: 'liste tanıtımı');
        semantics.dispose();
      });
    }

    testWidgets('listeden seçilen konum doğrulanmış sayılmaz (tahmini); '
        'ilk kart okuması doğrular', (tester) async {
      await pumpHome(tester, HomeLayout.classic);
      await tapCard(tester, l10n.pickLocation);
      await pick(tester, 'Batı giriş');
      expect(controller.currentNode.value?.key, 'Z_BATI_GIRIS');
      expect(controller.locationStatus.value, LocationStatus.estimated);

      await scanWest(tester);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });

    testWidgets('konum bilinmeden hedef seçilince "önce konumu seçin" liste '
        'tanıtımıyla tek cümlede söylenir (biri ötekini kesmez)', (
      tester,
    ) async {
      await pumpHome(tester, HomeLayout.bigMic);
      await tester.tap(find.text(l10n.manualSelect));
      await tester.pumpAndSettle();
      await pick(tester, 'P104');
      expect(find.text(l10n.locationPickerTitle), findsOneWidget);
      final intro = tts.spoken.where(
        (t) => t.startsWith(l10n.pickLocationFirst),
      );
      expect(intro, hasLength(1));
      expect(intro.single.length, greaterThan(l10n.pickLocationFirst.length));
      expect(tts.spoken, isNot(contains(l10n.pickLocationFirst)));
    });

    testWidgets('TalkBack açıkken liste tanıtımı okunmaz; konumun neden '
        'sorulduğu yine söylenir', (tester) async {
      await pumpHome(tester, HomeLayout.bigMic);
      controller.screenReaderOn = () => true;
      await tester.tap(find.text(l10n.manualSelect));
      await tester.pumpAndSettle();
      expect(tts.spoken, isEmpty, reason: 'TalkBack sayfayı kendisi okur');

      // TalkBack açık: bir dokunuş seçer.
      await tester.scrollUntilVisible(find.textContaining('P104'), 200);
      await tester.tap(find.textContaining('P104').first);
      await tester.pumpAndSettle();
      expect(find.text(l10n.locationPickerTitle), findsOneWidget);
      expect(tts.spoken, [l10n.pickLocationFirst]);
    });

    testWidgets('liste okunamazsa ya da boşsa sesle söylenir', (tester) async {
      await pumpHome(tester, HomeLayout.bigMic);
      db.failOn[DBConstants.nodeTable] = Exception('disk');
      await tester.tap(find.text(l10n.manualSelect));
      await tester.pumpAndSettle();
      expect(tts.spoken, contains(l10n.placesError));
      await tester.tap(find.byTooltip(l10n.back));
      await tester.pumpAndSettle();

      tts.spoken.clear();
      db.failOn.clear();
      db.tables[DBConstants.nodeTable] = [];
      await tester.tap(find.text(l10n.manualSelect));
      await tester.pumpAndSettle();
      expect(find.text(l10n.noPlaces), findsOneWidget);
      expect(tts.spoken, contains(l10n.noPlaces));
    });
  });

  // --- Sesli/titreşimli geri bildirim, TalkBack açık/kapalı ----------------

  group('geri bildirim', () {
    Future<void> start({bool talkBack = false}) async {
      useTables(await pilotTables(uids: fieldTestUids));
      controller.screenReaderOn = () => talkBack;
      await settle();
    }

    Future<void> scan(String key) async {
      now = now.add(const Duration(seconds: 3));
      nfc.reportTag(testUids[key]!);
      await settle();
    }

    test('kart okunup konum yüklenemezse sesle ve titreşimle söylenir; konum '
        'doğrulanmış gösterilmez', () async {
      await start();
      tts.spoken.clear();
      db.failOn[DBConstants.nodeTable] = Exception('disk');
      await scan('Z_BATI_GIRIS');

      expect(tts.spoken.last, l10n.tagReadError);
      expect(haptics, contains(HapticCue.tagUnknown));
      expect(haptics, isNot(contains(HapticCue.tagKnown)));
      expect(controller.locationStatus.value, LocationStatus.error);
      expect(controller.currentNode.value, isNull);

      // Yeniden okutunca düzelir.
      db.failOn.clear();
      await scan('Z_BATI_GIRIS');
      expect(controller.locationStatus.value, LocationStatus.verified);
      expect(controller.currentNode.value?.key, 'Z_BATI_GIRIS');
    });

    test(
      'TalkBack kapalıyken açılışta uygulamanın hazır olduğu söylenir',
      () async {
        await start();
        expect(tts.spoken, [l10n.appReady]);
      },
    );

    test('TalkBack açıkken açılışta bir şey söylenmez', () async {
      await start(talkBack: true);
      expect(tts.spoken, isEmpty);
    });

    test('açılışta hemen kart okunursa hazır mesajı konumu kesmez', () async {
      useTables(await pilotTables(uids: fieldTestUids));
      nfc.reportTag(testUids['Z_BATI_GIRIS']!);
      await settle();
      expect(controller.locationStatus.value, LocationStatus.verified);
      expect(tts.spoken, isNot(contains(l10n.appReady)));
    });

    test('hazır mesajı, açılırken başlayan yolculuğun talimatlarını '
        'kesmez', () async {
      await start();
      await scan('Z_BATI_GIRIS');
      stt.say('P104');
      await settle();
      stt.say('evet');
      await settle();
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(tts.spoken.where((t) => t == l10n.appReady), hasLength(1));
      expect(tts.spoken.first, l10n.appReady);
      expect(tts.spoken.last, isNot(l10n.appReady));
    });
  });
}
