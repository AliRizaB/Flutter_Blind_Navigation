import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/routing/voice_commands.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/haptics.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/screen_awake.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// v10: yolculukta ekranı açık tutma, adım düğmelerinin titreşimleri ve
// "Kayboldum". Pilot verisi; NFC okumaları simüle edilir.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late HomeController controller;
  late List<bool> awake;
  late List<HapticCue> haptics;
  var now = DateTime(2026);

  setUp(() async {
    awake = [];
    haptics = [];
    ScreenAwake.set = (on) async => awake.add(on);
    Haptics.play = (cue) async => haptics.add(cue);
    final log = <String>[];
    final db = FakeDatabase(await pilotTables(uids: fieldTestUids));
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
  });

  tearDown(() {
    Get.reset();
    ScreenAwake.reset();
    Haptics.reset();
  });

  Future<void> scan(String key) async {
    now = now.add(const Duration(seconds: 3));
    nfc.reportTag(testUids[key]!);
    await settle();
  }

  Future<void> say(String text) async {
    stt.say(text);
    await settle();
  }

  Future<void> goTo(String text) async {
    await say(text);
    expect(controller.routeStatus.value, RouteStatus.confirming);
    await say('evet');
  }

  test('ekran yolculuk boyunca açık tutulur, varışta bırakılır', () async {
    await scan('Z_SAG_GIRIS');
    expect(awake, isEmpty, reason: 'yalnızca konum: yolculuk yok');

    await goTo('P104');
    expect(controller.routeStatus.value, RouteStatus.found);
    expect(awake, [true]);

    // Yolculuk sürerken yeni istekler aynı isteği tekrarlamaz.
    await controller.nextStep();
    await settle();
    expect(awake, [true]);

    await scan('P104');
    expect(controller.routeStatus.value, RouteStatus.arrived);
    expect(awake, [true, false]);
  });

  test('vazgeçilince ekran bırakılır', () async {
    await scan('Z_SAG_GIRIS');
    await goTo('P104');
    await controller.cancelNavigation();
    await settle();
    expect(awake, [true, false]);
  });

  test('adım düğmeleri farklı titreşir; son adımda uzun titreşim', () async {
    await scan('Z_SAG_GIRIS');
    await goTo('P104');
    haptics.clear();

    // P104 rotası 3 adım: 2. kısa olduğu için 3. ile birlikte okunur ve
    // bu son adımdır.
    await controller.nextStep();
    await settle();
    expect(haptics, [HapticCue.stepLast]);

    await controller.previousStep();
    await settle();
    expect(haptics.last, HapticCue.stepPrevious);
    expect(tts.spoken.last, startsWith('1. adım: '));

    // Kısa adımlar birleşmezse 2. adım son değildir: kısa titreşim.
    controller.shortStepLimit = 0;
    haptics.clear();
    await controller.nextStep();
    await settle();
    expect(tts.spoken.last, startsWith('2. adım: '));
    expect(haptics, [HapticCue.stepNext]);
    await controller.nextStep();
    await settle();
    expect(haptics, [HapticCue.stepNext, HapticCue.stepLast]);
  });

  test('"Kayboldum" düğmesi: son kart, bulunulan adım, en yakın kartlar; '
      'mikrofon açılmaz', () async {
    await scan('Z_SAG_GIRIS');
    await goTo('P104');
    final step = tts.spoken.last;
    expect(step, contains('1. adım: '));

    await controller.lost();
    await settle();
    final text = tts.spoken.last;
    expect(text, startsWith('Son okunan kart: '));
    expect(text, contains('Bulunduğunuz adım: 1. adım: '));
    expect(text, contains('Oradan en yakın kartlı noktalar: '));
    expect(text, contains('metre'));
    expect(text, endsWith(l10n.lostSearch));
    expect(haptics.last, HapticCue.lost);
    expect(stt.isListening.value, isFalse);
    // Rota bozulmaz: sonraki adım hâlâ okunabilir.
    expect(controller.routeStatus.value, RouteStatus.found);
  });

  test('konum bilinmiyorsa yalnızca kart aranması istenir', () async {
    await controller.lost();
    await settle();
    expect(tts.spoken.last, l10n.lostUnknown);
  });

  test('"kayboldum" sesli komutu da çalışır', () async {
    await scan('Z_SAG_GIRIS');
    tts.spoken.clear();
    await say('kayboldum');
    expect(tts.spoken.last, startsWith('Son okunan kart: '));
    expect(tts.spoken.last, isNot(contains('Bulunduğunuz adım')));
  });

  test('kat değişen yolculuğun tanıtımı 1. adımı tekrarlamaz', () async {
    await scan('Z_SAG_GIRIS');
    await goTo('P214');
    await say('merdiven');
    final spoken = tts.spoken.last;
    // Tanıtım: hedef, toplam yol, kat değiştirme şekli; sonra adım ekranı,
    // adım sayısı ve 1. adım. İlk noktaya mesafe yalnızca 1. adımda.
    expect(
      spoken,
      startsWith(
        'P214 1. katta. Toplam yol 37,7 metre (yaklaşık 58 adım); '
        'arada merdivenle kat değiştireceksiniz. '
        '${l10n.stepPanelIntro} ${l10n.stepCount(2)} '
        '1. adım: ',
      ),
    );
    expect(spoken, isNot(contains('Önce ')));
    expect('7 metre (yaklaşık 11 adım)'.allMatches(spoken).length, 1);
    // Ekrandaki özet satırı tam kalır.
    expect(controller.routeLines.first, contains('Önce Zemin kat sağ giriş'));
  });

  test('komut ayrıştırma', () {
    for (final s in ['Kayboldum', 'yolumu kaybettim', 'galiba kayboldum']) {
      expect(parseVoiceCommand(s), isA<LostCommand>(), reason: s);
    }
  });
}
