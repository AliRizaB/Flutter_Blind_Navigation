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

/// Rota satırlarına eklenen "Tekrar et" ipucu (sesli navigasyon akışı).
List<String> _route(List<String> lines) => [
  ...lines,
  lines.length > 2 ? l10n.repeatHintMulti : l10n.repeatHint,
];

/// Yolculuk sürerken okunan etiketin başlığı.
String _onRoute(String place) => 'Konumunuz: $place. ${l10n.onRoute}';
String _offRoute(String place) => 'Konumunuz: $place. ${l10n.offRoute}';

// Sağ girişten P214'e: asansör ve iki kartsız merdiven var. v9: her türün
// yalnızca en yakını sunulur (sol giriş merdiveni 49,4 m ile elenir), adları
// okunmaz; "merdiven" ya da "asansör" demek yeter. Önceden üç seçenek adıyla
// ("Sağ merdiven: Zemin kat sağ giriş merdiveni ...") okunuyordu.
const _girisToP214Choice = [
  'P214 1. katta. Asansörle mi, merdivenle mi gitmek istersiniz?',
  'Asansör: 7 metre uzakta.',
  'Merdiven: 7 metre uzakta.',
  'Seçmek için "asansör" ya da "merdiven" deyin.',
];

/// Yolculuk sürerken (kart okundu, kat değişti) özet satırı: v9'da toplam
/// mesafe yalnızca yolculuğun başında söylenir.
const _p214Continuing = 'Hedef: P214. Rota devam ediyor.';

// 1. kat kat_1_harita.drawio çiziminden: P214 alt koridorda; asansör P222'nin
// doğusunda (6,5 m), merdiven kavşağı P222'nin kuzeyinde (3 m). Asansörden
// P214'e batıya tek düz yürüyüş (eski pilot: 11 m, kapı hizası üzerinden).
// Önceki özet: "P214 için rota hazır. Toplam 34,2 metre ...".
const _p214FromElevator = [
  _p214Continuing,
  'Asansör kapısına sırtınızı verin. Sola dönün ve 34,2 metre (yaklaşık 53 adım) ilerleyin. Varış noktası: P214. Kapıdaki etiketi okutun.',
];

// Merdiven sahanlığından güneye P222'ye, sonra batıya alt koridor (eski
// pilot: 8 m, merdiven önü ve koridor ucu üzerinden). Önceki özet: "P214
// için rota hazır. Toplam 30,7 metre ...".
// v12: kısa 1. talimat (3 m ≈ 5 adım) rota kurulurken 2. ile tek adım olur;
// tek adım numarasız gösterilir.
const _p214FromStairs = [
  _p214Continuing,
  'Merdivene sırtınızı verin. Sağa dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. Sağa dönün ve 27,7 metre (yaklaşık 43 adım) ilerleyin. Varış noktası: P214. Kapıdaki etiketi okutun.',
];

/// v12: asansör adımları (merdiven gibi kartsız): binme ve iniş ayrı.
const _elevatorUp = [
  'Asansörü çağırın, binin ve 1. kat düğmesine basın.',
  'Asansör 1. katta durup kapı açılınca inin.',
];

// Yeni dosyada P104 ve P114 adları kişi adlarını içerir. v9: uygulamanın
// söylediği her ad kısa addır ("P104 (Oğuzhan Arı ve Burak Arslan)",
// unvansız); önceden konum, onay ve varış cümleleri tam adı okuyordu.
const _p104 = 'P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası';
const _p104Short = 'P104 (Oğuzhan Arı ve Burak Arslan)';
const _p114 =
    'P114 Dr. Öğr. Üyesi Alpaslan Kibar odası, Doç. Dr. Faruk Dursun odası';
const _p114Short = 'P114 (Alpaslan Kibar ve Faruk Dursun)';

// Zemin kat sağ giriş merdiveninin veri dosyasındaki talimatı (çıkış).
const _upStairsGuidance =
    'Şu an merdivenin önündesiniz. Önünüzde 10 basamak var. Çıktıktan sonra '
    'sağa dönüp 1 adım ilerleyin, tekrar sağa dönüp 10 basamak daha çıkın.';
// 1. kat sağ giriş merdiveninin talimatı (iniş).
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

  /// Varsayılan bağlar sahadaki bugünkü durumdur ([fieldTestUids]: kartı
  /// takılı 7 konum; sarı odalar ve sol giriş henüz kartsız, merdivenler
  /// tasarım gereği kartsız). Önceden tüm konumlar ve merdivenler kartlıydı
  /// ([testUids]).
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

  group('Sağ giriş → P214 (zemin → 1. kat)', () {
    setUp(register);

    // v12: asansör merdiven gibi ilerler: asansöre yürüyüş, binme ve iniş
    // ayrı adımlardır. Önceden asansör etiketi okutulunca kat değiştirme
    // talimatı verilir, 1. kattaki asansör etiketi beklenirdi.
    test(
      'iki seçenek sunulur; asansörle çıkış adımları, asansör etiketi '
      'okunursa binme adımından devam, hedef korunur',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');

        expect(status(), RouteStatus.chooseTransition);
        // v9: yalnızca en yakın asansör ve en yakın merdiven.
        expect(lines(), _girisToP214Choice);
        expect(choices(), ['Asansör', 'Merdiven']);
        expect(tts.spoken.last, lines().join(' '));

        await say('asansör');
        expect(status(), RouteStatus.found);
        // v9: başta iki kattaki toplam yürüyüş (7 + 34,2 m) söylenir.
        expect(
          lines(),
          _route([
            'P214 1. katta. Toplam yol 41,2 metre (yaklaşık 63 adım); arada asansörle kat değiştireceksiniz. Önce Zemin kat sağ asansör noktasına gidin: 7 metre (yaklaşık 11 adım).',
            '1. Giriş kapısına sırtınızı verin. Sola dönün ve 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat sağ asansör.',
            '2. ${_elevatorUp[0]}',
            '3. ${_elevatorUp[1]}',
          ]),
        );
        expect(target(), 'P214');
        expect(controller.transitionOptions, isEmpty);

        // Asansör etiketi okunursa konum doğrulanır; binme adımından
        // devam edilir.
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.found);
        expect(lines(), [
          _onRoute('Zemin kat sağ asansör'),
          '1. ${_elevatorUp[0]}',
          '2. ${_elevatorUp[1]}',
        ]);
        expect(tts.spoken.last, endsWith(_elevatorUp[0]));
        expect(target(), 'P214');

        // Aynı etiketi tekrar okutmak katı değiştirmez.
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.found);
        expect(controller.currentNode.value!.floor, 0);
        expect(lines()[1], '1. ${_elevatorUp[0]}');

        // 1. kattaki asansör etiketi okunursa oradan devam edilir.
        await scan('K1_SAG_ASANSOR');
        expect(controller.currentNode.value!.floor, 1);
        expect(controller.locationStatus.value, LocationStatus.verified);
        expect(status(), RouteStatus.found);
        expect(lines(), [
          _onRoute('1. kat sağ asansör'),
          ..._route(_p214FromElevator),
        ]);

        await scan('P214');
        expect(status(), RouteStatus.arrived);
        expect(lines(), ['Hedefe ulaştınız: P214.']);
        expect(target(), isNull);
      },
    );

    test('asansör kart beklemez: "tamam" ile binme, iniş ve 1. kattan '
        'tahmini konumla devam; P214 kartıyla doğrulanır', () async {
      await scan('Z_SAG_GIRIS');
      await goTo('P214');
      await say('asansör');

      await say('tamam');
      expect(tts.spoken.last, _elevatorUp[0]);
      await say('tamam');
      expect(
        tts.spoken.last,
        '${_elevatorUp[1]} İnince sonraki adıma geçin.',
      );
      expect(controller.currentNode.value!.key, 'Z_SAG_GIRIS');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(controller.currentNode.value!.key, 'K1_SAG_ASANSOR');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(lines(), [
        'Asansörle 1. kata geldiniz.',
        ..._route(_p214FromElevator),
      ]);
      expect(tts.spoken.last, startsWith('Asansörle 1. kata geldiniz. '));

      await scan('P214');
      expect(status(), RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });

    // Önceden merdivenler kartlıydı: merdiven etiketi okutulunca kat
    // değiştirme talimatı verilir, 1. kattaki sahanlık etiketiyle devam
    // edilirdi. Artık merdivende kart yok: kullanıcı mesafeyle merdivene
    // yönlendirilir; merdiven talimatı okunur ve "tamam" beklenir; "tamam" ile
    // 1. kattaki merdivenden (tahmini konum) devam edilir.
    //
    // v9: merdiven talimatı ayrı bir adımdır. Önceden yürüyüşün son adımına
    // eklenip tek "tamam" ile geçiliyordu; şimdi merdivenin başına gelince
    // bir "tamam", merdiveni bitirince bir "tamam" daha beklenir.
    test('kartsız merdivenle çıkış (düğmeyle seçim): merdivenin başında '
        '"tamam", talimat, bitince "tamam"; tahmini konumdan devam, P214 '
        'kartıyla doğrulanır', () async {
      await scan('Z_SAG_GIRIS');
      await goTo('P214 odasına gitmek istiyorum');
      final stairs = controller.transitionOptions.firstWhere(
        (o) => o.label == 'Merdiven',
      );

      await controller.chooseTransition(stairs);
      await settle();
      expect(status(), RouteStatus.found);
      expect(
        lines(),
        _route([
          'P214 1. katta. Toplam yol 37,7 metre (yaklaşık 58 adım); arada merdivenle kat değiştireceksiniz. Önce Zemin kat sağ giriş merdiveni noktasına gidin: 7 metre (yaklaşık 11 adım).',
          '1. Giriş kapısına sırtınızı verin. 7 metre (yaklaşık 11 adım) düz ilerleyin. Varış noktası: Zemin kat sağ giriş merdiveni.',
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
      expect(controller.currentNode.value!.key, 'Z_SAG_GIRIS');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(controller.currentNode.value!.key, 'K1_SAG_ORTA_MERDIVEN');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(target(), 'P214');
      expect(lines(), [
        'Merdivenle 1. kata geldiniz.',
        ..._route(_p214FromStairs),
      ]);
      // Toplam mesafe yeniden söylenmez.
      expect(
        tts.spoken.last,
        allOf(
          startsWith('Merdivenle 1. kata geldiniz.'),
          contains('Sağa dönün ve 27,7 metre'),
          isNot(contains('Toplam')),
          endsWith('Kapıdaki etiketi okutun.'),
        ),
      );

      await scan('P214');
      expect(status(), RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });

    // Önceden: asansör seçilip 1. kattaki merdiven sahanlığı etiketi
    // okunuyordu. Sahanlıkta artık kart yok; aynı durum (seçilen geçişten
    // başka bir yerden 1. kata gelmek) 1. kattaki P204 kartıyla sınanır.
    test(
      'asansör seçilip 1. katta başka bir etiket okunursa rota oradan yeniden hesaplanır',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');
        await say('asansörle');
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.found);

        await scan('P204');

        expect(status(), RouteStatus.found);
        expect(controller.currentNode.value!.floor, 1);
        expect(lines(), [
          _offRoute('P204'),
          ..._route([
            _p214Continuing,
            '1. Kapıya sırtınızı verin. Sağa dönün ve 22,1 metre (yaklaşık 34 adım) ilerleyin.',
            '2. Sola dönün ve 5,5 metre (yaklaşık 8 adım) ilerleyin.',
            '3. Sola dönün ve 10,8 metre (yaklaşık 17 adım) ilerleyin. Varış noktası: P214. Kapıdaki etiketi okutun.',
          ]),
        ]);
        expect(target(), 'P214');
      },
    );

    test(
      'kat değişmeden aynı kattaki başka bir etiket okunursa seçilen geçişe yönlendirilir, hedef korunur',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');
        await say('asansör');

        await scan('P104');

        expect(status(), RouteStatus.found);
        // Ara nokta adları yeni dosyadan ("P101 koridoru köşesi" → "P101
        // köşesi", "2 numaralı giriş kavşağı" → "Sağ girişin 4,5 metre
        // ilerisi").
        expect(lines(), [
          _offRoute(_p104Short),
          ..._route([
            'P214 1. katta. Rota devam ediyor; önce Zemin kat sağ asansör noktasına gidin.',
            '1. Kapıya sırtınızı verin. Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin.',
            // v12: kısa talimat (4 adım ≤ 5) rota kurulurken sonrakiyle tek
            // adım olur; ara noktalar ("Sonraki nokta") okunmaz.
            '2. Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Sola dönün ve 4,5 metre (yaklaşık 7 adım) ilerleyin. Sonraki nokta: Sağ giriş.',
            '3. Sağa dönün ve 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat sağ asansör.',
            '4. ${_elevatorUp[0]}',
            '5. ${_elevatorUp[1]}',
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
        // Birleşik 2. adım ilk kartlı noktaya (Sağ giriş) varır: orada
        // durulur.
        await say('tamam');
        expect(
          tts.spoken.last,
          'Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. '
          'Sola dönün ve 4,5 metre (yaklaşık 7 adım) ilerleyin. '
          'Sonraki nokta: Sağ giriş. ${l10n.continueHint}',
        );
        expect(target(), 'P214');
      },
    );
  });

  group('seçimi sonradan değiştirme', () {
    setUp(register);

    test('asansör seçildikten sonra başka etiket okutulup "merdiven" '
        'denirse en yakın merdivene yönlendirilir; hedef korunur', () async {
      await scan('Z_SAG_GIRIS');
      await goTo('P214');
      await say('asansör');
      await scan('P104');
      expect(lines()[1], contains('Zemin kat sağ asansör noktasına'));

      // İki merdiven var; en yakını (sağ) seçilir. Yeni seçim yolculuğu
      // yeniden başlatır: toplam yol (18,8 + 30,7 m) söylenir.
      await say('merdivenden gideyim');
      expect(status(), RouteStatus.found);
      expect(target(), 'P214');
      expect(
        lines().first,
        allOf(
          startsWith('P214 1. katta. Toplam yol 49,5 metre'),
          contains('Önce Zemin kat sağ giriş merdiveni noktasına gidin'),
        ),
      );
      expect(lines()[lines().length - 2], endsWith(_upStairsGuidance));

      // Kat değişiminde de geçerli: asansör etiketindeyken "merdiven".
      await scan('Z_SAG_GIRIS');
      await say('asansör');
      await scan('Z_SAG_ASANSOR');
      expect(lines()[1], '1. ${_elevatorUp[0]}');
      await say('merdiven');
      expect(status(), RouteStatus.found);
      expect(
        lines().first,
        contains('Zemin kat sağ giriş merdiveni noktasına'),
      );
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

    // Önceden konum merdiven etiketiyle yeniden bulunuyordu; merdivende artık
    // kart yok, aynı akış asansör etiketiyle sınanır.
    test(
      'kayıtsız etiketten sonra "asansör" denirse etiket istenir; hedef ve seçenekler korunur',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');
        nfc.reportTag('04:00:00:00:00:FF:FF'); // kayıtsız test UID'si
        await settle();

        await say('asansör');
        expect(status(), RouteStatus.needsLocation);
        expect(tts.spoken.last, l10n.needsLocation);
        expect(target(), 'P214');
        expect(choices(), ['Asansör', 'Merdiven']);

        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.chooseTransition);
        expect(lines().first, 'Konumunuz: Zemin kat sağ asansör.');
        expect(lines()[2], 'Asansör: bulunduğunuz yerde.');
        await say('asansör');
        expect(status(), RouteStatus.found);
        expect(lines(), ['1. ${_elevatorUp[0]}', '2. ${_elevatorUp[1]}']);
      },
    );
  });

  group('aynı kat', () {
    setUp(register);

    test(
      'Sağ giriş → P104: 4,5 m düz, sağa 2,5 m, sola P101–P103 kapılarından geçerek P104',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P104');

        expect(status(), RouteStatus.found);
        // Rota metni kısa adı okur (kişi adları, unvansız).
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
      await scan('Z_SAG_GIRIS');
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
      'P104 → P114 P118 geçidinden geçer; yol dışındaki etiketler hedefi korur',
      () async {
        await scan('P104');
        await say('pe 104');
        expect(status(), RouteStatus.alreadyThere);

        // Zemin kat çizimi: P104 ↔ P118 geçidi (6,5 m) yolu 37,9 m'den 21 m'ye
        // indirdi; 1 numaralı giriş kavşağından dolaşılmaz. P118 artık bir
        // oda (kart bekliyor): "Sonraki nokta" kısa adıyla okunur.
        await goTo("P114'e");
        expect(status(), RouteStatus.found);
        expect(
          lines(),
          _route([
            '$_p114Short için rota hazır. Toplam 21 metre (yaklaşık 32 adım).',
            '1. Kapıya sırtınızı verin. 6,5 metre (yaklaşık 10 adım) düz ilerleyin. Sonraki nokta: P118 (Gökçen Turan ve Ahmet Karakiraz).',
            '2. Sağa dönün ve 14,5 metre (yaklaşık 22 adım) ilerleyin. Varış noktası: $_p114Short. Kapıdaki etiketi okutun.',
          ]),
        );

        // Yol üzerinde olmayan ama aynı kattaki bir etiket: yeniden rota,
        // alt koridorun sağ ucundan (P122) girilir. Önceden merdiven etiketi
        // okutuluyordu; merdiven kartsız olduğu için asansör etiketi.
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.found);
        expect(target(), _p114);
        expect(lines().first, _offRoute('Zemin kat sağ asansör'));
        // v9: yolculuk sürerken toplam mesafe (önceden 42,5 m) söylenmez.
        expect(lines()[1], 'Hedef: $_p114Short. Rota devam ediyor.');
        // v12: kısa adım (3 m ≈ 5 adım) alt koridor adımıyla birleşir.
        expect(lines()[4], contains('Sonraki nokta: P122 (Mustafa Koç).'));

        // Asansörden P114'e giden yolda P104 yoktur: hedef korunur ve geçit
        // üzerinden yeniden hesaplanır.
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
      // P111 artık bir oda (sarı, kart bekliyor): "P111 kapısı" odayı bulur,
      // ara noktayı değil.
      await say('P111 kapısı');
      expect(target(), isNot('P111 kapısı'));
      // Onay sorusu unvansız kısa adı okur.
      expect(
        lines().single,
        startsWith('P111 (Emre Erol ve Emrullah Tan) hedefine'),
      );
      await say('merdiven önü');
      expect(status(), RouteStatus.ambiguous);
    });
  });

  group('1. kattan zemine', () {
    setUp(register);

    // Önceden: 1. kat merdiven sahanlığı etiketi okutulunca "aşağı inin",
    // zemindeki merdiven etiketiyle devam. Artık kartsız: son adımda iniş
    // talimatı, "tamam" ile zemindeki merdivenden (tahmini konum) devam.
    test('P204 → P104 kartsız merdivenle iner, "tamam" ile zemin kattan '
        'rotaya devam eder', () async {
      await scan('P204');
      await goTo('104');
      expect(status(), RouteStatus.chooseTransition);
      expect(
        lines().first,
        '$_p104Short zemin katta. Merdivenle mi, asansörle mi gitmek '
        'istersiniz?',
      );
      // 1. kat çizimi: P204 üst koridorda, merdiven kavşağına doğuya 13,75 +
      // kuzeyden 2,5 m (eski pilot: 29 m), asansöre merdiven ve P222
      // üzerinden 25,75 m (eski: 38 m). v9: sol giriş merdiveni (24,6 m)
      // sunulmaz; yalnızca en yakın merdiven ve asansör.
      expect(lines().sublist(1, 3), [
        'Merdiven: 16,3 metre uzakta.',
        'Asansör: 25,8 metre uzakta.',
      ]);

      await say('merdiven');
      expect(
        lines(),
        _route([
          '$_p104Short zemin katta. Toplam yol 35 metre (yaklaşık 54 adım); arada merdivenle kat değiştireceksiniz. Önce Kat 1 sağ giriş merdiveni noktasına gidin: 16,3 metre (yaklaşık 25 adım).',
          '1. Kapıya sırtınızı verin. Sola dönün ve 13,8 metre (yaklaşık 21 adım) ilerleyin.',
          '2. Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Varış noktası: Kat 1 sağ giriş merdiveni.',
          '3. $_downStairsGuidance',
        ]),
      );
      expect(stt.isListening.value, isFalse);

      // 2. adım kısa (≈4 adım) ama merdivene varır: tek başına okunur ve
      // "tamam" bekler; iniş talimatı ayrı adımdır.
      await say('tamam');
      expect(
        tts.spoken.last,
        'Sağa dönün ve 2,5 metre (yaklaşık 4 adım) ilerleyin. Varış '
        'noktası: Kat 1 sağ giriş merdiveni.',
      );
      expect(stt.isListening.value, isFalse);

      // İniş talimatı ve "tamam" istemi; mikrofon açık kalır.
      await say('tamam');
      expect(
        tts.spoken.last,
        '$_downStairsGuidance '
        'Merdiveni bitirip zemin kata gelince sonraki adıma geçin.',
      );
      expect(stt.isListening.value, isFalse);
      expect(controller.currentNode.value!.key, 'P204');

      await say('tamam');
      expect(status(), RouteStatus.found);
      expect(target(), _p104);
      expect(controller.currentNode.value!.key, 'Z_SAG_ORTA_MERDIVEN');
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
    // Önceden iki kartsız merdiven sunuluyor, "merdiven" en yakınını
    // seçiyordu. v9: yalnızca merdiven kalınca soru sorulmaz; en yakın
    // merdivenle rota hemen başlar.
    const viaRightStairs =
        'P214 1. katta. Toplam yol 37,7 metre (yaklaşık 58 adım); '
        'arada merdivenle kat değiştireceksiniz. Önce Zemin kat sağ giriş '
        'merdiveni noktasına gidin: 7 metre (yaklaşık 11 adım).';
    test(
      'zemin asansör etiketi bağlı değilse soru sorulmaz, en yakın merdiven seçilir',
      () async {
        await register({...fieldTestUids}..remove('Z_SAG_ASANSOR'));
        await scan('Z_SAG_GIRIS');
        await goTo('P214');

        expect(status(), RouteStatus.found);
        expect(lines().first, viaRightStairs);
      },
    );

    // Önceden hiçbir geçiş kartı bağlı değilken rota başlatılamıyordu.
    // Merdivenler kart beklemediği için artık her zaman kullanılır.
    test('hiçbir asansör etiketi bağlı değilse kartsız merdivenle rota '
        'başlar', () async {
      await register({
        'Z_SAG_GIRIS': testUids['Z_SAG_GIRIS']!,
        'P214': testUids['P214']!,
      });
      await scan('Z_SAG_GIRIS');
      await goTo('P214');

      expect(status(), RouteStatus.found);
      expect(lines().first, viaRightStairs);
    });

    // "Rota başlatılamadı" nedeni yalnızca merdiveni olmayan bir yolda
    // çıkar: pilot verisinden merdivenler çıkarılarak sınanır.
    test(
      'merdiven yoksa ve asansör etiketi bağlı değilse nedeni söylenir',
      () async {
        final tables = await pilotTables(
          uids: {
            'Z_SAG_GIRIS': testUids['Z_SAG_GIRIS']!,
            'P214': testUids['P214']!,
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

        await scan('Z_SAG_GIRIS');
        await goTo('P214');

        expect(status(), RouteStatus.noRoute);
        expect(lines(), [
          'P214 1. katta. Kat değiştirmek için Zemin kat sağ asansör etiketi henüz eşleştirilmediği için rota başlatılamadı.',
        ]);
      },
    );

    test(
      'hedefin etiketi bağlı değilse varışın doğrulanamayacağı söylenir; diğer kattaki geçiş etiketi bağlı değilse uyarılır',
      () async {
        await register(
          {...fieldTestUids}
            ..remove('P114')
            ..remove('K1_SAG_ASANSOR'),
        );
        await scan('P104');
        await goTo('P114');
        expect(
          lines()[lines().length - 2],
          endsWith(
            'Varış noktası: $_p114Short. Bu noktanın etiketi henüz eşleştirilmedi; varış doğrulanamaz.',
          ),
        );

        await scan('Z_SAG_ASANSOR');
        await goTo('P214');
        // v12: asansör kart beklemez; 1. kattaki asansör etiketinin
        // bağlı olmaması yolculuğu durdurmaz (iniş "tamam" ile).
        await say('asansör');
        expect(status(), RouteStatus.found);
        expect(lines(), ['1. ${_elevatorUp[0]}', '2. ${_elevatorUp[1]}']);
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
