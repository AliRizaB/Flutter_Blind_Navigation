import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// Bu dosyadaki tüm NFC okumaları SİMÜLE edilir (NfcService.reportTag
// çağrılır). Fiziksel etiketlerle cihazda doğrulanmamıştır.
//
// Yeni harita (batı/doğu): önceki "Sağ giriş → P214" senaryoları "Batı giriş
// → P220" oldu (P214 artık ara nokta). Asansörler de kartsız: asansör kartı
// okutma adımları, aynı durumu sınayan 1. kat oda kartlarıyla değiştirildi.

/// Rota satırlarına eklenen "Tekrar et" ipucu (sesli navigasyon akışı).
List<String> _route(List<String> lines) => [
  ...lines,
  lines.length > 2 ? l10n.repeatHintMulti : l10n.repeatHint,
];

/// Yolculuk sürerken okunan etiketin başlığı.
String _offRoute(String place) => 'Konumunuz: $place. ${l10n.offRoute}';

// Batı girişten P220'ye: en yakın merdiven (7 m) ve asansör (9 m) sunulur,
// adları okunmaz; "merdiven" ya da "asansör" demek yeter. Merdiven daha
// yakın olduğu için önce o okunur (önceki haritada ikisi de 7 m idi).
const _girisToP220Choice = [
  'P220 1. katta. Merdivenle mi, asansörle mi gitmek istersiniz?',
  'Merdiven: 7 metre uzakta.',
  'Asansör: 9 metre uzakta.',
  'Seçmek için "merdiven" ya da "asansör" deyin.',
];

/// Yolculuk sürerken (kart okundu, kat değişti) özet satırı: toplam mesafe
/// yalnızca yolculuğun başında söylenir.
const _p220Continuing = 'Hedef: P220. Rota devam ediyor.';

// Batı girişten asansöre: girişin 2 m ilerisinden sola 7 m. Kısa 1. adım
// (≈3 adım) birleşmez: sonraki adım asansöre varır (tek başına adım).
const _toElevator = [
  '1. Giriş kapısına sırtınızı verin. 2 metre (yaklaşık 3 adım) düz ilerleyin.',
  '2. Sola dönün ve 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat batı asansör.',
];

/// v12: asansör adımları (merdiven gibi kartsız): binme ve iniş ayrı.
const _elevatorUp = [
  'Asansörü çağırın, binin ve 1. kat düğmesine basın.',
  'Asansör 1. katta durup kapı açılınca inin.',
];

// Kat 1 batı merdiveninden P222 üzerinden P220'ye.
const _p220FromStairs = [
  _p220Continuing,
  '1. Merdivene sırtınızı verin. Sağa dönün ve 3,5 metre (yaklaşık 5 adım) ilerleyin. Sonraki nokta: P222.',
  '2. Sağa dönün ve 6 metre (yaklaşık 9 adım) ilerleyin. Varış noktası: P220. Kapıdaki etiketi okutun.',
];

// v9: uygulamanın söylediği her ad kısa addır ("P104 (Oğuzhan Arı ve Burak
// Arslan)", unvansız).
const _p104 = 'P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası';
const _p104Short = 'P104 (Oğuzhan Arı ve Burak Arslan)';
const _p114 = "P114 Alpaslan Kibar ve Faruk Dursun'un odası";
const _p114Short = 'P114 (Alpaslan Kibar ve Faruk Dursun)';
const _p108Short = 'P108 (Burçin Çetin Karabat ve Sevgi Dönmez Maç)';

// Zemin kat batı merdiveninin veri dosyasındaki talimatı (çıkış).
const _upStairsGuidance =
    'Şu an merdivenin önündesiniz. Önünüzde 10 basamak var. Çıktıktan sonra '
    'sağa dönüp 1 adım ilerleyin, tekrar sağa dönüp 10 basamak daha çıkın.';
// Kat 1 batı merdiveninin talimatı (iniş).
const _downStairsGuidance =
    'Şu an merdivenin önündesiniz. Önünüzde 10 basamak var. İndikten sonra '
    'sola dönüp 1 adım ilerleyin, tekrar sola dönüp 10 basamak daha inin.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  var now = DateTime(2026);
  late HomeController controller;

  /// Varsayılan bağlar sahadaki bugünkü durumdur ([fieldTestUids]: kart
  /// alabilen 28 noktanın hepsi; merdivenler ve asansörler tasarım gereği
  /// kartsız).
  Future<void> register([Map<String, String> uids = fieldTestUids]) async {
    final log = <String>[];
    db = FakeDatabase(await pilotTables(uids: uids));
    stt = FakeStt(log);
    tts = FakeTts(log);
    nfc = FakeNfc()..clock = () => now;
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController())..screenReaderOn = () => false;
    await settle();
    tts.spoken.clear();
  }

  tearDown(Get.reset);

  /// Pilot konumunun etiketini okutmayı taklit eder; NfcService'in okuma
  /// yolunu kullanır. Her okumadan önce saat ilerler: kart çekilip yeniden
  /// okutulmuş sayılır (aynı etiket art arda okunabilir).
  Future<void> scan(String key) async {
    now = now.add(const Duration(seconds: 3));
    nfc.reportTag(testUids[key]!);
    await settle();
  }

  Future<void> say(String text) async {
    stt.say(text);
    await settle();
  }

  /// Hedefi söyler, onay sorusunun geldiğini doğrular ve "evet" der. Onay
  /// sorusunun kendisi "hedef onayı" grubunda test edilir.
  Future<void> goTo(String text) async {
    await say(text);
    expect(controller.routeStatus.value, RouteStatus.confirming);
    await say('evet');
  }

  RouteStatus status() => controller.routeStatus.value;
  List<String> lines() => controller.routeLines.toList();
  String? target() => controller.destination.value?.name;
  List<String> choices() => [
    for (final o in controller.transitionOptions)
      o.choiceLabel(controller.transitionOptions),
  ];

  group('Batı giriş → P220 (zemin → 1. kat)', () {
    setUp(register);

    // v12: asansör merdiven gibi ilerler: asansöre yürüyüş, binme ve iniş
    // ayrı adımlardır. Önceki haritada asansör kartlıydı ve asansör kartı
    // okununca binme adımından devam ediliyordu; asansörler artık kartsız.
    test(
      'iki seçenek sunulur; asansörle çıkış adımları, hedef korunur',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');

        expect(status(), RouteStatus.chooseTransition);
        // v9: yalnızca en yakın merdiven ve en yakın asansör.
        expect(lines(), _girisToP220Choice);
        expect(choices(), ['Merdiven', 'Asansör']);
        expect(tts.spoken.last, lines().join(' '));

        await say('asansör');
        expect(status(), RouteStatus.found);
        // v9: başta iki kattaki toplam yürüyüş (9 + 12,5 m) söylenir.
        expect(
          lines(),
          _route([
            'P220 1. katta. Toplam yol 21,5 metre (yaklaşık 33 adım); arada asansörle kat değiştireceksiniz. Önce Zemin kat batı asansör noktasına gidin: 9 metre (yaklaşık 14 adım).',
            ..._toElevator,
            '3. ${_elevatorUp[0]}',
            '4. ${_elevatorUp[1]}',
          ]),
        );
        expect(target(), 'P220');
        expect(controller.transitionOptions, isEmpty);
      },
    );

    test('asansör kart beklemez: "tamam" ile binme, iniş ve 1. kattan '
        'tahmini konumla devam; P220 kartıyla doğrulanır', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P220');
      await say('asansör');

      await say('tamam');
      expect(tts.spoken.last, startsWith('Sola dönün ve 7 metre'));
      await say('tamam');
      expect(tts.spoken.last, _elevatorUp[0]);
      await say('tamam');
      expect(tts.spoken.last, '${_elevatorUp[1]} İnince sonraki adıma geçin.');
      expect(controller.currentNode.value!.key, 'Z_BATI_GIRIS');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(controller.currentNode.value!.key, 'K1_BATI_ASANSOR');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(lines().first, 'Asansörle 1. kata geldiniz.');
      expect(lines()[1], _p220Continuing);
      expect(
        lines()[lines().length - 2],
        endsWith('Varış noktası: P220. Kapıdaki etiketi okutun.'),
      );
      expect(tts.spoken.last, startsWith('Asansörle 1. kata geldiniz. '));

      await scan('P220');
      expect(status(), RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
      expect(lines(), ['Hedefe ulaştınız: P220.']);
      expect(target(), isNull);
    });

    // Merdivende kart yok: kullanıcı mesafeyle merdivene yönlendirilir;
    // merdiven talimatı okunur ve "tamam" beklenir; "tamam" ile 1. kattaki
    // merdivenden (tahmini konum) devam edilir.
    //
    // v9: merdiven talimatı ayrı bir adımdır: merdivenin başına gelince bir
    // "tamam", merdiveni bitirince bir "tamam" daha beklenir.
    test('kartsız merdivenle çıkış (düğmeyle seçim): merdivenin başında '
        '"tamam", talimat, bitince "tamam"; tahmini konumdan devam, P220 '
        'kartıyla doğrulanır', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P220 odasına gitmek istiyorum');
      final stairs = controller.transitionOptions.firstWhere(
        (o) => o.label == 'Merdiven',
      );

      await controller.chooseTransition(stairs);
      await settle();
      expect(status(), RouteStatus.found);
      expect(
        lines(),
        _route([
          'P220 1. katta. Toplam yol 16,5 metre (yaklaşık 25 adım); arada merdivenle kat değiştireceksiniz. Önce Zemin kat batı merdiveni noktasına gidin: 7 metre (yaklaşık 11 adım).',
          '1. Giriş kapısına sırtınızı verin. 7 metre (yaklaşık 11 adım) düz ilerleyin. Varış noktası: Zemin kat batı merdiveni.',
          '2. $_upStairsGuidance',
        ]),
      );
      // Yürüyüş adımı: merdiven talimatı henüz okunmaz. v12: adım
      // numarası okunmaz.
      expect(
        tts.spoken.last,
        allOf(
          contains(l10n.stepCount(2)),
          contains('Giriş kapısına'),
          isNot(contains('1. adım')),
          isNot(contains(_upStairsGuidance)),
          isNot(contains('tamam')),
        ),
      );
      // Adım ekranı açık: adımdan sonra mikrofon kendiliğinden açılmaz.
      expect(stt.isListening.value, isFalse);

      // Merdivenin başında: talimat ayrı adım olarak okunur, yine "tamam".
      await say('tamam');
      expect(
        tts.spoken.last,
        '$_upStairsGuidance '
        'Merdiveni bitirip 1. kata gelince sonraki adıma geçin.',
      );
      expect(stt.isListening.value, isFalse);
      expect(controller.currentNode.value!.key, 'Z_BATI_GIRIS');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(controller.currentNode.value!.key, 'K1_BATI_MERDIVEN');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(target(), 'P220');
      expect(lines(), [
        'Merdivenle 1. kata geldiniz.',
        ..._route(_p220FromStairs),
      ]);
      // Toplam mesafe yeniden söylenmez.
      expect(
        tts.spoken.last,
        allOf(
          startsWith('Merdivenle 1. kata geldiniz.'),
          contains('Sağa dönün ve 3,5 metre'),
          isNot(contains('Toplam')),
          endsWith('Sonraki nokta: P222. Oradaki kartı okutun.'),
        ),
      );

      await scan('P220');
      expect(status(), RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });

    // Önceden asansör kartı okunduktan sonra 1. kattaki P204 kartı okunuyordu.
    // Asansör kartsız; aynı durum (seçilen geçişten başka bir yerden 1. kata
    // gelmek) doğrudan 1. kattaki P202 kartıyla sınanır.
    test(
      'asansör seçilip 1. katta başka bir etiket okunursa rota oradan yeniden hesaplanır',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');
        await say('asansörle');
        expect(status(), RouteStatus.found);

        await scan('P202');

        expect(status(), RouteStatus.found);
        expect(controller.currentNode.value!.floor, 1);
        expect(controller.locationStatus.value, LocationStatus.verified);
        expect(lines(), [
          _offRoute('P202'),
          ..._route([
            _p220Continuing,
            '1. Kapıya sırtınızı verin. Sola dönün ve 6,3 metre (yaklaşık 10 adım) ilerleyin.',
            '2. Sağa dönün ve 5,8 metre (yaklaşık 9 adım) ilerleyin. Sonraki nokta: P222.',
            '3. Sağa dönün ve 6 metre (yaklaşık 9 adım) ilerleyin. Varış noktası: P220. Kapıdaki etiketi okutun.',
          ]),
        ]);
        expect(target(), 'P220');
      },
    );

    test(
      'kat değişmeden aynı kattaki başka bir etiket okunursa seçilen geçişe yönlendirilir, hedef korunur',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');
        await say('asansör');

        await scan('P104');

        expect(status(), RouteStatus.found);
        // HARİTA SORUSU (bkz. rapor): asansör yolu noktası yalnızca girişe
        // bağlı. İçeriden asansöre giden yol giriş kapısına kadar gidip 2 m
        // geri döner ("Geri dönün"). Davranış sabitlensin.
        expect(lines(), [
          _offRoute(_p104Short),
          ..._route([
            'P220 1. katta. Rota devam ediyor; önce Zemin kat batı asansör noktasına gidin.',
            '1. Kapıya sırtınızı verin. Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin.',
            // v12: kısa talimat (4 adım ≤ 5) rota kurulurken sonrakiyle tek
            // adım olur.
            '2. Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Sola dönün ve 4,5 metre (yaklaşık 7 adım) ilerleyin. Sonraki nokta: Batı giriş.',
            '3. Geri dönün ve 2 metre (yaklaşık 3 adım) ilerleyin.',
            '4. Sola dönün ve 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat batı asansör.',
            '5. ${_elevatorUp[0]}',
            '6. ${_elevatorUp[1]}',
          ]),
        ]);
        // Özet + yalnızca ilk talimat; sonraki "tamam" ile okunur.
        expect(
          tts.spoken.last,
          allOf(
            contains('Kapıya sırtınızı verin.'),
            isNot(contains('1. adım')),
            isNot(contains('Sağa dönün')),
            isNot(contains(l10n.stepByStepHint)),
          ),
        );
        // Birleşik 2. adım ilk kartlı noktaya (Batı giriş) varır: orada
        // durulur.
        await say('tamam');
        expect(
          tts.spoken.last,
          'Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. '
          'Sola dönün ve 4,5 metre (yaklaşık 7 adım) ilerleyin. '
          'Sonraki nokta: Batı giriş. ${l10n.continueHint}',
        );
        expect(target(), 'P220');
      },
    );
  });

  group('seçimi sonradan değiştirme', () {
    setUp(register);

    test('asansör seçildikten sonra başka etiket okutulup "merdiven" '
        'denirse en yakın merdivene yönlendirilir; hedef korunur', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P220');
      await say('asansör');
      await scan('P104');
      expect(lines()[1], contains('Zemin kat batı asansör noktasına'));

      // İki merdiven var; en yakını (batı) seçilir. Yeni seçim yolculuğu
      // yeniden başlatır: toplam yol (18,8 + 9,5 m) söylenir.
      await say('merdivenden gideyim');
      expect(status(), RouteStatus.found);
      expect(target(), 'P220');
      expect(
        lines().first,
        allOf(
          startsWith('P220 1. katta. Toplam yol 28,3 metre'),
          contains('Önce Zemin kat batı merdiveni noktasına gidin'),
        ),
      );
      expect(lines()[lines().length - 2], endsWith(_upStairsGuidance));

      // Önceden asansör kartındayken "merdiven" deniyordu; asansör kartsız.
      // Aynı durum: asansör seçili yolculukta, girişte "merdiven".
      await scan('Z_BATI_GIRIS');
      await say('asansör');
      expect(lines()[1], _toElevator[0]);
      await say('merdiven');
      expect(status(), RouteStatus.found);
      expect(lines().first, contains('Zemin kat batı merdiveni noktasına'));
    });

    test('kat değişimi yokken "merdiven" bir yer adı olarak aranır', () async {
      await scan('P104');
      await goTo('P114');
      await say('merdiven');
      expect(status(), isNot(RouteStatus.found));
      expect(target(), isNull);
    });
  });

  group('seçim sırasında konum kaybı', () {
    setUp(register);

    // Önceden konum asansör kartıyla yeniden bulunuyordu ("Asansör:
    // bulunduğunuz yerde."); asansör kartsız, giriş kartıyla sınanır.
    test(
      'kayıtsız etiketten sonra "asansör" denirse etiket istenir; hedef ve seçenekler korunur',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');
        nfc.reportTag('04:00:00:00:00:FF:FF'); // kayıtsız test UID'si
        await settle();

        await say('asansör');
        expect(status(), RouteStatus.needsLocation);
        expect(tts.spoken.last, l10n.needsLocation);
        expect(target(), 'P220');
        expect(choices(), ['Merdiven', 'Asansör']);

        await scan('Z_BATI_GIRIS');
        expect(status(), RouteStatus.chooseTransition);
        expect(lines(), ['Konumunuz: Batı giriş.', ..._girisToP220Choice]);
        await say('asansör');
        expect(status(), RouteStatus.found);
        expect(lines().sublist(1, 3), _toElevator);
      },
    );
  });

  group('aynı kat', () {
    setUp(register);

    test(
      'Batı giriş → P104: 4,5 m düz, sağa 2,5 m, sola P101–P103 kapılarından geçerek P104',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P104');

        expect(status(), RouteStatus.found);
        // Rota metni kısa adı okur (kişi adları, unvansız). P101–P103
        // kartlı ama düz yürüyüşü bölmez.
        expect(
          lines(),
          _route([
            '$_p104Short için rota hazır. Toplam 20,8 metre (yaklaşık 32 adım).',
            '1. Giriş kapısına sırtınızı verin. 4,5 metre (yaklaşık 7 adım) düz ilerleyin.',
            // v12: kısa 2. talimat (2,5 m ≈ 4 adım ≤ 5) rota kurulurken 3.
            // ile tek adım olur.
            '2. Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin. Varış noktası: $_p104Short. Kapıdaki etiketi okutun.',
          ]),
        );
        // Özet + ilk talimat; her "tamam" (ya da "Sonraki adım") bir
        // sonrakini okur. v9: "Talimat" komutu gibi başlar (adım ekranı ve
        // talimat sayısı).
        expect(
          tts.spoken.last,
          '${lines()[0]} ${l10n.stepPanelIntro} '
          '${l10n.stepCount(2)} '
          'Giriş kapısına sırtınızı verin. '
          '4,5 metre (yaklaşık 7 adım) düz ilerleyin.',
        );
        // Adım ekranı açık: "tamam" istenmez, mikrofon kendiliğinden açılmaz.
        expect(stt.isListening.value, isFalse);

        // Birleşik 2. adım; numara ve "Bu son adım" okunmaz.
        final merged =
            'Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. '
            'Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin. '
            'Varış noktası: $_p104Short. Kapıdaki etiketi okutun.';
        await say('tamam');
        expect(tts.spoken.last, merged);
        expect(stt.isListening.value, isFalse);

        // "Tekrar et" birleşik okumayı, "önceki" bir önceki grubu okur.
        await say('tekrar et');
        expect(tts.spoken.last, merged);
        await say('önceki');
        expect(tts.spoken.last, startsWith('Giriş kapısına'));
        await say('tamam');
        expect(tts.spoken.last, merged);

        await scan('P104');
        expect(status(), RouteStatus.arrived);
        expect(lines(), ['Hedefe ulaştınız: $_p104Short.']);
      },
    );

    test('"tamam" beklenirken hiçbir şey duyulmazsa ne yapılacağı '
        'söylenir', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P104');
      // Adım ekranı açıkken mikrofon kendiliğinden açılmaz.
      expect(stt.isListening.value, isFalse);

      // Ekran kapatılınca sesli akış: adım "tamam" ister, mikrofon açılır.
      await controller.closeStepPanel();
      await controller.repeatRoute();
      await settle();
      expect(stt.isListening.value, isTrue);

      stt.handleStatus('done'); // Sessizlik: sonuçsuz bitti.
      await settle();
      expect(tts.spoken.last, l10n.notHeardRetry);
      expect(stt.isListening.value, isTrue, reason: 'bir kez yeniden dinler');

      stt.handleStatus('done'); // Yine sessiz.
      await settle();
      expect(tts.spoken.last, l10n.notHeardStep);

      // Kullanıcı mikrofona dokunup "tamam" der: 2. talimat.
      await say('tamam');
      expect(tts.spoken.last, startsWith('Sağa dönün'));
    });

    test(
      'P104 → P114 elektrik odası (Z_P105) ve P108 geçidinden geçer; yol dışındaki etiketler hedefi korur',
      () async {
        await scan('P104');
        await say('pe 104');
        expect(status(), RouteStatus.alreadyThere);

        // Yeni harita: P104 → P114 20,4 m, üst koridordan P108'e, oradan
        // geçitle P114'e (önceki haritada P118 geçidinden 21 m). P108 kartlı:
        // "Sonraki nokta" kısa adıyla okunur.
        await goTo("P114'e");
        expect(status(), RouteStatus.found);
        expect(
          lines(),
          _route([
            '$_p114Short için rota hazır. Toplam 20,4 metre (yaklaşık 31 adım).',
            '1. Kapıya sırtınızı verin. Sağa dönün ve 13,9 metre (yaklaşık 21 adım) ilerleyin. Sonraki nokta: $_p108Short.',
            '2. Sola dönün ve 6,5 metre (yaklaşık 10 adım) ilerleyin. Varış noktası: $_p114Short. Kapıdaki etiketi okutun.',
          ]),
        );

        // Yol üzerinde olmayan ama aynı kattaki bir etiket: yeniden rota,
        // alt koridorun batı ucundan (P122) girilir. Önceden asansör kartı
        // okutuluyordu; asansör kartsız olduğu için batı giriş kartı.
        await scan('Z_BATI_GIRIS');
        expect(status(), RouteStatus.found);
        expect(target(), _p114);
        expect(lines().first, _offRoute('Batı giriş'));
        // v9: yolculuk sürerken toplam mesafe (35,5 m) söylenmez.
        expect(lines()[1], 'Hedef: $_p114Short. Rota devam ediyor.');
        expect(
          lines()[3],
          contains('Sonraki nokta: P122 (Mustafa Koç ve Bahadır Aktaş).'),
        );

        // Girişten P114'e giden yolda P104 yoktur: hedef korunur ve yeniden
        // hesaplanır.
        await scan('P104');
        expect(status(), RouteStatus.found);
        expect(target(), _p114);
        expect(lines().first, _offRoute(_p104Short));
        expect(lines()[1], 'Hedef: $_p114Short. Rota devam ediyor.');

        await scan('P114');
        expect(status(), RouteStatus.arrived);
        expect(target(), isNull);
      },
    );

    test('etiketsiz ara noktalar sesli hedef olamaz', () async {
      await scan('P104');
      await goTo('P114 kapısı');

      // "P114" odası seçilir, ara nokta değil.
      expect(target(), _p114);
      // "P111 kapısı" odayı bulur; onay sorusu unvansız kısa adı okur.
      await say('P111 kapısı');
      expect(target(), isNot('P111 kapısı'));
      expect(
        lines().single,
        startsWith('P111 (Emre Erol ve Emrullah Tan) hedefine'),
      );
      // Elektrik odası (Z_P105) ara noktadır: hedef olamaz.
      await say('P105');
      expect(status(), RouteStatus.notFound);
      await say('merdiven önü');
      expect(status(), RouteStatus.ambiguous);
    });
  });

  group('1. kattan zemine', () {
    setUp(register);

    // Merdiven kartsız: son adımda iniş talimatı, "tamam" ile zemindeki
    // merdivenden (tahmini konum) devam.
    test('P202 → P104 kartsız merdivenle iner, "tamam" ile zemin kattan '
        'rotaya devam eder', () async {
      await scan('P202');
      await goTo('104');
      expect(status(), RouteStatus.chooseTransition);
      expect(
        lines().first,
        '$_p104Short zemin katta. Merdivenle mi, asansörle mi gitmek '
        'istersiniz?',
      );
      // Yeni 1. kat: P202'den batı merdivenine 8,5 m, batı asansöre 18,5 m.
      // v9: doğudakiler sunulmaz; yalnızca en yakın merdiven ve asansör.
      expect(lines().sublist(1, 3), [
        'Merdiven: 8,5 metre uzakta.',
        'Asansör: 18,5 metre uzakta.',
      ]);

      await say('merdiven');
      expect(
        lines(),
        _route([
          '$_p104Short zemin katta. Toplam yol 27,3 metre (yaklaşık 42 adım); arada merdivenle kat değiştireceksiniz. Önce Kat 1 batı merdiveni noktasına gidin: 8,5 metre (yaklaşık 13 adım).',
          '1. Kapıya sırtınızı verin. Sola dönün ve 6,3 metre (yaklaşık 10 adım) ilerleyin.',
          '2. Sağa dönün ve 2,3 metre (yaklaşık 3 adım) ilerleyin. Varış noktası: Kat 1 batı merdiveni.',
          '3. $_downStairsGuidance',
        ]),
      );
      expect(stt.isListening.value, isFalse);

      // 2. adım kısa (≈3 adım) ama merdivene varır: tek başına okunur ve
      // "tamam" bekler; iniş talimatı ayrı adımdır.
      await say('tamam');
      expect(
        tts.spoken.last,
        'Sağa dönün ve 2,3 metre (yaklaşık 3 adım) ilerleyin. Varış '
        'noktası: Kat 1 batı merdiveni.',
      );
      expect(stt.isListening.value, isFalse);

      // İniş talimatı ve "tamam" istemi.
      await say('tamam');
      expect(
        tts.spoken.last,
        '$_downStairsGuidance '
        'Merdiveni bitirip zemin kata gelince sonraki adıma geçin.',
      );
      expect(stt.isListening.value, isFalse);
      expect(controller.currentNode.value!.key, 'P202');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(target(), _p104);
      expect(controller.currentNode.value!.key, 'Z_BATI_MERDIVEN');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(lines(), [
        'Merdivenle zemin kata geldiniz.',
        ..._route([
          'Hedef: $_p104Short. Rota devam ediyor.',
          // İki kısa talimat sonrakiyle tek adım olur.
          'Merdivene sırtınızı verin. 2,5 metre (yaklaşık 4 adım) düz ilerleyin. Sola dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin. Varış noktası: $_p104Short. Kapıdaki etiketi okutun.',
        ]),
      ]);

      await scan('P104');
      expect(status(), RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });
  });

  group('kısmi eşleştirme: hazır etiketler diğerlerini beklemez', () {
    // Önceden asansör kartı bağlı değilse asansör sunulmuyor, yalnızca
    // merdiven kalınca soru sorulmadan merdiven seçiliyordu. Asansörler
    // artık kartsız: başka hiçbir kart bağlı olmasa da ikisi de sunulur.
    test('yalnızca başlangıç ve hedef kartlıyken de merdiven ve asansör '
        'sunulur', () async {
      await register({
        'Z_BATI_GIRIS': testUids['Z_BATI_GIRIS']!,
        'P220': testUids['P220']!,
      });
      await scan('Z_BATI_GIRIS');
      await goTo('P220');

      expect(status(), RouteStatus.chooseTransition);
      expect(lines(), _girisToP220Choice);
    });

    // Önceden: merdiven yokken asansör kartı bağlı değilse "rota
    // başlatılamadı" deniyordu. Asansör kart beklemediği için artık tek
    // kullanılabilir tür olarak sorulmadan seçilir.
    test('merdiven yoksa asansör sorulmadan seçilir', () async {
      final tables = await pilotTables(
        uids: {
          'Z_BATI_GIRIS': testUids['Z_BATI_GIRIS']!,
          'P220': testUids['P220']!,
        },
      );
      final stairsIds = {
        for (final n in tables[DBConstants.nodeTable]!)
          if (n[DBConstants.nodeKind] == 'stairs') n[DBConstants.nodeId],
      };
      tables[DBConstants.nodeTable]!.removeWhere(
        (n) => stairsIds.contains(n[DBConstants.nodeId]),
      );
      tables[DBConstants.connectionTable]!.removeWhere(
        (c) =>
            stairsIds.contains(c[DBConstants.startNodeId]) ||
            stairsIds.contains(c[DBConstants.destinationNodeId]),
      );
      final log = <String>[];
      db = FakeDatabase(tables);
      stt = FakeStt(log);
      tts = FakeTts(log);
      nfc = FakeNfc()..clock = () => now;
      Get.put<DatabaseService>(FakeDatabaseService(db));
      Get.put<TtsService>(tts);
      Get.put<SttService>(stt);
      Get.put<NfcService>(nfc);
      controller = Get.put(HomeController())..screenReaderOn = () => false;
      await settle();

      await scan('Z_BATI_GIRIS');
      await goTo('P220');

      expect(status(), RouteStatus.found);
      expect(
        lines().first,
        startsWith(
          'P220 1. katta. Toplam yol 21,5 metre (yaklaşık 33 adım); arada '
          'asansörle kat değiştireceksiniz.',
        ),
      );
    });

    test(
      'hedefin etiketi bağlı değilse varışın doğrulanamayacağı söylenir; kartsız asansör yolculuğu durdurmaz',
      () async {
        await register(
          {...fieldTestUids}
            ..remove('P114')
            ..remove('P220'),
        );
        await scan('P104');
        await goTo('P114');
        expect(
          lines()[lines().length - 2],
          endsWith(
            'Varış noktası: $_p114Short. Bu noktanın etiketi henüz eşleştirilmedi; varış doğrulanamaz.',
          ),
        );

        // Önceden 1. kattaki asansör kartının bağlı olmaması sınanıyordu;
        // asansörler kartsız, hedefi kartsız bir 1. kat yolculuğu da başlar.
        await goTo('P220');
        expect(choices(), ['Merdiven', 'Asansör']);
        await say('asansör');
        expect(status(), RouteStatus.found);
        expect(lines()[lines().length - 3], '5. ${_elevatorUp[0]}');
        expect(lines()[lines().length - 2], '6. ${_elevatorUp[1]}');
      },
    );

    test(
      'bağlanmamış etiket okunursa eşleştirme UID\'si ve komut günlüğe yazılır',
      () async {
        await register({});
        final printed = <String>[];
        final original = debugPrint;
        debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
        addTearDown(() => debugPrint = original);

        await scan('P104');

        expect(controller.locationStatus.value, LocationStatus.unknownTag);
        expect(printed, [
          '[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: ${testUids['P104']}',
          '[NFC] Pilot konuma bağlamak için: dart run tool/pilot_uid.dart bagla KONUM ${testUids['P104']}',
        ]);
      },
    );
  });
}
