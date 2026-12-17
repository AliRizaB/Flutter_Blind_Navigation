import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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
const _kutuphaneLines = [
  'Kütüphane için rota hazır. Toplam 12,5 metre (yaklaşık 19 adım).',
  'İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin. '
      'Sonraki nokta: Koridor A.',
  'Son olarak sağa dönün ve 7,5 metre (yaklaşık 12 adım) ilerleyin. '
      'Varış noktası: Kütüphane.',
  RouteMessages.repeatHintMulti,
];

/// Seste yalnızca özet + sıradaki adım (sonraki adım kartta söylenir).
final _kutuphaneSpoken = [
  _kutuphaneLines[0],
  _kutuphaneLines[1],
  RouteMessages.continueHint,
  RouteMessages.repeatHintMulti,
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

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.routeLines, _kutuphaneLines);
      expect(tts.spoken, [_kutuphaneSpoken]);
      expect(log, ['stt.stop', 'tts.speak']);
    });

    test(
      'NFC başlangıcı yoksa rota hesaplanmaz, etiket okutması istenir',
      () async {
        stt.say('Kütüphane');
        await settle();

        expect(controller.routeStatus.value, RouteStatus.needsLocation);
        expect(controller.routeLines, [RouteMessages.needsLocation]);
        expect(tts.spoken, [RouteMessages.needsLocation]);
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

    test('boş nihai sonuç: hedef anlaşılamadı', () async {
      await scanTag(girisUid);
      stt.say(' . ');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.emptyDestination);
      expect(controller.routeLines, [RouteMessages.emptyDestination]);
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
        stt.say('Kantin');
        await settle();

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

      expect(tts.spoken, hasLength(1));
      expect(connectionQueries(), 1);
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

      stt.say('Kütüphane'); // yeni istek hemen tamamlanır
      await settle();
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
      stt.say('Kütüphane');
      await settle();
      expect(controller.routeStatus.value, RouteStatus.found);

      await scanTag(koridorUid);
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(
        controller.routeLines.first,
        'Konumunuz: Koridor A. Doğru yoldasınız.',
      );
      expect(
        controller.routeLines[1],
        'Kütüphane için rota hazır. Toplam 7,5 metre (yaklaşık 12 adım).',
      );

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

      stt.say('Kütüphane');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.databaseError);
      expect(controller.routeLines, [RouteMessages.databaseError]);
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

      stt.say('Kütüphane');
      await settle();

      expect(controller.routeStatus.value, RouteStatus.error);
      expect(controller.routeLines, [RouteMessages.error]);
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
      expect(tts.spoken.last, _kutuphaneSpoken);
      // Tekrar düğmesi yok; tekrar yalnızca sesli komutla ("Tekrar et").
      expect(find.text('Yolu tekrar et'), findsNothing);
      semantics.dispose();
    });
  });
}
