import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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
  lines.length > 2 ? RouteMessages.repeatHintMulti : RouteMessages.repeatHint,
];

/// Yolculuk sürerken okunan etiketin başlığı.
String _onRoute(String place) => 'Konumunuz: $place. ${RouteMessages.onRoute}';
String _offRoute(String place) =>
    'Konumunuz: $place. ${RouteMessages.offRoute}';

const _girisToP214Header = 'P214 1. katta. Kat değiştirmek için 2 seçenek var.';

const _p214FromElevator = [
  'P214 için rota hazır. Toplam yaklaşık 11 metre (yaklaşık 17 adım).',
  '1. Asansör kapısına sırtınızı verin. Sola dönün ve yaklaşık 10 metre (yaklaşık 15 adım) ilerleyin. Sonraki nokta: P214 kapısı hizası.',
  '2. Sola dönün ve yaklaşık 1 metre (yaklaşık 2 adım) ilerleyin. Varış noktası: P214. Kapıdaki etiketi okutun.',
];

const _p214FromStairs = [
  'P214 için rota hazır. Toplam yaklaşık 8 metre (yaklaşık 12 adım).',
  '1. Merdivene sırtınızı verin. Yaklaşık 0,5 metre (yaklaşık 1 adım) düz ilerleyin. Sonraki nokta: 1. kat merdiven önü.',
  '2. Sağa dönün ve yaklaşık 3 metre (yaklaşık 5 adım) ilerleyin. Sonraki nokta: P214 koridoru, asansör tarafı ucu.',
  '3. Sağa dönün ve yaklaşık 3,5 metre (yaklaşık 5 adım) ilerleyin. Sonraki nokta: P214 kapısı hizası.',
  '4. Sola dönün ve yaklaşık 1 metre (yaklaşık 2 adım) ilerleyin. Varış noktası: P214. Kapıdaki etiketi okutun.',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  var now = DateTime(2026);
  late HomeController controller;

  Future<void> register([Map<String, String> uids = testUids]) async {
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

  group('Sağ giriş → P214 (zemin → 1. kat)', () {
    setUp(register);

    test(
      'iki seçenek sunulur; asansörle çıkış, aynı kat etiketi katı değiştirmez, hedef korunur',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');

        expect(status(), RouteStatus.chooseTransition);
        expect(lines(), [
          _girisToP214Header,
          'Asansör: Zemin kat sağ asansör, yaklaşık 7 metre.',
          'Merdiven: Zemin kat sağ orta merdiven, yaklaşık 7 metre.',
          'Seçmek için "asansör" ya da "merdiven" deyin veya ekrandaki düğmeye dokunun.',
        ]);
        expect(controller.transitionOptions.map((o) => o.label), [
          'Asansör',
          'Merdiven',
        ]);
        expect(tts.spoken.last, lines().join(' '));

        await say('asansör');
        expect(status(), RouteStatus.found);
        expect(
          lines(),
          _route([
            'P214 1. katta. Önce Zemin kat sağ asansör noktasına gidin: toplam yaklaşık 7 metre (yaklaşık 11 adım).',
            '1. Giriş kapısına sırtınızı verin. Sola dönün ve yaklaşık 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat sağ asansör. Etiketi okutun; kat değiştirme talimatı verilecek.',
          ]),
        );
        expect(target(), 'P214');
        expect(controller.transitionOptions, isEmpty);

        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.changeFloor);
        expect(lines(), [
          'Zemin kat sağ asansör doğrulandı.',
          'Asansörle yukarı çıkın ve 1. kata gelin.',
          '1. katta 1. kat sağ asansör etiketini okutun. P214 rotası oradan devam edecek.',
        ]);
        expect(target(), 'P214');

        // Aynı kattaki etiketi tekrar okutmak kat değişimini tamamlamaz.
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.changeFloor);
        expect(lines().first, 'Hâlâ zemin kattasınız; kat değişmedi.');
        expect(lines()[1], 'Asansörle yukarı çıkın ve 1. kata gelin.');
        expect(target(), 'P214');

        await scan('K1_SAG_ASANSOR');
        expect(controller.currentNode.value!.floor, 1);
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

    test('merdivenle çıkış (düğmeyle seçim)', () async {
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
          'P214 1. katta. Önce Zemin kat sağ orta merdiven noktasına gidin: toplam yaklaşık 7 metre (yaklaşık 11 adım).',
          '1. Giriş kapısına sırtınızı verin. Yaklaşık 7 metre (yaklaşık 11 adım) düz ilerleyin. Varış noktası: Zemin kat sağ orta merdiven. Etiketi okutun; kat değiştirme talimatı verilecek.',
        ]),
      );

      await scan('Z_SAG_ORTA_MERDIVEN');
      expect(status(), RouteStatus.changeFloor);
      expect(lines().sublist(1), [
        'Merdivenden yukarı çıkın ve 1. kata gelin.',
        '1. katta 1. kat sağ orta merdiven sahanlığı etiketini okutun. P214 rotası oradan devam edecek.',
      ]);

      await scan('K1_SAG_ORTA_MERDIVEN');
      expect(status(), RouteStatus.found);
      expect(lines(), [
        _onRoute('1. kat sağ orta merdiven sahanlığı'),
        ..._route(_p214FromStairs),
      ]);

      await scan('P214');
      expect(status(), RouteStatus.arrived);
    });

    test(
      'asansör seçilip merdivenden çıkılırsa rota sahanlıktan yeniden hesaplanır',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');
        await say('asansörle');
        await scan('Z_SAG_ASANSOR');
        expect(status(), RouteStatus.changeFloor);

        await scan('K1_SAG_ORTA_MERDIVEN');

        expect(status(), RouteStatus.found);
        expect(lines(), [
          _offRoute('1. kat sağ orta merdiven sahanlığı'),
          ..._route(_p214FromStairs),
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
        expect(lines(), [
          _offRoute('P104'),
          ..._route([
            'P214 1. katta. Önce Zemin kat sağ asansör noktasına gidin: toplam yaklaşık 27,8 metre (yaklaşık 43 adım).',
            '1. Kapıya sırtınızı verin. Sola dönün ve yaklaşık 13,8 metre (yaklaşık 21 adım) ilerleyin. Sonraki nokta: P101 koridoru köşesi.',
            '2. Sağa dönün ve yaklaşık 2,5 metre (yaklaşık 4 adım) ilerleyin. Sonraki nokta: 2 numaralı giriş kavşağı.',
            '3. Sola dönün ve yaklaşık 4,5 metre (yaklaşık 7 adım) ilerleyin. Sonraki nokta: Sağ giriş.',
            '4. Sağa dönün ve yaklaşık 7 metre (yaklaşık 11 adım) ilerleyin. Varış noktası: Zemin kat sağ asansör. Etiketi okutun; kat değiştirme talimatı verilecek.',
          ]),
        ]);
        // Özet + yalnızca ilk talimat; sonraki "tamam" ile okunur.
        expect(
          tts.spoken.last,
          allOf(
            contains('1. adım: Kapıya sırtınızı verin.'),
            isNot(contains('Sağa dönün')),
            endsWith(RouteMessages.stepByStepHint),
          ),
        );
        // 3. talimat ilk kartlı noktaya (Sağ giriş) varır: orada durulur.
        await say('tamam');
        await say('tamam');
        expect(
          tts.spoken.last,
          '3. adım: Sola dönün ve yaklaşık 4,5 metre (yaklaşık 7 adım) '
          'ilerleyin. Sonraki nokta: Sağ giriş. ${RouteMessages.continueHint}',
        );
        expect(target(), 'P214');
      },
    );
  });

  group('seçimi sonradan değiştirme', () {
    setUp(register);

    test('asansör seçildikten sonra başka etiket okutulup "merdiven" '
        'denirse merdivene yönlendirilir; hedef korunur', () async {
      await scan('Z_SAG_GIRIS');
      await goTo('P214');
      await say('asansör');
      await scan('P104');
      expect(lines()[1], contains('Zemin kat sağ asansör noktasına'));

      await say('merdivenden gideyim');
      expect(status(), RouteStatus.found);
      expect(target(), 'P214');
      expect(
        lines().first,
        startsWith(
          'P214 1. katta. Önce Zemin kat sağ orta merdiven noktasına gidin',
        ),
      );

      // Kat değişiminde de geçerli: asansör etiketindeyken "merdiven".
      await scan('Z_SAG_GIRIS');
      await say('asansör');
      await scan('Z_SAG_ASANSOR');
      expect(status(), RouteStatus.changeFloor);
      await say('merdiven');
      expect(status(), RouteStatus.found);
      expect(lines().first, contains('Zemin kat sağ orta merdiven noktasına'));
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

    test(
      'kayıtsız etiketten sonra "asansör" denirse etiket istenir; hedef ve seçenekler korunur',
      () async {
        await scan('Z_SAG_GIRIS');
        await goTo('P214');
        nfc.reportTag('04:00:00:00:00:FF:FF'); // kayıtsız test UID'si
        await settle();

        await say('asansör');
        expect(status(), RouteStatus.needsLocation);
        expect(tts.spoken.last, RouteMessages.needsLocation);
        expect(target(), 'P214');

        await scan('Z_SAG_ORTA_MERDIVEN');
        expect(status(), RouteStatus.chooseTransition);
        expect(lines().first, 'Konumunuz: Zemin kat sağ orta merdiven.');
        expect(
          lines()[2],
          'Merdiven: Zemin kat sağ orta merdiven, bulunduğunuz yer.',
        );
        await say('merdiven');
        expect(status(), RouteStatus.changeFloor);
        expect(lines().first, 'Zemin kat sağ orta merdiven doğrulandı.');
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
        expect(
          lines(),
          _route([
            'P104 için rota hazır. Toplam yaklaşık 20,8 metre (yaklaşık 32 adım).',
            '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre (yaklaşık 7 adım) düz ilerleyin. Sonraki nokta: 2 numaralı giriş kavşağı.',
            '2. Sağa dönün ve yaklaşık 2,5 metre (yaklaşık 4 adım) ilerleyin. Sonraki nokta: P101 koridoru köşesi.',
            '3. Sola dönün ve yaklaşık 13,8 metre (yaklaşık 21 adım) ilerleyin. Varış noktası: P104. Kapıdaki etiketi okutun.',
          ]),
        );
        // Özet + ilk talimat; her "tamam" bir sonrakini okur ve mikrofonu
        // yeniden açar. Son talimattan sonra mikrofon açılmaz.
        expect(
          tts.spoken.last,
          '${lines()[0]} 1. adım: Giriş kapısına sırtınızı verin. Yaklaşık '
          '4,5 metre (yaklaşık 7 adım) düz ilerleyin. Sonraki nokta: 2 '
          'numaralı giriş kavşağı. ${RouteMessages.stepByStepHint}',
        );
        expect(stt.isListening.value, isTrue);

        await say('tamam');
        expect(
          tts.spoken.last,
          '2. adım: Sağa dönün ve yaklaşık 2,5 metre (yaklaşık 4 adım) '
          'ilerleyin. Sonraki nokta: P101 koridoru köşesi.',
        );
        expect(stt.isListening.value, isTrue);

        await say('tamam');
        expect(
          tts.spoken.last,
          '3. adım: Sola dönün ve yaklaşık 13,8 metre (yaklaşık 21 adım) '
          'ilerleyin. Varış noktası: P104. Kapıdaki etiketi okutun. '
          '${RouteMessages.lastStep}',
        );
        expect(stt.isListening.value, isFalse);

        await scan('P104');
        expect(status(), RouteStatus.arrived);
        expect(lines(), ['Hedefe ulaştınız: P104.']);
      },
    );

    test('"tamam" beklenirken hiçbir şey duyulmazsa ne yapılacağı '
        'söylenir', () async {
      await scan('Z_SAG_GIRIS');
      await goTo('P104');
      expect(stt.isListening.value, isTrue);

      stt.handleStatus('done'); // Sessizlik: sonuçsuz bitti.
      await settle();
      expect(tts.spoken.last, RouteMessages.notHeardRetry);
      expect(stt.isListening.value, isTrue, reason: 'bir kez yeniden dinler');

      stt.handleStatus('done'); // Yine sessiz.
      await settle();
      expect(tts.spoken.last, RouteMessages.notHeardStep);

      // Kullanıcı mikrofona dokunup "tamam" der: 2. talimat.
      await say('tamam');
      expect(tts.spoken.last, startsWith('2. adım: '));
    });

    test(
      'P104 → P114 1 numaralı giriş kavşağından geçer; yoldaki ve yol dışındaki etiketler hedefi korur',
      () async {
        await scan('P104');
        await say('pe 104');
        expect(status(), RouteStatus.alreadyThere);

        await goTo("P114'e");
        expect(status(), RouteStatus.found);
        expect(
          lines(),
          _route([
            'P114 için rota hazır. Toplam yaklaşık 37,9 metre (yaklaşık 58 adım).',
            '1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 21,1 metre (yaklaşık 32 adım) ilerleyin. Sonraki nokta: P110 kapısı.',
            '2. Sola dönün ve yaklaşık 6 metre (yaklaşık 9 adım) ilerleyin. Sonraki nokta: P111 kapısı.',
            '3. Sola dönün ve yaklaşık 10,8 metre (yaklaşık 17 adım) ilerleyin. Varış noktası: P114. Kapıdaki etiketi okutun.',
          ]),
        );

        // Yol üzerinde olmayan ama aynı kattaki bir etiket: yeniden rota.
        await scan('Z_SAG_ORTA_MERDIVEN');
        expect(status(), RouteStatus.found);
        expect(target(), 'P114');
        expect(lines().first, _offRoute('Zemin kat sağ orta merdiven'));
        expect(
          lines()[1],
          'P114 için rota hazır. Toplam yaklaşık 56,7 metre (yaklaşık 87 adım).',
        );
        expect(lines()[4], endsWith('Sonraki nokta: P104.'));

        // Yoldaki etiketli nokta: rota oradan devam eder, hedef değişmez.
        await scan('P104');
        expect(status(), RouteStatus.found);
        expect(target(), 'P114');
        expect(lines().first, _onRoute('P104'));
        expect(
          lines()[1],
          'P114 için rota hazır. Toplam yaklaşık 37,9 metre (yaklaşık 58 adım).',
        );

        await scan('P114');
        expect(status(), RouteStatus.arrived);
        expect(target(), isNull);
      },
    );

    test('etiketsiz ara noktalar sesli hedef olamaz', () async {
      await scan('P104');
      await goTo('P114 kapısı');

      // "P114" odası seçilir, ara nokta değil.
      expect(target(), 'P114');
      await say('P111 kapısı');
      expect(target(), isNot('P111 kapısı'));
      await say('merdiven önü');
      expect(status(), RouteStatus.ambiguous);
    });
  });

  group('1. kattan zemine', () {
    setUp(register);

    test('P204 → P104 merdivenle iner, zemin kattan rotaya devam eder', () async {
      await scan('P204');
      await goTo('104');
      expect(status(), RouteStatus.chooseTransition);
      expect(
        lines().first,
        'P104 zemin katta. Kat değiştirmek için 2 seçenek var.',
      );
      expect(lines().sublist(1, 3), [
        'Merdiven: 1. kat sağ orta merdiven sahanlığı, yaklaşık 29 metre.',
        'Asansör: 1. kat sağ asansör, yaklaşık 38 metre.',
      ]);

      await say('merdiven');
      expect(
        lines(),
        _route([
          'P104 zemin katta. Önce 1. kat sağ orta merdiven sahanlığı noktasına gidin: toplam yaklaşık 29 metre (yaklaşık 45 adım).',
          '1. Kapıya sırtınızı verin. Yaklaşık 1 metre (yaklaşık 2 adım) düz ilerleyin. Sonraki nokta: P204 kapısı hizası.',
          '2. Sola dönün ve yaklaşık 25 metre (yaklaşık 38 adım) ilerleyin. Sonraki nokta: P204 koridoru, asansör tarafı ucu.',
          '3. Sağa dönün ve yaklaşık 2,5 metre (yaklaşık 4 adım) ilerleyin. Sonraki nokta: 1. kat merdiven önü.',
          '4. Sağa dönün ve yaklaşık 0,5 metre (yaklaşık 1 adım) ilerleyin. Varış noktası: 1. kat sağ orta merdiven sahanlığı. Etiketi okutun; kat değiştirme talimatı verilecek.',
        ]),
      );

      await scan('K1_SAG_ORTA_MERDIVEN');
      expect(lines(), [
        '1. kat sağ orta merdiven sahanlığı doğrulandı.',
        'Merdivenden aşağı inin ve zemin kata gelin.',
        'Zemin katta Zemin kat sağ orta merdiven etiketini okutun. P104 rotası oradan devam edecek.',
      ]);

      await scan('Z_SAG_ORTA_MERDIVEN');
      expect(status(), RouteStatus.found);
      expect(target(), 'P104');
      expect(lines(), [
        _onRoute('Zemin kat sağ orta merdiven'),
        ..._route([
          'P104 için rota hazır. Toplam yaklaşık 18,8 metre (yaklaşık 29 adım).',
          '1. Merdivene sırtınızı verin. Yaklaşık 2,5 metre (yaklaşık 4 adım) düz ilerleyin. Sonraki nokta: 2 numaralı giriş kavşağı.',
          '2. Sola dönün ve yaklaşık 2,5 metre (yaklaşık 4 adım) ilerleyin. Sonraki nokta: P101 koridoru köşesi.',
          '3. Sola dönün ve yaklaşık 13,8 metre (yaklaşık 21 adım) ilerleyin. Varış noktası: P104. Kapıdaki etiketi okutun.',
        ]),
      ]);

      await scan('P104');
      expect(status(), RouteStatus.arrived);
    });
  });

  group('kısmi eşleştirme: hazır etiketler diğerlerini beklemez', () {
    test(
      'zemin asansör etiketi bağlı değilse yalnızca merdiven sunulur ve seçilir',
      () async {
        await register({...testUids}..remove('Z_SAG_ASANSOR'));
        await scan('Z_SAG_GIRIS');
        await goTo('P214');

        expect(status(), RouteStatus.found);
        expect(
          lines().first,
          'P214 1. katta. Önce Zemin kat sağ orta merdiven noktasına gidin: toplam yaklaşık 7 metre (yaklaşık 11 adım).',
        );
      },
    );

    test('hiçbir geçiş etiketi bağlı değilse nedeni söylenir', () async {
      await register({
        'Z_SAG_GIRIS': testUids['Z_SAG_GIRIS']!,
        'P214': testUids['P214']!,
      });
      await scan('Z_SAG_GIRIS');
      await goTo('P214');

      expect(status(), RouteStatus.noRoute);
      expect(lines(), [
        'P214 1. katta. Kat değiştirmek için Zemin kat sağ asansör ve Zemin kat sağ orta merdiven etiketi henüz eşleştirilmediği için rota başlatılamadı.',
      ]);
    });

    test(
      'hedefin etiketi bağlı değilse varışın doğrulanamayacağı söylenir; diğer kattaki geçiş etiketi bağlı değilse uyarılır',
      () async {
        await register(
          {...testUids}
            ..remove('P114')
            ..remove('K1_SAG_ASANSOR'),
        );
        await scan('P104');
        await goTo('P114');
        expect(
          lines()[lines().length - 2],
          endsWith(
            'Varış noktası: P114. Bu noktanın etiketi henüz eşleştirilmedi; varış doğrulanamaz.',
          ),
        );

        await scan('Z_SAG_ASANSOR');
        await goTo('P214');
        await say('asansör');
        expect(status(), RouteStatus.changeFloor);
        expect(
          lines().last,
          '1. kattaki 1. kat sağ asansör etiketi henüz eşleştirilmedi; 1. katta eşleştirilmiş bir etiketi okutun. P214 rotası oradan devam edecek.',
        );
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
