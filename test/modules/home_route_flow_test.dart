import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

import '../support/fakes.dart';
import '../support/route_fixture.dart';

// Varsayılan adım uzunluğu 0,65 m ile.
final _kutuphaneLines = [
  'Kütüphane için rota hazır. Toplam 12,5 metre (yaklaşık 19 adım).',
  'İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin. '
      'Sonraki nokta: Koridor A.',
  'Son olarak sağa dönün ve 7,5 metre (yaklaşık 12 adım) ilerleyin. '
      'Varış noktası: Kütüphane.',
  l10n.repeatHintMulti,
];

/// Seste özet + yalnızca ilk talimat. Koridor A kartlı olduğu için ilk
/// talimat orada durur; sonraki talimat kart okutulunca söylenir.
/// v9: yolculuk "Talimat" komutu gibi başlar: özetten sonra adım ekranı
/// tanıtılır ve talimat sayısı söylenir.
final _kutuphaneSpoken = [
  _kutuphaneLines[0],
  l10n.stepPanelIntro,
  l10n.stepCount(2),
  // v12: adım numarası okunmaz.
  _kutuphaneLines[1],
  l10n.continueHint,
].join(' ');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> log;
  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late NfcService nfc;
  late HomeController controller;

  void registerServices() {
    log = [];
    db = FakeDatabase(routeFixtureTables());
    stt = FakeStt(log);
    tts = FakeTts(log);
    // NFC donanımı yerine, etiket okunduğunda NfcService'in yaptığı gibi
    // lastTagId doğrudan yazılır.
    nfc = FakeNfc();
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController());
  }

  /// Etiket okutur; okununca yapılan konum anonsunu kayıtlardan siler
  /// (anonslar real_cards_flow_test.dart'ta ayrıca doğrulanır).
  Future<void> scanTag(String uid) async {
    nfc.reportTag(uid);
    await settle();
    tts.spoken.clear();
    log.clear();
  }

  /// Hedefi söyler, onay sorusunun geldiğini doğrular ve "evet" der.
  /// Sorudan önceki anonslar ve günlük temizlenir; onay akışının kendisi
  /// "hedef onayı" grubunda test edilir.
  Future<void> sayConfirmed(
    String text, {
    List<String> alternatives = const [],
  }) async {
    stt.say(text, alternatives: alternatives);
    await settle();
    expect(controller.routeStatus.value, RouteStatus.confirming);
    tts.spoken.clear();
    log.clear();
    stt.say('evet');
    await settle();
  }

  int connectionQueries() =>
      db.queriedTables.where((t) => t == DBConstants.connectionTable).length;

  group('STT → rota → TTS', () {
    setUp(registerServices);
    tearDown(Get.reset);

    test('başarılı rota: tarif gösterilir, STT kapandıktan sonra bir kez '
        'okunur', () async {
      await scanTag(girisUid);
      expect(controller.locationStatus.value, LocationStatus.verified);
      log.clear();

      stt.say('  kütüphane. ', partials: ['kü', 'kütüp']);
      await settle();
      expect(controller.routeStatus.value, RouteStatus.confirming);
      expect(controller.routeLines, [l10n.confirm('Kütüphane')]);
      expect(connectionQueries(), 0, reason: 'onaydan önce rota yok');
      tts.spoken.clear();
      log.clear();

      stt.say('evet');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.routeLines, _kutuphaneLines);
      expect(tts.spoken, [_kutuphaneSpoken]);
      expect(log, ['stt.stop', 'tts.speak']);
    });

    group('talimatlar', () {
      Future<void> say(String text) async {
        stt.say(text);
        await settle();
      }

      Future<void> routeToKutuphane() async {
        await scanTag(girisUid);
        await sayConfirmed('kütüphane');
        tts.spoken.clear();
      }

      // v12: numara ve "Bu son adım" okunmaz.
      final step1 = '${_kutuphaneLines[1]} ${l10n.continueHint}';
      final step2 = _kutuphaneLines[2];

      test('kart noktasında "tamam" beklenmez, mikrofon açılmaz', () async {
        await scanTag(girisUid);
        await sayConfirmed('kütüphane');
        expect(log.last, 'tts.speak');
        expect(stt.isListening.value, isFalse);
      });

      test('"talimat" baştan, "tamam" sonrakini okur', () async {
        await routeToKutuphane();

        await say('talimat');
        expect(tts.spoken.single, 'Toplam 2 adım. $step1');

        await say('tamam');
        expect(tts.spoken.last, step2);

        await say('tamam');
        expect(tts.spoken.last, l10n.noMoreSteps);
      });

      test('"tekrar et" o anki adımı, "önceki" bir öncekini okur', () async {
        await routeToKutuphane();
        // v12: yolculukta yalnızca bulunulan adım tekrar okunur.
        await say('tekrar et');
        expect(tts.spoken.last, step1);

        await say('sonraki adım');
        await say('tekrar et');
        expect(tts.spoken.last, step2);

        await say('önceki adım');
        expect(tts.spoken.last, step1);

        await say('önceki adım');
        expect(tts.spoken.last, '${l10n.firstStepAlready} $step1');
      });

      test('rota yokken etkin rota olmadığı söylenir', () async {
        await say('talimat');
        expect(tts.spoken, [l10n.noActiveRoute]);
      });

      test('yeni etiket okununca sıra yeni rotanın başına döner', () async {
        await routeToKutuphane();
        await say('tamam');
        nfc.reportTag(koridorUid);
        await settle();
        expect(
          tts.spoken.last,
          startsWith('Konumunuz: Koridor A. ${l10n.onRoute}'),
        );

        // Yeni rotanın 1. adımı (tek adım: kalan yol).
        await say('tekrar et');
        expect(
          tts.spoken.last,
          'Sağa dönün ve 7,5 metre (yaklaşık 12 adım) ilerleyin. '
          'Varış noktası: Kütüphane.',
        );
      });
    });

    test(
      'NFC başlangıcı yoksa rota hesaplanmaz, etiket okutması istenir',
      () async {
        stt.say('Kütüphane');
        await settle();

        expect(controller.routeStatus.value, RouteStatus.needsLocation);
        expect(controller.routeLines, [l10n.needsLocation]);
        expect(tts.spoken, [l10n.needsLocation]);
        // Açılışta okunan ayarlar dışında veritabanına gidilmez.
        expect(
          db.queriedTables.where((t) => t != DBConstants.settingsTable),
          isEmpty,
        );
      },
    );

    test('kayıtsız etiket geçerli başlangıç sayılmaz', () async {
      await scanTag('04:FF:FF:FF');
      expect(controller.locationStatus.value, LocationStatus.unknownTag);

      stt.say('Kütüphane');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.needsLocation);
      expect(connectionQueries(), 0);
    });

    test('kayıtsız etiketin eşleştirme UID\'si debug günlüğüne birebir '
        'yazılır', () async {
      final printed = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
      addTearDown(() => debugPrint = original);

      await scanTag('TEST-UID-KAYITSIZ');
      await scanTag(girisUid);

      expect(printed, [
        '[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: TEST-UID-KAYITSIZ',
        '[NFC] Pilot konuma bağlamak için: dart run tool/pilot_uid.dart '
            'bagla KONUM TEST-UID-KAYITSIZ',
        '[NFC] Etiket UID: $girisUid → Giriş (node_id: $girisId)',
      ]);
    });

    test('hedef bulunamadı', () async {
      await scanTag(girisUid);
      stt.say('Uzay İstasyonu');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.notFound);
      expect(controller.routeLines, [
        '"Uzay İstasyonu" adında kayıtlı bir hedef bulunamadı.',
      ]);
      expect(tts.spoken, controller.routeLines);
      expect(connectionQueries(), 0);
    });

    test('aynı adlı iki düğüm: hedef belirsiz, ilki seçilmez', () async {
      await scanTag(girisUid);
      stt.say('TUVALET');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.ambiguous);
      expect(controller.routeLines.single, contains('2 kayıtlı yer var'));
      expect(connectionQueries(), 0);
    });

    test('boş nihai sonuç: duyulamadığı söylenir, rota değişmez', () async {
      await scanTag(girisUid);
      stt.say(' . ');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.idle);
      expect(tts.spoken, [l10n.notHeardRetry]);
    });

    test('hiçbir şey duyulmazsa mikrofon bir kez yeniden açılır; ikincide '
        'ne yapılacağı söylenir', () async {
      // Açılıştaki "Uygulama hazır" bildirimi (M6) bu senaryonun konusu değil.
      await settle();
      tts.spoken.clear();
      stt.beginSession();
      stt.handleError('error_speech_timeout');
      await settle();
      expect(tts.spoken, [l10n.notHeardRetry]);
      expect(log.last, 'stt.listen');

      log.clear();
      stt.handleStatus('done'); // Yeniden açılan dinleme de sessiz bitti.
      await settle();
      expect(tts.spoken.last, l10n.notHeard);
      expect(log, isNot(contains('stt.listen')));
    });

    test('ikinci denemede duyulursa normal işlenir', () async {
      await scanTag(girisUid);
      stt.beginSession();
      stt.handleStatus('done');
      await settle();

      stt.say('kütüphane');
      await settle();
      expect(controller.routeStatus.value, RouteStatus.confirming);
    });

    group('diğer tahminler', () {
      test('ilk tahmin anlaşılmazsa yer adı olan tahmin kullanılır', () async {
        await scanTag(girisUid);
        await sayConfirmed(
          'küt hane',
          alternatives: ['kötü hane', 'kütüphane'],
        );

        expect(controller.routeStatus.value, RouteStatus.found);
        expect(controller.destination.value?.name, 'Kütüphane');
      });

      test('ilk tahmin anlaşılırsa o kullanılır', () async {
        await scanTag(girisUid);
        await sayConfirmed('kütüphane', alternatives: ['tekrar et']);
        expect(controller.destination.value?.name, 'Kütüphane');
      });

      test('komut olan tahmin de seçilir ("tamam")', () async {
        expect(await controller.bestHeard(['taman', 'tamam']), 'tamam');
      });

      test('hiçbiri anlaşılmazsa en olası tahmin işlenir', () async {
        expect(await controller.bestHeard(['uzay', 'uzay istasyonu']), 'uzay');
      });
    });

    test('başlangıç hedefle aynı (Türkçe büyük İ ile)', () async {
      await scanTag(girisUid);
      stt.say('GİRİŞ');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.alreadyThere);
      expect(controller.routeLines, ['Zaten hedeftesiniz: Giriş.']);
      expect(tts.spoken, ['Zaten hedeftesiniz: Giriş.']);
    });

    test(
      'SQLite yönü korunur: Kantin → Giriş var, Giriş → Kantin yok',
      () async {
        await scanTag(girisUid);
        await sayConfirmed('Kantin');

        expect(controller.routeStatus.value, RouteStatus.noRoute);
        expect(controller.routeLines, ['Bu konumdan hedefe rota bulunamadı.']);
        expect(tts.spoken, ['Bu konumdan hedefe rota bulunamadı.']);
      },
    );

    test('kısmi STT sonucu rota veya TTS başlatmaz', () async {
      await scanTag(girisUid);
      log.clear();

      stt.beginSession();
      stt.handleResult('Kütüphane', isFinal: false);
      await settle();

      expect(stt.recognizedText.value, 'Kütüphane');
      expect(controller.routeStatus.value, RouteStatus.idle);
      expect(controller.routeLines, isEmpty);
      expect(tts.spoken, isEmpty);
      expect(connectionQueries(), 0);
      expect(log, isEmpty);
    });

    test('aynı nihai sonuç iki kez gelirse tek anons yapılır', () async {
      await scanTag(girisUid);

      stt.say('Kütüphane');
      stt.handleResult('Kütüphane', isFinal: true);
      final session = stt.finalResult.value!.sessionId;
      // Servis dışından aynı oturum tekrar yazılsa bile controller atlar.
      stt.finalResult.value = SttFinalResult(session, 'Kütüphane');
      await settle();

      // Tek anons: onay sorusu. Rota onaydan sonra hesaplanır.
      expect(tts.spoken, [l10n.confirm('Kütüphane')]);
      expect(connectionQueries(), 0);
    });

    test('geç biten eski istek yeni hedefin sonucunu ezmez', () async {
      await scanTag(girisUid);
      final gate = Completer<void>();
      db.beforeQuery = (_) {
        db.beforeQuery = null; // yalnızca ilk sorgu bekler
        return gate.future;
      };

      stt.say('Kantin'); // ilk istek: düğüm sorgusunda bekliyor
      await settle();
      expect(controller.routeStatus.value, RouteStatus.processing);

      await sayConfirmed('Kütüphane'); // yeni istek hemen tamamlanır
      expect(controller.routeStatus.value, RouteStatus.found);

      gate.complete();
      await settle();

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.routeLines, _kutuphaneLines);
      expect(tts.spoken, [_kutuphaneSpoken]);
    });

    test('yolda okunan yeni NFC konumu rotayı yeniden hesaplar; devam eden '
        'eski istek sonucunu yazmaz', () async {
      await scanTag(girisUid);
      await sayConfirmed('Kütüphane');
      expect(controller.routeStatus.value, RouteStatus.found);

      await scanTag(koridorUid);
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(
        controller.routeLines.first,
        'Konumunuz: Koridor A. Doğru yoldasınız.',
      );
      // v9: yolculuk sürerken toplam mesafe yeniden söylenmez.
      expect(controller.routeLines[1], 'Hedef: Kütüphane. Rota devam ediyor.');

      // Hesaplama sürerken başlangıç değişirse sonuç yazılmaz.
      final gate = Completer<void>();
      db.beforeQuery = (_) {
        db.beforeQuery = null;
        return gate.future;
      };
      tts.spoken.clear();
      stt.say('Kütüphane');
      await settle();
      await scanTag(kutuphaneUid);
      gate.complete();
      await settle();

      expect(controller.currentNode.value?.name, 'Kütüphane');
      expect(controller.routeStatus.value, RouteStatus.idle);
      expect(tts.spoken, isEmpty);
    });

    test('SQLite hatası rota yok mesajından ayrı bildirilir', () async {
      await scanTag(girisUid);
      db.failOn[DBConstants.connectionTable] = FakeDatabaseException(
        'disk I/O error',
      );

      await sayConfirmed('Kütüphane');

      expect(controller.routeStatus.value, RouteStatus.databaseError);
      expect(controller.routeLines, [l10n.databaseError]);
    });

    test('tutarsız graf verisi beklenmeyen hata olarak bildirilir', () async {
      await scanTag(girisUid);
      db.tables[DBConstants.connectionTable]!.add({
        DBConstants.connectionId: 99,
        DBConstants.startNodeId: koridorId,
        DBConstants.destinationNodeId: 999,
        DBConstants.distanceMeters: 1.0,
        DBConstants.direction: 'forward',
      });

      await sayConfirmed('Kütüphane');

      expect(controller.routeStatus.value, RouteStatus.error);
      expect(controller.routeLines, [l10n.error]);
    });
  });

  group('ana ekran', () {
    tearDown(Get.reset);

    testWidgets('rota kartı boşta gizli, rota bulununca aynı metni gösterir', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2220);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      registerServices();

      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomePage()),
      );
      expect(find.text('Rota'), findsNothing);

      nfc.reportTag(girisUid);
      await tester.pumpAndSettle();
      stt.say('Kütüphane');
      await tester.pumpAndSettle();
      expect(controller.routeStatus.value, RouteStatus.confirming);
      stt.say('evet');
      await tester.pumpAndSettle();

      // v9: rota bulununca ekranı kaplayan adım ekranı açılır; ilk adım
      // orada yazılıdır. Kapatınca rota kartı görünür.
      expect(controller.stepPanelOpen.value, isTrue);
      expect(find.bySemanticsLabel('Adım ekranını kapat'), findsOneWidget);
      expect(find.textContaining('1. adım / 2: '), findsOneWidget);
      expect(tts.spoken.last, _kutuphaneSpoken);
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(controller.stepPanelOpen.value, isFalse);
      expect(find.bySemanticsLabel('Adım ekranını kapat'), findsNothing);
      expect(tts.spoken.last, l10n.stepPanelClosed);

      await tester.scrollUntilVisible(
        find.text(_kutuphaneLines.last),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Rota'), findsOneWidget);
      for (final line in _kutuphaneLines) {
        expect(find.text(line), findsOneWidget);
      }
      await tester.ensureVisible(find.text(_kutuphaneLines.first));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel(_kutuphaneLines.first)),
        // Canlı bölge değil: uygulama kendi sesiyle okur, TalkBack ayrıca
        // okursa sesler çakışır.
        matchesSemantics(label: _kutuphaneLines.first),
      );
      // Tekrar düğmesi yok; tekrar yalnızca sesli komutla ("Tekrar et").
      expect(find.text('Yolu tekrar et'), findsNothing);
      semantics.dispose();
    });
  });
}
