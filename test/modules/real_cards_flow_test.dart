import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/haptics.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/real_cards.dart';

// Varsayılan adım uzunluğu 0,65 m: 3 m ≈ 5, 5 m ≈ 8, 8 m ≈ 12 adım.
final _aToB = [
  'Toplantı Odası 1 için rota hazır. Toplam 5 metre (yaklaşık 8 adım).',
  '5 metre (yaklaşık 8 adım) düz ilerleyin. '
      'Varış noktası: Toplantı Odası 1, solunuzdaki kapı.',
  l10n.repeatHint,
];
final _aToC = [
  '103 numaralı oda için rota hazır. Toplam 8 metre (yaklaşık 12 adım).',
  'İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin. '
      'Sonraki nokta: Toplantı Odası 1.',
  'Son olarak sağa dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. '
      'Varış noktası: 103 numaralı oda, sağınızdaki kapı.',
  l10n.repeatHintMulti,
];

/// Seste özet + yalnızca ilk talimat okunur. Gerçek kartlarda her nokta
/// kartlı olduğundan ilk talimat bir kart noktasında biter. v9: yolculuğun
/// başında adım ekranı tanıtılır ve talimat sayısı söylenir ("Talimat"
/// komutu gibi).
String _spokenMulti(List<String> lines) => [
  lines[0],
  l10n.stepPanelIntro,
  l10n.stepCount(lines.length - 2),
  // v12: adım numarası okunmaz.
  lines[1],
  l10n.continueHint,
].join(' ');

/// v12: yolculukta "Tekrar et" yalnızca bulunulan adımı okur.
String _currentStep(List<String> lines) => '${lines[1]} ${l10n.continueHint}';

/// Tek talimatlı rota: talimat sayısı söylenmez. v12: "Tekrar et" ipucu
/// ekranda kalır, okunmaz.
String _spokenSingle(List<String> lines) =>
    [lines[0], l10n.stepPanelIntro, lines[1]].join(' ');

/// Gerçek kartlarla uçtan uca akış: kart okut → hedefi söyle → (kısmi
/// eşleşmede onayla) → rota seslendirilir → yolda kart okut → yeniden
/// rota / varış.
///
/// NFC donanımı yerine [NfcService.reportTag] çağrılır; UID'nin baytlardan
/// bu metne çevrildiği nfc_uid_format_test.dart'ta doğrulanır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late FakeDatabase db;
  late List<String> log;
  late List<HapticCue> haptics;
  late HomeController controller;

  void setUpWith({
    NfcState nfcState = NfcState.enabled,
    Map<String, List<Map<String, Object?>>>? tables,
  }) {
    log = <String>[];
    haptics = [];
    Haptics.play = (cue) async => haptics.add(cue);
    stt = FakeStt(log);
    tts = FakeTts(log);
    nfc = FakeNfc(state: nfcState);
    db = FakeDatabase(tables ?? realCardTables());
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController())..screenReaderOn = () => false;
  }

  setUp(setUpWith);
  tearDown(() {
    Get.reset();
    Haptics.reset();
  });

  Future<void> scan(String uid) async {
    nfc.reportTag(uid);
    await settle();
  }

  Future<void> say(String text) async {
    stt.say(text);
    await settle();
  }

  /// Hedefi söyler, onay sorusunun geldiğini doğrular ve "evet" der.
  Future<void> sayAndConfirm(String text) async {
    await say(text);
    expect(controller.routeStatus.value, RouteStatus.confirming);
    await say('evet');
  }

  String lastSpoken() => tts.spoken.last;

  group('kart okununca konum söylenir', () {
    test('adlı oda', () async {
      await scan(cardAUid);
      expect(controller.locationStatus.value, LocationStatus.verified);
      expect(lastSpoken(), "Konumunuz: Ali Veli'nin Odası.");
    });

    test('sayı adlı oda "numaralı oda" olarak okunur', () async {
      await scan(cardCUid);
      expect(lastSpoken(), 'Konumunuz: 103 numaralı oda.');
    });

    test(
      'kart üzerinde tutulurken art arda okumalar tek anons verir',
      () async {
        var now = DateTime(2026);
        nfc.clock = () => now;

        await scan(cardCUid);
        now = now.add(const Duration(milliseconds: 300));
        await scan(cardCUid);
        now = now.add(const Duration(milliseconds: 1500));
        await scan(cardCUid);

        expect(tts.spoken, ['Konumunuz: 103 numaralı oda.']);
        expect(nfc.tagReadCount.value, 1);
      },
    );

    test(
      'kart çekilip 2 sn sonra tekrar okutulunca yeniden söylenir',
      () async {
        var now = DateTime(2026);
        nfc.clock = () => now;

        await scan(cardBUid);
        now = now.add(const Duration(seconds: 3));
        await scan(cardBUid);

        expect(tts.spoken, [
          'Konumunuz: Toplantı Odası 1.',
          'Konumunuz: Toplantı Odası 1.',
        ]);
      },
    );

    test('farklı kart hemen okunursa beklemeden işlenir', () async {
      var now = DateTime(2026);
      nfc.clock = () => now;

      await scan(cardAUid);
      now = now.add(const Duration(milliseconds: 200));
      await scan(cardBUid);

      expect(lastSpoken(), 'Konumunuz: Toplantı Odası 1.');
    });

    test('kayıtsız kart sesle bildirilir', () async {
      await scan('04:FF:FF:FF');
      expect(controller.locationStatus.value, LocationStatus.unknownTag);
      expect(lastSpoken(), l10n.unknownTag);
    });

    test('UID küçük harfle gelirse eşleşmez (biçim birebir olmalı)', () async {
      await scan(cardCUid.toLowerCase());
      expect(controller.locationStatus.value, LocationStatus.unknownTag);
    });
  });

  group('yol tarifi', () {
    test(
      'tek adım: önek yok, adım sayısı, kapı tarafı, "Tekrar et" ipucu',
      () async {
        await scan(cardAUid);
        await sayAndConfirm('toplantı odasına');

        expect(controller.routeStatus.value, RouteStatus.found);
        expect(controller.routeLines, _aToB);
        expect(lastSpoken(), _spokenSingle(_aToB));
      },
    );

    test('iki adım: ekranda tamamı, seste yalnızca sıradaki adım', () async {
      await scan(cardAUid);
      await sayAndConfirm('yüz üç');

      expect(controller.routeLines, _aToC);
      expect(lastSpoken(), _spokenMulti(_aToC));
      expect(lastSpoken(), isNot(contains('Son olarak')));
    });

    test('geri yön de çalışır; kapı tarafı geliş yönüne göre', () async {
      await scan(cardCUid);
      await sayAndConfirm('Ali Veli');

      // v9: unvanlar okunmaz ("Profesör" atlanır).
      expect(controller.routeLines, [
        "Ali Veli'nin Odası için rota hazır. "
            'Toplam 8 metre (yaklaşık 12 adım).',
        'İlk önce geri dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. '
            'Sonraki nokta: Toplantı Odası 1.',
        'Son olarak geri dönün ve 5 metre (yaklaşık 8 adım) ilerleyin. '
            "Varış noktası: Ali Veli'nin Odası, sağınızdaki kapı.",
        l10n.repeatHintMulti,
      ]);
    });

    test('belirsiz hedefte seçenekler okunur', () async {
      await scan(cardAUid);
      await say('oda');

      expect(controller.routeStatus.value, RouteStatus.ambiguous);
      expect(
        lastSpoken(),
        '"oda" için birden fazla yer bulundu: Ali Veli\'nin Odası, '
        'Toplantı Odası 1, 103 numaralı oda. Lütfen tam adını söyleyin.',
      );
    });

    test('kart okutmadan hedef söylenirse önce kart istenir', () async {
      await say('103');
      expect(controller.routeStatus.value, RouteStatus.needsLocation);
      expect(lastSpoken(), l10n.needsLocation);
    });

    test('okutulan kartın kendi adı söylenirse "zaten hedeftesiniz"', () async {
      await scan(cardCUid);
      await say('103');
      expect(controller.routeStatus.value, RouteStatus.alreadyThere);
      expect(lastSpoken(), 'Zaten hedeftesiniz: 103 numaralı oda.');
    });
  });

  group('hedef onayı', () {
    test('tam ad söylense de önce sorulur; rota "evet" ile başlar', () async {
      await scan(cardAUid);
      await say('Toplantı Odası 1');

      expect(controller.routeStatus.value, RouteStatus.confirming);
      expect(controller.destination.value, isNull);
      expect(
        lastSpoken(),
        'Toplantı Odası 1 hedefine gidelim mi? Evet ya da hayır deyin.',
      );
      expect(controller.routeLines, [lastSpoken()]);

      await say('evet');
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.destination.value?.id, roomBId);
    });

    test('oda numarası "numaralı odaya" diye tekrar edilir', () async {
      await scan(cardAUid);
      await say('yüz üç');
      expect(
        lastSpoken(),
        '103 numaralı odaya gidelim mi? Evet ya da hayır deyin.',
      );
      await say('hayır');
      expect(controller.destination.value, isNull);
      expect(controller.routeStatus.value, RouteStatus.cancelled);
    });

    test('yanlış duyma ("toplantımız") sorulur, cevap için mikrofon '
        'kendiliğinden açılır', () async {
      await scan(cardAUid);
      log.clear();
      await say('toplantımız gitmek istiyorum');

      expect(controller.routeStatus.value, RouteStatus.confirming);
      expect(controller.destination.value, isNull);
      expect(
        lastSpoken(),
        'Toplantı Odası 1 hedefine gidelim mi? Evet ya da hayır deyin.',
      );
      // Soru bittikten sonra dinleme başlar.
      expect(log.sublist(log.length - 2), ['tts.speak', 'stt.listen']);
      expect(haptics.last, HapticCue.listening);
    });

    test('"evet" → rota', () async {
      await scan(cardAUid);
      await say('toplantımız gitmek istiyorum');
      await say('evet');
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.destination.value?.id, roomBId);
    });

    test('"hayır" → yeniden sorulur, hedef seçilmez', () async {
      await scan(cardAUid);
      await say('toplantımız gitmek istiyorum');
      log.clear();
      await say('hayır');

      expect(controller.routeStatus.value, RouteStatus.cancelled);
      expect(controller.destination.value, isNull);
      expect(lastSpoken(), l10n.declined);
      expect(log.last, 'stt.listen');
    });

    test('cevap yerine başka bir yer söylenirse o işlenir', () async {
      await scan(cardAUid);
      await say('toplantımız gitmek istiyorum');
      await sayAndConfirm('103');
      expect(controller.destination.value?.id, roomCId);
    });

    test('onay beklerken kart okutulursa soru iptal olur', () async {
      await scan(cardAUid);
      await say('toplantımız gitmek istiyorum');
      await scan(cardCUid);
      await say('evet');
      expect(controller.destination.value, isNull);
    });
  });

  group('"Tekrar et"', () {
    // v12: yolculukta yalnızca bulunulan adım tekrar okunur (önceden son
    // anonsun tamamı: özet, tanıtım, adım sayısı).
    test('bulunulan adımı yeniden okur, rotayı değiştirmez', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      final route = controller.routeLines.toList();

      await say('Tekrar et');

      expect(controller.routeLines, route);
      expect(controller.destination.value?.id, roomCId);
      expect(tts.spoken.sublist(tts.spoken.length - 2), [
        _spokenMulti(_aToC),
        _currentStep(_aToC),
      ]);
    });

    test('doğal cümle: "anlamadım bir daha tekrar eder misin"', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await say('anlamadım bir daha tekrar eder misin');
      expect(lastSpoken(), _currentStep(_aToC));
    });

    test('"tekrar" içeren cümle yer adı söylüyorsa o hedefe gider', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await sayAndConfirm('toplantı odasına tekrar gitmek istiyorum');
      expect(controller.destination.value?.id, roomBId);
    });

    test('henüz bir şey söylenmediyse ne yapılacağı söylenir', () async {
      await say('Tekrar et');
      expect(lastSpoken(), l10n.nothingToRepeat);
    });
  });

  group('yolda kart okutma', () {
    test('rota üzerindeki kart: doğru yoldasınız + kalan yol', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await scan(cardBUid);

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.routeLines, [
        'Konumunuz: Toplantı Odası 1. Doğru yoldasınız.',
        // v9: toplam mesafe yalnızca yolculuğun başında söylenir.
        'Hedef: 103 numaralı oda. Rota devam ediyor.',
        'Sağa dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. '
            'Varış noktası: 103 numaralı oda, sağınızdaki kapı.',
        l10n.repeatHint,
      ]);
      // Seste özet satırı yok: konum + sıradaki talimat (v12: "Tekrar et"
      // ipucu okunmaz).
      final lines = controller.routeLines;
      expect(lastSpoken(), [lines[0], lines[2]].join(' '));
    });

    test('hedef kart: varış ve kapı tarafı bildirilir, tarif biter', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await scan(cardBUid);
      await scan(cardCUid);

      expect(controller.routeStatus.value, RouteStatus.arrived);
      expect(
        lastSpoken(),
        'Hedefe ulaştınız: 103 numaralı oda, sağınızdaki kapı.',
      );
      expect(controller.destination.value, isNull);

      await scan(cardBUid);
      expect(lastSpoken(), 'Konumunuz: Toplantı Odası 1.');
      expect(controller.routeStatus.value, RouteStatus.idle);
    });

    test('rota dışındaki kart: rotadan çıktınız + yeni rota', () async {
      await scan(cardAUid);
      await sayAndConfirm('toplantı odası');
      await scan(cardCUid);

      expect(controller.routeLines, [
        'Konumunuz: 103 numaralı oda. Rotadan çıktınız. Yeni rota hesaplandı.',
        'Hedef: Toplantı Odası 1. Rota devam ediyor.',
        'Geri dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. '
            'Varış noktası: Toplantı Odası 1, solunuzdaki kapı.',
        l10n.repeatHint,
      ]);
      expect(controller.destination.value?.id, roomBId);

      await scan(cardBUid);
      expect(
        lastSpoken(),
        'Hedefe ulaştınız: Toplantı Odası 1, solunuzdaki kapı.',
      );
    });

    test('kayıtsız kart: uyarılır, yol tarifi ve hedef korunur', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      final route = controller.routeLines.toList();

      await scan('04:FF:FF:FF');

      expect(lastSpoken(), l10n.unknownTag);
      expect(controller.destination.value?.id, roomCId);
      expect(controller.routeLines, route);

      await scan(cardBUid);
      expect(controller.routeLines.first, startsWith('Konumunuz: Toplantı'));
    });

    test('yeni hedef söylenince eski hedef bırakılır', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await sayAndConfirm('toplantı odası');

      expect(controller.destination.value?.id, roomBId);
      await scan(cardBUid);
      expect(
        lastSpoken(),
        'Hedefe ulaştınız: Toplantı Odası 1, solunuzdaki kapı.',
      );
    });
  });

  group('sesli komutlar', () {
    test('"Neredeyim?" konum yoksa kart istenir', () async {
      await say('Neredeyim?');
      expect(lastSpoken(), l10n.whereUnknown);
    });

    test('"Neredeyim?" yolculukta uzun cevap: son kart, adım, en yakın '
        'kartlar', () async {
      await scan(cardAUid);
      await say('Ben neredeyim');
      // Yolculuk yokken kısa cevap.
      expect(lastSpoken(), "Konumunuz: Ali Veli'nin Odası.");

      await sayAndConfirm('103');
      await say('Ben neredeyim');
      expect(
        lastSpoken(),
        startsWith(
          "Son okunan kart: Ali Veli'nin Odası. Hedef: 103 numaralı oda. "
          'Bulunduğunuz adım: ${_aToC[1]}',
        ),
      );
      expect(lastSpoken(), endsWith(l10n.lostSearch));
    });

    test('"Ne kadar kaldı?" kalan mesafe; rota yoksa söylenir', () async {
      await say('Ne kadar kaldı');
      expect(lastSpoken(), l10n.noActiveRoute);

      await scan(cardAUid);
      await sayAndConfirm('103');
      await scan(cardBUid);
      await say('Ne kadar kaldı?');
      expect(
        lastSpoken(),
        'Hedef: 103 numaralı oda. Kalan yol 3 metre (yaklaşık 5 adım).',
      );
    });

    test('"Hangi odalar var?" kayıtlı yerleri sayar', () async {
      await say('Hangi odalar var?');
      expect(
        lastSpoken(),
        "Kayıtlı yerler: Ali Veli'nin Odası, Toplantı Odası 1, "
        '103 numaralı oda.',
      );
    });

    test('"Tüm yolu söyle" bütün adımları okur', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await say('Tüm yolu söyle');
      expect(lastSpoken(), _aToC.join(' '));
    });

    test(
      '"Daha yavaş konuş" hızı düşürür ve kaydeder; sınırda söyler',
      () async {
        await say('Daha yavaş konuş');
        expect(tts.rate, closeTo(0.4, 1e-9));
        expect(lastSpoken(), 'Daha yavaş konuşuyorum.');
        expect(
          await SettingsRepository(db).getDouble(SettingKeys.speechRate),
          closeTo(0.4, 1e-9),
        );

        for (var i = 0; i < 3; i++) {
          await say('daha yavaş');
        }
        expect(tts.rate, TtsService.minRate);
        expect(lastSpoken(), 'En yavaş hızdayım.');

        await say('Normal hızda konuş');
        expect(tts.rate, TtsService.defaultRate);
      },
    );

    test('"daha yavaş tekrar eder misin": yavaşlar ve son anonsu tekrarlar '
        '(telefonda duyulan)', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await say('daha yavaş tekrar eder misin');

      expect(tts.rate, closeTo(0.4, 1e-9));
      expect(lastSpoken(), _currentStep(_aToC));
    });

    test('hız değiştikten sonra "Tekrar et" yine yolu okur (telefonda '
        'görülen)', () async {
      await scan(cardAUid);
      await sayAndConfirm('103');
      await say('Daha yavaş konuş');
      expect(lastSpoken(), 'Daha yavaş konuşuyorum.');

      await say('tekrar et');
      expect(lastSpoken(), _currentStep(_aToC));
    });

    test('rota yokken "Tekrar et" son söyleneni okur', () async {
      await scan(cardBUid);
      await say('tekrar et');
      expect(lastSpoken(), 'Konumunuz: Toplantı Odası 1.');
    });

    test('"Daha hızlı konuş"', () async {
      await say('Daha hızlı konuş');
      expect(tts.rate, closeTo(0.6, 1e-9));
      expect(lastSpoken(), 'Daha hızlı konuşuyorum.');
    });

    test('"Adımım 50 santim" adım hesabını değiştirir', () async {
      await say('Adımım 50 santim');
      expect(lastSpoken(), 'Adım uzunluğu 50 santim olarak kaydedildi.');
      expect(controller.stepLength, 0.5);

      await scan(cardAUid);
      await sayAndConfirm('103');
      expect(
        controller.routeLines.first,
        '103 numaralı oda için rota hazır. Toplam 8 metre (yaklaşık 16 adım).',
      );
    });

    test('"Adımım" sayı anlaşılmazsa nasıl söyleneceği anlatılır', () async {
      await say('adım uzunluğum ne');
      expect(lastSpoken(), l10n.stepAsk);
    });

    test('kayıtlı ayarlar açılışta yüklenir', () async {
      Get.reset();
      final tables = realCardTables();
      final seeded = FakeDatabase(tables);
      await SettingsRepository(seeded).setDouble(SettingKeys.speechRate, 0.3);
      await SettingsRepository(seeded).setDouble(SettingKeys.stepLength, 0.8);
      setUpWith(tables: seeded.tables);
      await settle();

      expect(tts.rate, closeTo(0.3, 1e-9));
      expect(controller.stepLength, 0.8);
    });
  });

  group('uyarı notları', () {
    setUp(() {
      Get.reset();
      final tables = realCardTables();
      tables[DBConstants.nodeTable]![1][DBConstants.nodeArrivalNote] =
          'Dikkat: kapı ağır';
      tables[DBConstants.connectionTable]![0][DBConstants.connectionNote] =
          'Dikkat: eşik var';
      setUpWith(tables: tables);
    });

    test('noktanın notu kart okununca söylenir', () async {
      await scan(cardBUid);
      expect(lastSpoken(), 'Konumunuz: Toplantı Odası 1. Dikkat: kapı ağır.');
    });

    test('yolun notu o adımda, noktanın notu varışta söylenir', () async {
      await scan(cardAUid);
      await sayAndConfirm('Toplantı Odası 1');
      expect(
        controller.routeLines[1],
        '5 metre (yaklaşık 8 adım) düz ilerleyin. Varış noktası: '
        'Toplantı Odası 1, solunuzdaki kapı. Dikkat: eşik var.',
      );
      await scan(cardBUid);
      expect(
        lastSpoken(),
        'Hedefe ulaştınız: Toplantı Odası 1, solunuzdaki kapı. '
        'Dikkat: kapı ağır.',
      );
    });
  });

  group('NFC durumu', () {
    // Önceden NFC açıkken açılış tamamen sessizdi; TalkBack kullanmayan biri
    // uygulamanın hazır olup olmadığını bilemiyordu (erişilebilirlik M6).
    test('NFC açıksa tarama kendiliğinden başlar; TalkBack kapalıyken yalnızca '
        'hazır olduğu söylenir', () async {
      await settle();
      expect(nfc.isScanning.value, isTrue);
      expect(nfc.startCalls, 1);
      expect(tts.spoken, [l10n.appReady]);
    });

    test('TalkBack açıkken açılışta bir şey söylenmez', () async {
      controller.screenReaderOn = () => true;
      await settle();
      expect(nfc.isScanning.value, isTrue);
      expect(tts.spoken, isEmpty);
    });

    test('ekran tanıtımı kapalıysa hazır mesajı söylenmez', () async {
      Get.reset();
      setUpWith(
        tables: {
          ...realCardTables(),
          DBConstants.settingsTable: [
            {
              DBConstants.settingKey: SettingKeys.screenDescription,
              DBConstants.settingValue: ScreenDescription.off.name,
            },
          ],
        },
      );
      await settle();
      expect(tts.spoken, isEmpty);
    });

    test('NFC kapalıysa açılışta söylenir', () async {
      Get.reset();
      setUpWith(nfcState: NfcState.disabled);
      await settle();
      expect(tts.spoken, [l10n.nfcOff]);
      expect(nfc.startCalls, 0);
    });

    test('NFC yoksa açılışta söylenir', () async {
      Get.reset();
      setUpWith(nfcState: NfcState.unsupported);
      await settle();
      expect(tts.spoken, [l10n.nfcMissing]);
    });

    test(
      "Ayarlar'dan NFC açılıp dönülünce söylenir ve tarama başlar",
      () async {
        Get.reset();
        setUpWith(nfcState: NfcState.disabled);
        await settle();
        nfc.nextState = NfcState.enabled;

        controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await settle();

        expect(lastSpoken(), l10n.nfcOn);
        expect(nfc.isScanning.value, isTrue);
      },
    );

    test('durum değişmediyse öne gelişte tekrar söylenmez', () async {
      Get.reset();
      setUpWith(nfcState: NfcState.unsupported);
      await settle();
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(tts.spoken, [l10n.nfcMissing]);
    });

    test('uygulama öne gelince tarama yeniden başlatılır', () async {
      await settle();
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(nfc.isScanning.value, isTrue);
      expect(nfc.stopCalls, 1);
      expect(nfc.startCalls, 2);
    });

    test('kullanıcı taramayı kapattıysa öne gelince açılmaz', () async {
      await settle();
      await controller.toggleNfcScan();
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(nfc.isScanning.value, isFalse);
      expect(nfc.startCalls, 1);
    });
  });

  group('erişilebilirlik ipuçları', () {
    test('mikrofon açılırken önce "Dinliyorum." biter, sonra titreşir ve '
        'dinleme başlar', () async {
      log.clear();
      await controller.toggleListening();

      expect(log, ['tts.stop', 'tts.speak', 'stt.listen']);
      expect(tts.spoken, [l10n.listening]);
      expect(haptics, [HapticCue.listening]);
      expect(stt.isListening.value, isTrue);
    });

    test('TalkBack açıksa mikrofon kısa bir gecikmeyle açılır', () async {
      controller.screenReaderOn = () => true;
      var opened = false;
      final done = controller.toggleListening().then((_) => opened = true);
      await settle();
      expect(opened, isFalse, reason: 'TalkBack sesi bitmeden açılmamalı');
      await Future<void>.delayed(HomeController.screenReaderListenDelay);
      await done;
      expect(stt.isListening.value, isTrue);
    });

    test('mikrofon kapatılırken "Dinliyorum." denmez', () async {
      await controller.toggleListening();
      tts.spoken.clear();
      haptics.clear();

      await controller.toggleListening();
      expect(tts.spoken, isEmpty);
      expect(haptics, isEmpty);
    });

    test('kart okununca titreşir; kayıtsız kartta farklı desen', () async {
      await scan(cardAUid);
      await scan('04:FF:FF:FF');
      expect(haptics, [HapticCue.tagKnown, HapticCue.tagUnknown]);
    });
  });
}
