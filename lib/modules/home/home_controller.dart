import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/guidance.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/routing/step_calibration.dart';
import 'package:flutter_blind_navigation/routing/voice_commands.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/haptics.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/screen_awake.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:get/get.dart';

/// Okunan etiketin veritabanıyla eşleştirilme durumu.
enum LocationStatus {
  /// Henüz etiket okunmadı.
  none,

  /// Etiket okundu, veritabanında aranıyor.
  checking,

  /// Etiket kayıtlı bir düğümle eşleşti.
  verified,

  /// Merdivenle kat değişti: konum, hedef kattaki merdiven noktası sayılır
  /// ama kartla doğrulanmadı. İlk okunan kart konumu düzeltir.
  estimated,

  /// Etiket okundu ama kayıtlı bir düğüm yok.
  unknownTag,

  /// Veritabanı sorgusu başarısız oldu.
  error,
}

/// Sesli hedeften rota hesaplamanın durumu.
enum RouteStatus {
  /// Henüz hedef istenmedi veya eski rota temizlendi.
  idle,

  /// Hedef çözümleniyor / rota hesaplanıyor.
  processing,

  /// Kısmi eşleşen hedef kullanıcıya soruldu; evet/hayır bekleniyor.
  confirming,

  /// Kullanıcı önerilen hedefi reddetti.
  cancelled,

  /// Rota bulundu; tarif ekranda ve seslendirildi. Hedef başka kattaysa
  /// rota seçilen asansöre/merdivene kadardır ve kat değiştirme adımlarıyla
  /// biter.
  found,

  /// Hedef başka katta; asansör/merdiven seçimi bekleniyor.
  chooseTransition,

  /// Başlangıç ile hedef aynı düğüm.
  alreadyThere,

  /// Yol tarifi sürerken hedefteki etiket okundu.
  arrived,

  /// Doğrulanmış NFC başlangıcı yok.
  needsLocation,

  /// Söylenen metin boş.
  emptyDestination,

  /// Söylenen ad kayıtlı bir düğümle eşleşmedi.
  notFound,

  /// Söylenen ad birden çok düğümle eşleşti.
  ambiguous,

  /// Yönlü bağlantılarla hedefe ulaşılamıyor.
  noRoute,

  /// SQLite sorgusu başarısız oldu.
  databaseError,

  /// Beklenmeyen servis/veri hatası.
  error,
}

/// Manuel listede sıra: kat (kat bilgisi olmayanlar sonda), sonra ad;
/// adlardaki sayılar sayı olarak karşılaştırılır (P104 < P114 < P1000).
int comparePlaces(NavigationNode a, NavigationNode b) {
  final floor = (a.floor ?? 1 << 20).compareTo(b.floor ?? 1 << 20);
  if (floor != 0) return floor;
  return _naturalCompare(
    normalizePlaceName(a.name),
    normalizePlaceName(b.name),
  );
}

int _naturalCompare(String a, String b) {
  final parts = RegExp(r'\d+|\D+');
  final pa = parts.allMatches(a).map((m) => m[0]!).toList();
  final pb = parts.allMatches(b).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]);
    final nb = int.tryParse(pb[i]);
    final c = na != null && nb != null
        ? na.compareTo(nb)
        : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

class _RouteOutcome {
  final RouteStatus status;
  final List<String> lines;
  final String spoken;

  /// Rotanın üzerindeki düğümler (başlangıç dahil); okunan etiketin rotada
  /// olup olmadığını anlamak için.
  final Set<int> nodeIds;
  final DoorSide? door;

  /// Bu rota parçasının uzunluğu ve vardığı nokta (hedef başka kattaysa
  /// seçilen asansör/merdiven).
  final double? meters;
  final NavigationNode? legTarget;
  final String? nextStep;

  /// Özet ve ipucu satırları hariç, tek tek okunan talimatlar.
  final List<String> steps;

  /// [steps] ile aynı sırada her talimatın yürüme mesafesi (metre); kısa
  /// talimatları birleştirmek için.
  final List<double> stepMeters;

  /// Kartı okutulacak ilk noktaya varan talimatın sırası ([steps] içinde).
  final int? cardStep;

  /// İlk talimattan sonra "tamam" bekleniyor mu (mikrofon açılır)?
  final bool waitsOk;

  /// Hedef başka kattayken sunulan asansör/merdiven seçenekleri.
  final List<TransitionOption> options;

  /// Bu yolculuk için seçilen geçiş grubu.
  final String? transitionGroup;

  /// Asansörle/merdivenle kat değişimi: yürüyüşün sonunda (veya
  /// geçişin önündeyken) kat değiştirme adımları okunur; son adımda
  /// "Sonraki adım" denince konum hedef kattaki aynı asansör/merdiven
  /// noktası sayılır.
  final TransitionOption? transition;

  /// Yolculuğun başı mı (hedef yeni seçildi)? Başta toplam mesafe söylenir
  /// ve adım ekranı açılır; yolculuk sürerken (kart, kat değişimi) değil.
  final bool fresh;

  const _RouteOutcome(
    this.status,
    this.lines, {
    String? spoken,
    this.nodeIds = const {},
    this.door,
    this.meters,
    this.legTarget,
    this.nextStep,
    this.steps = const [],
    this.stepMeters = const [],
    this.cardStep,
    this.waitsOk = false,
    this.options = const [],
    this.transitionGroup,
    this.transition,
    this.fresh = false,
  }) : spoken = spoken ?? '';

  factory _RouteOutcome.fail(RouteStatus status, String line) =>
      _RouteOutcome(status, [line], spoken: line);

  /// Bu sonuçta yolculuk sürer mi (hedef korunur)?
  bool get keepsDestination =>
      status == RouteStatus.found || status == RouteStatus.chooseTransition;

  String get spokenText => spoken.isEmpty ? lines.join(' ') : spoken;
}

/// "Adım bul" aşaması.
enum CalibrationState {
  idle,

  /// "Adım bul" denildi; başlangıç kartı bekleniyor.
  waitingStart,

  /// Başlangıç kartı okundu; kullanıcı yürüyüp adım sayıyor.
  walking,

  /// Bitiş kartı okundu; adım sayısı soruldu.
  askingSteps,
}

class HomeController extends GetxController with WidgetsBindingObserver {
  final SttService _stt = Get.find<SttService>();
  final TtsService _tts = Get.find<TtsService>();
  final NfcService _nfc = Get.find<NfcService>();

  /// TalkBack açık mı? Açıksa mikrofon, TalkBack'in sesi bitsin diye kısa
  /// bir süre geç açılır; hedef listesi de buna göre konuşur. Testlerde
  /// değiştirilir.
  bool Function() screenReaderOn = () => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .accessibleNavigation;

  static const screenReaderListenDelay = Duration(milliseconds: 800);

  /// Varsayılan adım uzunluğu (metre); "adımım 70 santim" ile değişir.
  static const defaultStepLength = 0.65;

  // STT
  RxBool get sttAvailable => _stt.isAvaliable;
  RxBool get isListening => _stt.isListening;
  RxString get recognizedText => _stt.recognizedText;

  // NFC
  RxBool get nfcAvailable => _nfc.isAvaliable;
  Rx<NfcState> get nfcState => _nfc.state;
  RxBool get isScanning => _nfc.isScanning;
  RxString get lastTagId => _nfc.lastTagId;

  // Konum doğrulama (UID okumadan ayrı tutulur)
  final Rx<LocationStatus> locationStatus = LocationStatus.none.obs;
  final Rxn<NavigationNode> currentNode = Rxn<NavigationNode>();

  // Rota. [routeLines] ekranda satır satır gösterilen metindir; ilk satır
  // durum/özet satırıdır. Seslendirilen metin sıradaki adımla sınırlıdır.
  final Rx<RouteStatus> routeStatus = RouteStatus.idle.obs;
  final RxList<String> routeLines = <String>[].obs;

  /// Yol tarifi süren hedef. Bu sırada okunan her etiketten hedefe yeniden
  /// rota hesaplanır; hedef etiketi okununca temizlenir.
  final Rxn<NavigationNode> destination = Rxn<NavigationNode>();

  /// Hedef başka kattayken sunulan asansör/merdiven seçenekleri; boşsa
  /// seçim beklenmiyor.
  final RxList<TransitionOption> transitionOptions = <TransitionOption>[].obs;

  /// Aktif hedef için seçilen geçiş grubu (ör. `SAG_ASANSOR`).
  String? _transitionGroup;

  /// Geçerli rota parçasının vardığı nokta (hedef ya da asansör/merdiven).
  NavigationNode? _legTarget;

  double _stepLength = defaultStepLength;
  double get stepLength => _stepLength;

  /// Geçerli rotanın üzerindeki düğümler (başlangıç dahil).
  Set<int> _routeNodeIds = const {};

  /// Geçerli rotanın son bağlantısındaki kapı tarafı; varışta söylenir.
  DoorSide? _arrivalDoor;

  /// Geçerli rotanın kalan uzunluğu ve sıradaki adımı ("Ne kadar kaldı?",
  /// "Neredeyim?").
  double? _remainingMeters;
  String? _nextStep;

  /// Geçerli rotanın adımları (kısa talimatlar rota kurulurken
  /// birleştirilir, [mergeShortSteps]) ve en son okunan adımın sırası
  /// (`null`: adım okunmadı).
  List<String> _routeSteps = const [];
  List<double> _stepMeters = const [];
  int? _cardStep;
  int? _stepIndex;

  /// Kısa talimat sınırı (adım). Uygulamada sabit [shortStepMaxSteps];
  /// pilot denemeleri için yalnızca geliştirici ekranından değişir (sonraki
  /// rotada geçerli olur) ve kaydedilmez. 0: birleştirme kapalı.
  int _shortStepLimit = shortStepMaxSteps;

  /// Yolculuğun kat değiştirdiği asansör/merdiven; son adımda "Sonraki
  /// adım" denince kat değişir ([_changeFloor]).
  TransitionOption? _pendingTransition;

  /// Adım ekranı: ekranı kaplayan büyük "Önceki adım" / "Sonraki adım"
  /// düğmeleri. Yolculuğun başında açılır; kullanıcı kapatırsa yolculuk
  /// sürerken kendiliğinden yeniden açılmaz (sesli komutlar çalışmaya devam
  /// eder). Hedefe varınca veya yolculuk bitince kapanır.
  final RxBool stepPanelOpen = false.obs;

  /// Adım ekranının başlığı ("2. adım / 5") ve okunan talimat.
  final RxString stepPanelTitle = ''.obs;
  final RxString stepPanelText = ''.obs;

  /// Ana ekran düzeni (geliştirici ekranından seçilir, kaydedilir).
  final Rx<HomeLayout> layout = HomeLayout.classic.obs;

  /// Ekranların sesli tanıtımı (geliştirici ekranından seçilir, kaydedilir).
  final Rx<ScreenDescription> screenDescription = ScreenDescription.normal.obs;

  /// Kayıtlı dil ayarı (geliştirici ekranı). Etkin dil [L10n.language].
  final Rx<LanguageSetting> languageSetting = LanguageSetting.system.obs;

  /// Konum biliniyor mu (kartla doğrulanmış ya da merdivenle tahmini)?
  bool get hasLocation =>
      locationStatus.value == LocationStatus.verified ||
      locationStatus.value == LocationStatus.estimated;
  int get shortStepLimit => _shortStepLimit;
  set shortStepLimit(int value) =>
      _shortStepLimit = value.clamp(0, maxShortStepLimit);

  /// Geliştirici ekranında seçilebilecek en büyük sınır.
  static const maxShortStepLimit = 20;

  /// [index]. adımın okunuşu.
  ({String text, bool waitsOk}) _stepAt(int index) => stepSpeech(
    _routeSteps,
    index,
    cardStep: _cardStep,
    panel: stepPanelOpen.value,
    finalPrompt: _pendingTransition == null
        ? null
        : l10n.transitionDonePrompt(
            _pendingTransition!,
            panel: stepPanelOpen.value,
          ),
  );

  /// Adım ekranı açıkken adımlar düğmeyle ilerler: adım okunduktan sonra
  /// mikrofon kendiliğinden açılmaz (telefon kendi sesini duymasın) ve
  /// "tamam" istenmez. Mikrofon yalnızca kullanıcı dokununca açılır.
  bool get _stepsByButton => stepPanelOpen.value;

  /// Sesle söylenen ve onay ("evet"/"hayır") bekleyen hedef.
  NavigationNode? _pendingConfirm;

  /// Son söylenen herhangi bir şey (konum, komut cevabı...).
  String _lastAnnouncement = '';

  /// Ekrandaki rota kartının son anonsu (rota, varış, bulunamadı...).
  /// "Tekrar et" bunu tercih eder: "Daha yavaş konuşuyorum" gibi kısa
  /// komut cevapları yolun yerine geçmesin.
  String _lastPublished = '';

  Worker? _tagWorker;
  Worker? _speechWorker;
  Worker? _noSpeechWorker;
  Worker? _awakeWorker;

  /// Ekranı açık tutma isteği şu an verili mi?
  bool _awake = false;

  /// Adım ekranı bu açılışta tam tanıtıldı mı? Sonraki yolculuklarda kısa
  /// cümle okunur.
  bool _panelIntroduced = false;

  /// Adım ekranının tanıtımı; [ScreenDescription.off] ise yok.
  String? get _panelIntro => switch (screenDescription.value) {
    ScreenDescription.normal =>
      _panelIntroduced ? l10n.stepPanelIntroShort : l10n.stepPanelIntro,
    ScreenDescription.short => l10n.stepPanelIntroShort,
    ScreenDescription.off => null,
  };

  /// Hedef/konum listesi açılınca okunan tanıtım ([count] yer);
  /// [ScreenDescription.off] ise yok.
  String? listIntro(int count, {required bool forLocation}) =>
      switch (screenDescription.value) {
        ScreenDescription.normal =>
          forLocation
              ? l10n.locationPickerIntro(count)
              : l10n.pickerIntro(count),
        ScreenDescription.short =>
          forLocation
              ? l10n.locationPickerIntroShort(count)
              : l10n.pickerIntroShort(count),
        ScreenDescription.off => null,
      };

  /// Yolculuk (rota ya da kat değişimi) sürerken ekran açık tutulur;
  /// bitince (varış, iptal...) sistem ayarına döner.
  void _keepAwake() {
    final want = hasActiveSteps;
    if (want == _awake) return;
    _awake = want;
    unawaited(ScreenAwake.set(want));
  }

  /// Her yeni istekte ve etiket okunuşunda artar; geç biten eski bir işlem
  /// bu sayı değiştiyse sonucunu yazmaz.
  int _routeRequest = 0;
  int _lastSttSession = 0;

  /// Art arda kaç dinleme hiçbir söz duymadan bitti. İlkinde mikrofon bir
  /// kez kendiliğinden yeniden açılır; bir söz duyulunca sıfırlanır.
  int _missedListens = 0;

  /// Kullanıcı taramayı kendisi kapattıysa uygulama öne gelince yeniden
  /// başlatılmaz.
  bool _nfcWanted = true;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    // NfcService.onTagDiscovered yerine Rx sayaç dinlenir; böylece test
    // sayfasının geri çağırmayı sıfırlaması ana ekranı etkilemez.
    _tagWorker = ever<int>(_nfc.tagReadCount, _onTagRead);
    // Yalnızca nihai STT sonuçları dinlenir; kısmi sonuçlar rota başlatmaz.
    _speechWorker = ever<SttFinalResult?>(_stt.finalResult, _onFinalSpeech);
    _noSpeechWorker = ever<int>(_stt.noSpeechCount, (_) => _onNoSpeech());
    // Yolculuk sürerken ekran kapanmaz (Android'de NFC ekran kapalıyken
    // okumaz).
    _awakeWorker = ever<RouteStatus>(routeStatus, (_) => _keepAwake());

    // Görme engelli kullanıcı "NFC taramasını başlat" düğmesini aramak
    // zorunda kalmasın: tarama uygulama açılınca başlar. NFC kapalıysa
    // veya yoksa bu sesle söylenir.
    final state = _nfc.state.value;
    if (state == NfcState.enabled) {
      unawaited(_nfc.startSession());
    } else {
      unawaited(_say(_nfcMessage(state)));
    }
    unawaited(_loadSettings().then((_) => _announceReady()));
  }

  String _nfcMessage(NfcState state) => switch (state) {
    NfcState.enabled => l10n.nfcOn,
    NfcState.disabled => l10n.nfcOff,
    NfcState.unsupported => l10n.nfcMissing,
  };

  /// TalkBack kapalıyken uygulamanın hazır olduğunu kısaca söyler: yalnızca
  /// sese güvenen kullanıcı açılışta sessizlikle karşılaşmasın. TalkBack
  /// açıkken söylenmez (TalkBack ilk öğeyi okur). NFC kapalı/yoksa o uyarı
  /// zaten söylendi; ekran tanıtımı "tanıtma" ise ya da bu arada bir şey
  /// söylendiyse (kart okundu, komut verildi) sessiz kalınır.
  ///
  /// Telefonda uygulama dilinde konuşma sesi yoksa onun yerine bu söylenir,
  /// TalkBack açıkken de (TalkBack aynı motoru kullanır; sorun ikisini de
  /// etkiler). Bir şey söylendiyse ya da yolculuk başladıysa söylenmez:
  /// talimatlar kesilmesin.
  void _announceReady() {
    if (!isClosed &&
        _tts.voiceStatus.value != TtsVoiceStatus.ready &&
        !_stt.isListening.value &&
        routeStatus.value == RouteStatus.idle &&
        _lastAnnouncement.isEmpty) {
      unawaited(_say(l10n.ttsVoiceMissing));
      return;
    }
    if (isClosed ||
        screenReaderOn() ||
        _nfc.state.value != NfcState.enabled ||
        screenDescription.value == ScreenDescription.off ||
        _stt.isListening.value ||
        routeStatus.value != RouteStatus.idle ||
        _lastAnnouncement.isNotEmpty ||
        _nfc.tagReadCount.value > 0) {
      return;
    }
    unawaited(_say(l10n.appReady));
  }

  Future<void> _loadSettings() async {
    try {
      final settings = _settings();
      final rate = await settings.getDouble(SettingKeys.speechRate);
      if (rate != null) await _tts.setRate(rate);
      _stepLength =
          await settings.getDouble(SettingKeys.stepLength) ?? _stepLength;
      layout.value = HomeLayout.fromName(
        await settings.getString(SettingKeys.homeLayout),
      );
      screenDescription.value = ScreenDescription.fromName(
        await settings.getString(SettingKeys.screenDescription),
      );
      languageSetting.value = LanguageSetting.fromName(
        await settings.getString(SettingKeys.language),
      );
      calibrationStartUid.value =
          await settings.getString(SettingKeys.calibrationStartUid) ??
          StepCalibration.defaultStartUid;
      calibrationEndUid.value =
          await settings.getString(SettingKeys.calibrationEndUid) ??
          StepCalibration.defaultEndUid;
      calibrationMeters.value =
          await settings.getDouble(SettingKeys.calibrationDistance) ??
          StepCalibration.defaultDistanceMeters;
    } catch (_) {
      // Ayarlar okunamazsa varsayılanlar kullanılır.
    }
  }

  /// Mikrofonu açar/kapatır. Açarken önce "Dinliyorum." söylenir ve
  /// bitmesi beklenir (kendi sesimiz tanınmasın), ardından titreşimle
  /// konuşma zamanı bildirilir.
  Future<void> toggleListening() async {
    _missedListens = 0;
    await _tts.stop();
    if (!_stt.isListening.value && _stt.isAvaliable.value) {
      await _speakAndWait(l10n.listening);
      await _beforeListening();
    }
    await _stt.toggleListening();
  }

  /// Titreşim; TalkBack açıksa onun sesi bitsin diye kısa bekleme.
  Future<void> _beforeListening() async {
    unawaited(Haptics.play(HapticCue.listening));
    if (screenReaderOn()) await Future<void>.delayed(screenReaderListenDelay);
  }

  /// [question]'ı sorar, bitince mikrofonu kendiliğinden açar: kullanıcı
  /// cevap için düğme aramak zorunda kalmaz.
  Future<void> _askAndListen(int request, String question) async {
    _lastAnnouncement = question;
    await _stopListening(always: true);
    await _speakAndWait(question);
    if (request != _routeRequest || !_stt.isAvaliable.value) return;
    await _beforeListening();
    if (request != _routeRequest) return;
    if (!_stt.isListening.value) await _stt.toggleListening();
  }

  Future<void> toggleNfcScan() async {
    if (_nfc.isScanning.value) {
      _nfcWanted = false;
      await _nfc.stopSession();
    } else {
      _nfcWanted = true;
      await _nfc.startSession();
    }
  }

  /// Uygulama öne gelince: NFC durumu yeniden sorulur (kullanıcı Ayarlar'dan
  /// açmış olabilir) ve Android arka planda bıraktığı için tarama yeniden
  /// başlatılır. Durum değiştiyse sesle söylenir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_onResume());
  }

  Future<void> _onResume() async {
    final before = _nfc.state.value;
    final now = await _nfc.refreshAvailability();
    if (now != before) await _say(_nfcMessage(now));
    if (now == NfcState.enabled && _nfcWanted) {
      await _nfc.stopSession();
      await _nfc.startSession();
    }
  }

  /// Okunan etiketi konum olarak doğrular ve sonucu seslendirir:
  /// - kayıtlı değilse kullanıcı uyarılır (süren yol tarifi korunur),
  /// - yol tarifi yoksa konum (ve varsa uyarı notu) söylenir,
  /// - yol tarifi sürüyorsa bu noktadan hedefe rota yeniden hesaplanır
  ///   (doğru yolda / rotadan çıktınız), hedefteyse varış bildirilir.
  Future<void> _onTagRead(int readNo) async {
    final uid = _nfc.lastTagId.value;
    if (uid.isEmpty) return;
    // "Adım bul" deneme kartları konum değildir; konumu değiştirmez.
    if (uid == calibrationStartUid.value || uid == calibrationEndUid.value) {
      unawaited(Haptics.play(HapticCue.tagKnown));
      await calibrationTag(start: uid == calibrationStartUid.value);
      return;
    }
    final request = ++_routeRequest;
    _pendingConfirm = null;
    locationStatus.value = LocationStatus.checking;
    currentNode.value = null;

    final NavigationNode? node;
    try {
      node = await _repository().findByNfcId(uid);
    } catch (_) {
      if (readNo != _nfc.tagReadCount.value) return;
      // Konum bilinmiyor (doğrulanmış sayılmaz); kullanıcı sessizlikte
      // beklemesin: kartı yeniden okutması söylenir.
      locationStatus.value = LocationStatus.error;
      unawaited(Haptics.play(HapticCue.tagUnknown));
      await _say(l10n.tagReadError);
      return;
    }
    // Bu sırada başka bir etiket okunduysa eski sonucu yazma.
    if (readNo != _nfc.tagReadCount.value) return;
    currentNode.value = node;
    locationStatus.value = node == null
        ? LocationStatus.unknownTag
        : LocationStatus.verified;
    if (kDebugMode) {
      // Saha kurulumu için: eşleştirmede aranan UID'nin birebir hâli.
      if (node == null) {
        debugPrint('[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: $uid');
        debugPrint(
          '[NFC] Pilot konuma bağlamak için: '
          'dart run tool/pilot_uid.dart bagla KONUM $uid',
        );
      } else {
        debugPrint(
          '[NFC] Etiket UID: $uid → ${node.name} (node_id: ${node.id})',
        );
      }
    }

    unawaited(
      Haptics.play(node == null ? HapticCue.tagUnknown : HapticCue.tagKnown),
    );
    if (node == null) {
      await _say(l10n.unknownTag);
      return;
    }
    await _arriveAt(request, node);
  }

  /// Konum [node] oldu (kart okundu, merdivenle kat değişti ya da
  /// geliştirici ekranından seçildi): hedef varsa rota buradan yeniden
  /// hesaplanır. [lead] verilirse "Konumunuz: ..." yerine o söylenir ve
  /// "doğru yoldasınız" eklenmez.
  Future<void> _arriveAt(
    int request,
    NavigationNode node, {
    String? lead,
  }) async {
    final location =
        lead ?? l10n.withNote(l10n.location(node.name), node.arrivalNote);

    final target = destination.value;
    if (target == null) {
      routeStatus.value = RouteStatus.idle;
      routeLines.clear();
      await _say(location);
      return;
    }

    if (target.id == node.id) {
      final door = _arrivalDoor;
      _clearNavigation();
      await _publish(request, RouteStatus.arrived, [
        l10n.withNote(l10n.arrived(node.name, door), node.arrivalNote),
      ]);
      return;
    }

    final onRoute = _routeNodeIds.contains(node.id);
    routeStatus.value = RouteStatus.processing;
    routeLines.clear();
    final outcome = await _computeRoute(
      node,
      target,
      transitionGroup: _transitionGroup,
      continuing: true,
    );
    if (request != _routeRequest) return;
    if (outcome.keepsDestination) _applyRoute(target, outcome);
    final header = switch (outcome.status) {
      RouteStatus.found when lead == null =>
        '$location ${onRoute ? l10n.onRoute : l10n.offRoute}',
      _ => location,
    };
    await _publishOutcome(request, outcome, header: header);
  }

  /// "Sonraki adım" (ya da "tamam") kat değiştirme adımlarının sonunda:
  /// merdiven bitti ya da asansörden inildi. Konum hedef kattaki aynı
  /// merdiven/asansör noktası sayılır ([LocationStatus.estimated]) ve rota
  /// oradan devam eder; sonra okunan ilk kart konumu düzeltir.
  Future<void> _changeFloor() async {
    final option = _pendingTransition;
    if (option == null) return;
    final request = ++_routeRequest;
    _pendingConfirm = null;
    _pendingTransition = null;
    final there = option.there;
    currentNode.value = there;
    locationStatus.value = LocationStatus.estimated;
    if (kDebugMode) {
      debugPrint(
        '[KAT] ${option.label} ile kat değişti; tahmini konum: '
        '${there.name}',
      );
    }
    await _arriveAt(request, there, lead: l10n.transitionArrived(option));
  }

  /// Geliştirici ekranı: kart okutmadan konumu [node] yapar (kart
  /// okunmuş gibi doğrulanmış sayılır). Kartı bağlanmamış noktalar da
  /// seçilebilir; rota denemesi içindir.
  Future<void> debugSetLocation(NavigationNode node) async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    currentNode.value = node;
    locationStatus.value = LocationStatus.verified;
    debugPrint('[DEBUG] Kartsız konum seçildi: ${node.name}');
    await _arriveAt(request, node);
  }

  /// Geçerli rotanın geçtiği noktalar (geliştirici haritasında
  /// vurgulanır).
  Set<int> get routeNodeIds => _routeNodeIds;

  void _onFinalSpeech(SttFinalResult? result) {
    // Aynı oturumun sonucu ikinci kez gelirse ikinci anons başlamaz.
    if (result == null || result.sessionId <= _lastSttSession) return;
    _lastSttSession = result.sessionId;
    _missedListens = 0;
    if (kDebugMode) {
      // Saha denemesi için: eşleştirmeye giden metnin birebir hâli.
      debugPrint('[STT] Duyulan: "${result.text}"');
    }
    unawaited(_handleHeard(result.text, result.alternatives));
  }

  /// Tanıyıcının tahminlerinden anlaşılır olanı seçip işler.
  Future<void> _handleHeard(String text, List<String> alternatives) async {
    final chosen = alternatives.isEmpty
        ? text
        : await bestHeard([text, ...alternatives]);
    if (kDebugMode && chosen != text) {
      debugPrint('[STT] Diğer tahmin kullanıldı: "$chosen"');
    }
    await handleSpeech(chosen);
  }

  /// Tahminler arasından (en olasıdan başlayarak) anlaşılır olanı seçer:
  /// önce beklenen evet/hayır cevabı, asansör/merdiven seçimi, bir sesli
  /// komut veya tam eşleşen bir yer adı; yoksa kısmi eşleşen bir yer adı
  /// (onay sorulur). Hiçbiri değilse en olası tahmin.
  ///
  /// Google tanıma bazen yer adını ilk tahminde yanlış yazar ama doğrusu
  /// diğer tahminlerdedir.
  @visibleForTesting
  Future<String> bestHeard(List<String> heard) async {
    List<NavigationNode> nodes;
    try {
      nodes = await _repository().findAll();
    } catch (_) {
      nodes = const [];
    }
    String? partial;
    for (final t in heard) {
      if ((_pendingConfirm != null && parseYesNo(t) != null) ||
          matchTransitionChoice(t, transitionOptions) != null ||
          parseVoiceCommand(t) != null) {
        return t;
      }
      switch (matchDestination(t, nodes)) {
        case DestinationFound(exact: true):
          return t;
        case DestinationFound():
          partial ??= t;
        default:
          break;
      }
    }
    return partial ?? heard.first;
  }

  /// Nihai STT metnini işler: önce bekleyen onay sorusu (evet/hayır), sonra
  /// sesli komutlar, en son hedef olarak. Geliştirici ekranındaki komut
  /// düğmeleri de bunu çağırır.
  Future<void> handleSpeech(String text) async {
    final command = parseVoiceCommand(text);
    // "Test iptal" ölçmenin her aşamasında (adım sayısı sorusunda da)
    // geçerlidir.
    if (command is CancelTestCommand) {
      await cancelCalibration();
      return;
    }
    if (calibration.value == CalibrationState.askingSteps) {
      await _answerCalibration(text);
      return;
    }
    final pending = _pendingConfirm;
    if (pending != null) {
      _pendingConfirm = null;
      switch (parseYesNo(text)) {
        case true:
          await _routeTo(pending);
          return;
        case false:
          final request = ++_routeRequest;
          routeStatus.value = RouteStatus.cancelled;
          routeLines.assignAll([l10n.declined]);
          await _askAndListen(request, l10n.declined);
          return;
        case null:
          break; // Yeni bir istek olarak işlenir.
      }
    }

    switch (command) {
      case CancelTestCommand():
        break; // Yukarıda işlendi.
      case RepeatCommand():
        await _repeatUnlessPlaceNamed(text);
      case WhereAmICommand():
        await _whereAmIOrLost();
      case LostCommand():
        await _lost();
      case StepCalibrationCommand():
        await startCalibration();
      case RemainingCommand():
        await _remaining();
      case ListPlacesCommand():
        await _listPlaces();
      case FullRouteCommand():
        await _fullRoute();
      case StepByStepCommand():
        await _speakStep(0, intro: true);
      case NextStepCommand():
        await _next();
      case PreviousStepCommand():
        await _previous();
      case SpeechRateCommand(:final change):
        await _changeRate(change, thenRepeat: isRepeatCommand(text));
      case StepLengthCommand(:final meters):
        await _setStepLength(meters);
      case null:
        await requestRouteTo(text);
    }
  }

  /// "Tamam" / "Sonraki": sıradaki adım. Kat değiştirme adımlarının
  /// sonunda kat değişir.
  Future<void> _next() async {
    if (_pendingTransition != null &&
        (_routeSteps.isEmpty ||
            (_stepIndex != null && _stepIndex! >= _routeSteps.length - 1))) {
      await _changeFloor();
      return;
    }
    await _speakStep(_stepIndex == null ? 0 : _stepIndex! + 1);
  }

  /// "Önceki adım": bir önceki adım.
  Future<void> _previous() async {
    final i = _stepIndex;
    await _speakStep(i == null || i == 0 ? -1 : i - 1);
  }

  /// Adım ekranındaki "Sonraki adım" düğmesi: "tamam" demekle aynıdır.
  /// Açık mikrofon önce kapatılır (düğmeye basmak cevaptır).
  Future<void> nextStep() async {
    _pendingConfirm = null;
    await _stopListening();
    await _next();
    unawaited(
      Haptics.play(_atLastStep ? HapticCue.stepLast : HapticCue.stepNext),
    );
  }

  /// Adım ekranındaki "Önceki adım" düğmesi.
  Future<void> previousStep() async {
    _pendingConfirm = null;
    await _stopListening();
    unawaited(Haptics.play(HapticCue.stepPrevious));
    await _previous();
  }

  /// Okunan talimat rotanın son talimatı mı (sonrası yalnızca kart/varış)?
  bool get _atLastStep {
    final i = _stepIndex;
    return routeStatus.value == RouteStatus.found &&
        _pendingTransition == null &&
        i != null &&
        _routeSteps.isNotEmpty &&
        i >= _routeSteps.length - 1;
  }

  /// "Adım bul" durumu.
  final calibration = CalibrationState.idle.obs;
  final calibrationStartUid = StepCalibration.defaultStartUid.obs;
  final calibrationEndUid = StepCalibration.defaultEndUid.obs;
  final calibrationMeters = StepCalibration.defaultDistanceMeters.obs;

  /// Adım sayısı sorusu bir kez yinelendi mi?
  bool _calibrationRetried = false;

  /// "Adım bul" komutu: nasıl yapılacağını söyler, başlangıç kartı beklenir.
  Future<void> startCalibration() async {
    calibration.value = CalibrationState.waitingStart;
    await _say(l10n.calibrationIntro(calibrationMeters.value));
  }

  /// Deneme kartı okundu ([start] başlangıç, değilse bitiş). Geliştirici
  /// menüsü gerçek kart yokken bunu doğrudan çağırır.
  Future<void> calibrationTag({required bool start}) async {
    await _stopListening();
    if (start) {
      calibration.value = CalibrationState.walking;
      await _say(l10n.calibrationStarted);
      return;
    }
    if (calibration.value != CalibrationState.walking) {
      await _say(l10n.calibrationNeedStart);
      return;
    }
    calibration.value = CalibrationState.askingSteps;
    _calibrationRetried = false;
    await _askAndListen(_routeRequest, l10n.calibrationAsk);
  }

  /// "Test iptal": süren adım ölçmesini bırakır.
  Future<void> cancelCalibration() async {
    if (calibration.value == CalibrationState.idle) {
      await _say(l10n.calibrationNotRunning);
      return;
    }
    calibration.value = CalibrationState.idle;
    await _say(l10n.calibrationCancelled);
  }

  Future<void> _answerCalibration(String text) async {
    if (parseYesNo(text) == false) {
      calibration.value = CalibrationState.idle;
      await _say(l10n.calibrationCancelled);
      return;
    }
    final steps = parseStepCount(text);
    if (steps == null) {
      if (_calibrationRetried) {
        calibration.value = CalibrationState.idle;
        await _say(l10n.calibrationCancelled);
        return;
      }
      _calibrationRetried = true;
      await _askAndListen(_routeRequest, l10n.calibrationAskAgain);
      return;
    }
    calibration.value = CalibrationState.idle;
    final meters = calibrationMeters.value;
    final length = calibratedStepLength(meters, steps);
    if (length == null) {
      await _say(l10n.calibrationOdd(meters, steps));
      return;
    }
    _stepLength = length;
    try {
      await _settings().setDouble(SettingKeys.stepLength, length);
    } catch (_) {}
    await _say(l10n.calibrationSaved(meters, steps, length));
  }

  /// Geliştirici menüsü: deneme mesafesi ve kart UID'leri (kalıcı).
  Future<void> setCalibrationMeters(double meters) async {
    calibrationMeters.value = meters;
    try {
      await _settings().setDouble(SettingKeys.calibrationDistance, meters);
    } catch (_) {}
  }

  /// Son okunan kartı deneme kartı yapar ([start] başlangıç).
  Future<void> bindCalibrationCard({required bool start}) async {
    final uid = _nfc.lastTagId.value;
    if (uid.isEmpty) return;
    (start ? calibrationStartUid : calibrationEndUid).value = uid;
    try {
      await _settings().setString(
        start ? SettingKeys.calibrationStartUid : SettingKeys.calibrationEndUid,
        uid,
      );
    } catch (_) {}
  }

  /// Ekrandan gelen kısa bir bilgiyi seslendirir (ör. hedef listesi).
  Future<void> announce(String text) => _say(text);

  /// Adım ekranındaki "Kayboldum" düğmesi (yolculukta mikrofon gerekmez).
  Future<void> lost() async {
    _pendingConfirm = null;
    await _stopListening();
    unawaited(Haptics.play(HapticCue.lost));
    await _lost();
  }

  /// Son bilinen konum, bulunulan adım ve oradan en yakın kartlı noktalar;
  /// ardından kart okutma ricası. Rota değişmez: kart okununca her zamanki
  /// gibi "Doğru yoldasınız" ya da yeni rota gelir.
  Future<void> _lost() async {
    final node = currentNode.value;
    if (node == null || !hasLocation) {
      await _say(l10n.lostUnknown);
      return;
    }
    final parts = <String>[
      l10n.lostLast(
        node.name,
        estimated: locationStatus.value == LocationStatus.estimated,
      ),
    ];
    final target = destination.value;
    final step = _stepIndex;
    if (target != null &&
        routeStatus.value == RouteStatus.found &&
        step != null &&
        step < _routeSteps.length) {
      parts.add(l10n.lostStep(shortPlaceName(target.name), _routeSteps[step]));
    }
    try {
      final nearest = await _nearestCards(node);
      if (nearest.isNotEmpty) parts.add(l10n.lostNearest(nearest));
    } catch (_) {
      // Veritabanı okunamazsa yalnızca kart arama ricası söylenir.
    }
    parts.add(l10n.lostSearch);
    await _say(parts.join(' '));
  }

  /// [from] noktasından yürüyerek en yakın (aynı kattaki) en fazla [count]
  /// kartlı nokta ve mesafesi.
  Future<List<(String, String)>> _nearestCards(
    NavigationNode from, {
    int count = 2,
  }) async {
    final (:nodes, :planner) = await _graph();
    final found = <(NavigationNode, double)>[];
    for (final n in nodes) {
      if (n.id == from.id || n.nfcId == null || n.floor != from.floor) {
        continue;
      }
      final route = planner.findRoute(from.id!, n.id!);
      if (route == null || route.isEmpty) continue;
      found.add((n, route.totalDistanceMeters));
    }
    found.sort((a, b) => a.$2.compareTo(b.$2));
    return [
      for (final (n, m) in found.take(count))
        (n.name, formatDistance(m, _stepLength)),
    ];
  }

  /// Adım ekranını kapatır; yolculuk ve sesli komutlar sürer.
  Future<void> closeStepPanel() async {
    stepPanelOpen.value = false;
    await _stopListening();
    await _tts.stop();
    await _say(l10n.stepPanelClosed);
  }

  /// Adım ekranını yeniden açar ve bulunulan talimatı okur.
  Future<void> openStepPanel() async {
    if (!hasActiveSteps) return;
    stepPanelOpen.value = true;
    await repeatRoute();
  }

  /// Adım ekranı açılabilir mi (yolculuk sürüyor mu)?
  bool get hasActiveSteps => routeStatus.value == RouteStatus.found;

  /// Onay sorusuna düğmeyle cevap ("Evet" / "Hayır").
  Future<void> answerConfirm(bool yes) async {
    if (_pendingConfirm == null) return;
    await _stopListening();
    await handleSpeech(yes ? 'evet' : 'hayır');
  }

  /// Seçim penceresindeki "Vazgeç": hedef ve seçim bırakılır.
  Future<void> cancelNavigation() async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    _clearNavigation();
    await _stopListening();
    await _publish(request, RouteStatus.cancelled, [l10n.cancelled]);
  }

  /// Sesle konuşmadan "Neredeyim?" (düğme).
  Future<void> whereAmI() async {
    if (hasActiveSteps) return lost();
    await _stopListening();
    await _whereAmI();
  }

  /// "Neredeyim": yolculukta (adımlar varken) uzun cevap ([_lost]: son
  /// kart, bulunulan adım, en yakın kartlar); değilse kısa konum cevabı.
  /// Sesli komut, ana ekran düğmesi ve adım ekranı aynı cevabı verir.
  Future<void> _whereAmIOrLost() => hasActiveSteps ? _lost() : _whereAmI();

  /// Ana ekran düzenini değiştirir ve kaydeder (geliştirici ekranı).
  Future<void> setLayout(HomeLayout value) async {
    layout.value = value;
    try {
      await _settings().setString(SettingKeys.homeLayout, value.name);
    } catch (_) {}
  }

  /// Ekran tanıtımını değiştirir ve kaydeder (geliştirici ekranı).
  Future<void> setScreenDescription(ScreenDescription value) async {
    screenDescription.value = value;
    try {
      await _settings().setString(SettingKeys.screenDescription, value.name);
    } catch (_) {}
  }

  /// Dili değiştirir ve kaydeder (geliştirici ekranı): ekran metinleri,
  /// konuşma ve tanıma dili birlikte değişir. "Sistem" telefonun dilidir.
  /// Ekran [L10n.changes] ile yeniden çizilir.
  Future<void> setLanguage(LanguageSetting value) async {
    languageSetting.value = value;
    final language = value.resolve(
      PlatformDispatcher.instance.locale.languageCode,
    );
    L10n.use(language);
    await _tts.setLanguage(language);
    await _stt.setLanguage(language);
    // Yeni dilde ses yoksa hemen söylenir (yeni dilin metniyle).
    if (_tts.voiceStatus.value != TtsVoiceStatus.ready) {
      await _say(l10n.ttsVoiceMissing);
    }
    try {
      await _settings().setString(SettingKeys.language, value.name);
    } catch (_) {}
  }

  /// Bütün noktalar ve onlardan kurulan rota planlayıcı (veritabanından).
  Future<({List<NavigationNode> nodes, RoutePlanner planner})> _graph() async {
    final repo = _repository();
    final nodes = await repo.findAll();
    final planner = RoutePlanner(
      nodeIds: [for (final n in nodes) n.id!],
      connections: await repo.findAllConnections(),
    );
    return (nodes: nodes, planner: planner);
  }

  /// Mikrofonu kapatır; kapatılamazsa sessizce geçer. [always] ise
  /// dinleme görünmese de kapatılır (açılmakta olan oturum da kesilir).
  Future<void> _stopListening({bool always = false}) async {
    try {
      if (always || _stt.isListening.value) await _stt.stopListening();
    } catch (_) {}
  }

  /// Adım ekranının başlığını ("2. adım / 5") ve metnini [i]. adımdan
  /// yazar.
  void _showStep(int i) {
    final steps = _routeSteps;
    if (i < 0 || i >= steps.length) return;
    stepPanelTitle.value = l10n.stepTitle(i + 1, steps.length);
    stepPanelText.value = steps[i];
  }

  /// Geliştirici ekranı için yolculuğun anlık durumu ("Adım verisi").
  /// Kullanıcıya okunmaz.
  List<String> debugSnapshot() {
    final step = _stepIndex;
    final steps = _routeSteps;
    String meters(double? m) => m == null ? '-' : '${m.toStringAsFixed(1)} m';
    return [
      'Konum: ${currentNode.value?.name ?? '-'} (${locationStatus.value.name})',
      'Hedef: ${destination.value?.name ?? '-'}',
      'Rota durumu: ${routeStatus.value.name}',
      'Talimat: ${step == null ? '-' : '${step + 1} / ${steps.length}'}',
      'Kartlı noktaya varan talimat: '
          '${_cardStep == null ? '-' : _cardStep! + 1}',
      'Bu parçanın varışı: ${_legTarget?.name ?? '-'}',
      'Kalan: ${meters(_remainingMeters)}',
      'Geçiş grubu: ${_transitionGroup ?? '-'}',
      'Adım uzunluğu: ${(_stepLength * 100).round()} cm',
      'Kısa talimat sınırı: $_shortStepLimit adım '
          '(${(_shortStepLimit * _stepLength).toStringAsFixed(1)} m); '
          'kısalar sonrakiyle tek adım olur',
      'Konuşma hızı: ${_tts.rate.toStringAsFixed(2)}',
      'Art arda duyulmayan dinleme: $_missedListens',
      'Onay bekleyen hedef: ${_pendingConfirm?.name ?? '-'}',
      for (final (i, s) in steps.indexed)
        '${i == step ? '▶' : ' '} ${i + 1}. $s'
            '${i < _stepMeters.length && isShortStep(_stepMeters[i], _stepLength, _shortStepLimit) ? ' (kısa)' : ''}',
    ];
  }

  /// "Tekrar" içeren cümle bir yer adını da açıkça söylüyorsa ("toplantı
  /// odasına tekrar gitmek istiyorum") o hedefe gidilir; değilse son anons
  /// yeniden okunur.
  Future<void> _repeatUnlessPlaceNamed(String text) async {
    try {
      final nodes = await _repository().findAll();
      if (matchDestination(text, nodes) is DestinationFound) {
        await requestRouteTo(text);
        return;
      }
    } catch (_) {
      // Veritabanı okunamazsa tekrar isteği olarak ele alınır.
    }
    await repeatRoute();
  }

  /// "Tekrar et": yolculukta yalnızca bulunulan adımı (özet ve tanıtım
  /// tekrarlanmaz), değilse son sonucu ya da son söyleneni yeniden okur.
  /// Bütün yol için "Tüm yolu söyle".
  Future<void> repeatRoute() async {
    final step = _stepIndex;
    if (step != null && step < _routeSteps.length) {
      await _speakStep(step);
      return;
    }
    final text = routeLines.isNotEmpty ? _lastPublished : _lastAnnouncement;
    if (text.isEmpty || routeStatus.value == RouteStatus.processing) {
      await _say(l10n.nothingToRepeat);
      return;
    }
    await _say(text);
  }

  Future<void> _whereAmI() async {
    final node = currentNode.value;
    if (node == null || !hasLocation) {
      await _say(l10n.whereUnknown);
      return;
    }
    var text = locationStatus.value == LocationStatus.estimated
        ? l10n.locationEstimated(node.name)
        : l10n.withNote(l10n.location(node.name), node.arrivalNote);
    final target = destination.value;
    final step = _stepIndex;
    final next = step != null && step < _routeSteps.length
        ? _routeSteps[step]
        : _nextStep;
    if (target != null && next != null) {
      text += ' ${l10n.whereTarget(shortPlaceName(target.name), next)}';
    }
    await _say(text);
  }

  Future<void> _remaining() async {
    final target = destination.value;
    final meters = _remainingMeters;
    if (target == null || meters == null) {
      await _say(l10n.noActiveRoute);
      return;
    }
    final distance = formatDistance(meters, _stepLength);
    final via = _legTarget;
    await _say(
      via != null && via.id != target.id
          ? l10n.remainingVia(target.name, via.name, distance)
          : l10n.remaining(target.name, distance),
    );
  }

  Future<void> _listPlaces() async {
    try {
      final nodes = [
        for (final n in await _repository().findAll())
          if (!n.isWaypoint) n,
      ];
      await _say(
        nodes.isEmpty
            ? l10n.noPlaces
            : l10n.places([for (final n in nodes) n.name]),
      );
    } catch (_) {
      await _say(l10n.databaseError);
    }
  }

  Future<void> _fullRoute() async {
    if (routeStatus.value != RouteStatus.found || routeLines.isEmpty) {
      await _say(l10n.noActiveRoute);
      return;
    }
    // Adım numaraları okunmaz (ses kısa kalır).
    await _say(routeLines.map(withoutNumber).join(' '));
  }

  /// Rotanın [index]. adımını okur. Adım ekranı kapalıyken, kart
  /// noktasına veya hedefe varmıyorsa ardından mikrofon açılır ve "tamam"
  /// beklenir. Sınırın dışındaysa kullanıcı uyarılır ve bulunulan adım
  /// korunur.
  Future<void> _speakStep(int index, {bool intro = false}) async {
    final steps = _routeSteps;
    if (routeStatus.value != RouteStatus.found || steps.isEmpty) {
      await _say(l10n.noActiveRoute);
      return;
    }
    if (index >= steps.length) {
      _stepIndex = steps.length - 1;
      await _say(l10n.noMoreSteps);
      return;
    }
    final first = index < 0;
    final i = first ? 0 : index;
    final step = _stepAt(i);
    _stepIndex = i;
    _showStep(i);
    final text = [
      if (first) l10n.firstStepAlready,
      if (intro) l10n.stepCount(steps.length),
      step.text,
    ].join(' ');
    if (step.waitsOk && !_stepsByButton) {
      await _askAndListen(_routeRequest, text);
    } else {
      await _say(text);
    }
  }

  /// Mikrofon hiçbir söz tanımadan kapandı. İlk seferde "tekrar söyleyin"
  /// denip mikrofon bir kez daha açılır; yine duyulmazsa ne yapılacağı
  /// söylenir ve mikrofon kapalı kalır. "Tekrar et" son anonsu okumaya
  /// devam eder.
  Future<void> _onNoSpeech() async {
    if (_missedListens++ == 0) {
      await _stopListening(always: true);
      await _speakAndWait(l10n.notHeardRetry);
      if (!_stt.isAvaliable.value) return;
      await _beforeListening();
      if (!_stt.isListening.value) await _stt.toggleListening();
      return;
    }
    _missedListens = 0;
    final step = _stepIndex;
    final waitingOk =
        routeStatus.value == RouteStatus.found &&
        step != null &&
        step < _routeSteps.length &&
        _stepAt(step).waitsOk;
    await _stopListening(always: true);
    unawaited(_speak(waitingOk ? l10n.notHeardStep : l10n.notHeard));
  }

  /// Konuşma hızını değiştirir ve kaydeder. [thenRepeat] ise ("daha yavaş
  /// tekrar eder misin") onay cümlesi yerine son anons yeni hızla okunur;
  /// yavaşlamış ses değişikliği zaten belli eder.
  Future<void> _changeRate(int change, {bool thenRepeat = false}) async {
    final last = _lastAnnouncement;
    final before = _tts.rate;
    final wanted = change == 0 ? TtsService.defaultRate : before + 0.1 * change;
    await _tts.setRate(wanted);
    final now = _tts.rate;
    try {
      await _settings().setDouble(SettingKeys.speechRate, now);
    } catch (_) {}
    if (thenRepeat && (routeLines.isNotEmpty || last.isNotEmpty)) {
      if (routeLines.isNotEmpty) {
        await repeatRoute();
      } else {
        await _say(last);
      }
      return;
    }
    await _say(switch (change) {
      0 => l10n.rateNormal,
      _ when now == before => change < 0 ? l10n.rateSlowest : l10n.rateFastest,
      < 0 => l10n.rateSlower,
      _ => l10n.rateFaster,
    });
  }

  Future<void> _setStepLength(double? meters) async {
    if (meters == null) {
      await _say(l10n.stepAsk);
      return;
    }
    _stepLength = meters;
    try {
      await _settings().setDouble(SettingKeys.stepLength, meters);
    } catch (_) {}
    await _say(l10n.stepSaved(meters));
  }

  /// Doğrulanmış NFC başlangıcından [destinationText] ile söylenen yere
  /// rota hesaplar. Anlaşılan hedef her zaman önce sorulur ("104 numaralı
  /// odaya gitmek istiyorsunuz, değil mi?") ve cevap dinlenir; rota "evet"
  /// denince hesaplanır. Asansör/merdiven seçimi bekleniyorsa ve cümle bir
  /// seçimse ("asansör", "merdivenden") o seçenek kullanılır.
  ///
  /// Sesli hedefin giriş noktasıdır. Listeden seçilen hedef
  /// [selectDestination] ile gelir ve onay sorulmaz.
  Future<void> requestRouteTo(String destinationText) async {
    final choice =
        matchTransitionChoice(destinationText, transitionOptions) ??
        await _laterTransitionChoice(destinationText);
    if (choice != null) {
      await chooseTransition(choice);
      return;
    }

    final request = ++_routeRequest;
    _pendingConfirm = null;
    routeLines.clear();
    _clearNavigation();

    final startId = currentNode.value?.id;
    if (!hasLocation || startId == null) {
      await _publish(request, RouteStatus.needsLocation, [l10n.needsLocation]);
      return;
    }

    routeStatus.value = RouteStatus.processing;
    final List<NavigationNode> nodes;
    try {
      nodes = await _repository().findAll();
    } on DatabaseException {
      await _publish(request, RouteStatus.databaseError, [l10n.databaseError]);
      return;
    } catch (_) {
      await _publish(request, RouteStatus.error, [l10n.error]);
      return;
    }
    if (request != _routeRequest) return;

    switch (matchDestination(destinationText, nodes)) {
      case DestinationEmpty():
        await _publish(request, RouteStatus.emptyDestination, [
          l10n.emptyDestination,
        ]);
      case DestinationNotFound():
        await _publish(request, RouteStatus.notFound, [
          l10n.notFound(destinationText),
        ]);
      case DestinationAmbiguous(:final candidates):
        // Ekranda tam adlar; seste oda kodu ve kişi adları (unvansız).
        await _publish(
          request,
          RouteStatus.ambiguous,
          [
            l10n.ambiguous(destinationText, [
              for (final c in candidates) c.name,
            ]),
          ],
          spoken: l10n.ambiguousSpoken(destinationText, [
            for (final c in candidates) c.name,
          ]),
        );
      case DestinationFound(:final node) when node.id == startId:
        await _publish(request, RouteStatus.alreadyThere, [
          l10n.alreadyThere(node.name),
        ]);
      case DestinationFound(:final node):
        // Ses yanlış duyulmuş olabilir ("toplantımız" → Toplantı Odası 1,
        // "104" → "114"): rota, kullanıcı anlaşılan hedefi onaylayınca
        // hesaplanır.
        _pendingConfirm = node;
        final question = l10n.confirm(node.name);
        routeStatus.value = RouteStatus.confirming;
        routeLines.assignAll([question]);
        await _askAndListen(request, question);
    }
  }

  /// Manuel hedef listesi: veritabanındaki kayıtlı yerler (etiketsiz ara
  /// noktalar hariç), kata ve ada göre sıralı. Her çağrıda veritabanından
  /// okunur; saha verisiyle eklenen yeni yerler listeye kendiliğinden
  /// girer.
  Future<List<NavigationNode>> selectablePlaces() async {
    final places = [
      for (final n in await _repository().findAll())
        if (!n.isWaypoint) n,
    ];
    places.sort(comparePlaces);
    return places;
  }

  /// Konum listesinde seçilebilecek yerler: kartı bağlı noktalar.
  Future<List<NavigationNode>> selectableLocations() async => [
    for (final n in await selectablePlaces())
      if (n.nfcId != null) n,
  ];

  /// "Konumumu listeden seç": kart okutmadan konum seçilir. Konum tahmini
  /// sayılır ([LocationStatus.estimated]); ilk okunan kart doğrular. Hedef
  /// varsa rota buradan yeniden hesaplanır. [announce] `false` ise (hemen
  /// ardından hedef seçilecek) hedef yokken konum söylenmez.
  Future<void> selectLocation(
    NavigationNode node, {
    bool announce = true,
  }) async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    await _stopListening();
    currentNode.value = node;
    locationStatus.value = LocationStatus.estimated;
    if (!announce && destination.value == null) return;
    await _arriveAt(request, node, lead: l10n.locationSelected(node.name));
  }

  /// Listeden seçilen hedefe rota hesaplar. Kullanıcı hedefi açıkça seçtiği
  /// için onay sorulmaz. Dinleme sürüyorsa durdurulur.
  Future<void> selectDestination(NavigationNode node) async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    routeLines.clear();
    _clearNavigation();
    await _stopListening();
    final startId = currentNode.value?.id;
    if (hasLocation && node.id == startId) {
      await _publish(request, RouteStatus.alreadyThere, [
        l10n.alreadyThere(node.name),
      ]);
      return;
    }
    await _routeTo(node, request: request);
  }

  /// Seçim yapılmış bir kat değişimi yolculuğunda "merdiven"/"asansör"
  /// denirse (ör. asansör seçildi, sonra başka bir etiket okutuldu) seçenekler
  /// bulunulan yerden yeniden hesaplanır ve söylenen tür seçilir. Kat
  /// değişimi yoksa veya cümle bir seçim değilse `null` (cümle hedef olarak
  /// işlenir).
  Future<TransitionOption?> _laterTransitionChoice(String text) async {
    final target = destination.value;
    final start = currentNode.value;
    if (target == null ||
        start == null ||
        _transitionGroup == null ||
        !hasLocation) {
      return null;
    }
    final words = normalizePlaceName(text).split(' ');
    if (!words.any(
      (w) =>
          w.startsWith('asansör') ||
          w.startsWith('merdiven') ||
          w.startsWith('elevator') ||
          w.startsWith('stair') ||
          w == 'lift',
    )) {
      return null;
    }
    try {
      final (:nodes, :planner) = await _graph();
      if (!needsFloorChange(start, target, nodes)) return null;
      final options = nearestPerKind(
        findTransitionOptions(
          start: start,
          toFloor: target.floor!,
          nodes: nodes,
          planner: planner,
        ).available,
      );
      return matchTransitionChoice(text, options);
    } catch (_) {
      return null;
    }
  }

  /// Kat değişimi için asansör veya merdiveni seçer (düğme veya ses).
  /// Rota, bu kattaki geçiş etiketine kadar hesaplanır; hedef korunur.
  Future<void> chooseTransition(TransitionOption option) async {
    final target = destination.value;
    if (target == null) return;
    final request = ++_routeRequest;
    _pendingConfirm = null;
    final start = currentNode.value;
    if (!hasLocation || start == null) {
      // Seçim, hedef ve seçenekler korunarak doğrulanmış konum bekler.
      routeStatus.value = RouteStatus.needsLocation;
      routeLines.assignAll([l10n.needsLocation]);
      await _say(l10n.needsLocation);
      return;
    }
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      start,
      target,
      transitionGroup: option.group,
      afterChoice: true,
    );
    if (request != _routeRequest) return;
    if (outcome.keepsDestination) _applyRoute(target, outcome);
    await _publishOutcome(request, outcome);
  }

  /// Bilinen hedefe ([target]) bulunulan konumdan rota hesaplar ve
  /// seslendirir.
  Future<void> _routeTo(NavigationNode target, {int? request}) async {
    final req = request ?? ++_routeRequest;
    final start = currentNode.value;
    if (!hasLocation || start == null) {
      await _publish(req, RouteStatus.needsLocation, [l10n.needsLocation]);
      return;
    }
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(start, target);
    if (req != _routeRequest) return;
    if (outcome.keepsDestination) _applyRoute(target, outcome);
    await _publishOutcome(req, outcome);
  }

  void _applyRoute(NavigationNode target, _RouteOutcome outcome) {
    destination.value = target;
    transitionOptions.assignAll(outcome.options);
    _transitionGroup = outcome.transitionGroup;
    _routeNodeIds = outcome.nodeIds;
    _arrivalDoor = outcome.door;
    _remainingMeters = outcome.meters;
    _legTarget = outcome.legTarget;
    _nextStep = outcome.nextStep;
    _routeSteps = outcome.steps;
    _stepMeters = outcome.stepMeters;
    _cardStep = outcome.cardStep;
    _stepIndex = null;
    _pendingTransition = outcome.transition;
  }

  void _clearNavigation() {
    destination.value = null;
    transitionOptions.clear();
    _transitionGroup = null;
    _routeNodeIds = const {};
    _arrivalDoor = null;
    _remainingMeters = null;
    _legTarget = null;
    _nextStep = null;
    _routeSteps = const [];
    _stepMeters = const [];
    _cardStep = null;
    _stepIndex = null;
    _pendingTransition = null;
    stepPanelOpen.value = false;
  }

  /// [start]'tan [target]'a rota hesaplar. Hedef başka kattaysa
  /// [transitionGroup] seçilen asansör/merdivendir; verilmediyse seçenekler
  /// sunulur.
  ///
  /// [continuing]: yolculuk sürüyor (kart okundu, kat değişti). O zaman
  /// toplam mesafe yeniden söylenmez; yalnızca yolculuğun başında söylenir.
  /// [afterChoice]: kullanıcı asansör/merdiven seçti; soru mesafeleri zaten
  /// söyledi, doğrudan adımlara geçilir.
  Future<_RouteOutcome> _computeRoute(
    NavigationNode start,
    NavigationNode target, {
    String? transitionGroup,
    bool continuing = false,
    bool afterChoice = false,
  }) async {
    if (target.id == start.id) {
      return _RouteOutcome.fail(
        RouteStatus.alreadyThere,
        l10n.alreadyThere(target.name),
      );
    }
    try {
      final (:nodes, :planner) = await _graph();
      final nodesById = {for (final n in nodes) n.id!: n};

      if (needsFloorChange(start, target, nodes)) {
        return _floorChangeOutcome(
          start: start,
          destination: target,
          nodes: nodes,
          nodesById: nodesById,
          planner: planner,
          transitionGroup: transitionGroup,
          continuing: continuing,
          afterChoice: afterChoice,
        );
      }

      final route = planner.findRoute(start.id!, target.id!);
      if (route == null || route.isEmpty) {
        return _RouteOutcome.fail(RouteStatus.noRoute, l10n.noRoute);
      }
      return _walkOutcome(
        route: route,
        start: start,
        legTarget: target,
        nodesById: nodesById,
        guidedSummary: (distance) => continuing
            ? l10n.continuing(target)
            : l10n.routeReady(shortPlaceName(target.name), distance),
        plainSummary: continuing ? l10n.continuing(target) : null,
        guidedArrivalHint: arrivalHintFor(target),
        fresh: !continuing,
      );
    } on DatabaseException {
      return _RouteOutcome.fail(RouteStatus.databaseError, l10n.databaseError);
    } catch (_) {
      // Eksik servis kaydı, tutarsız graf verisi (ArgumentError) vb.
      return _RouteOutcome.fail(RouteStatus.error, l10n.error);
    }
  }

  /// Yürüyüş rotasının ekrandaki satırları ve seslendirilen kısmı.
  ///
  /// Plan yönleri (heading) varsa adımlar kullanıcının duruşuna göre
  /// hesaplanır ([buildGuidedInstructions]); yoksa bağlantıların sabit
  /// yönleri okunur ([buildRouteInstructions]).
  ///
  /// Seste özet ve bir sonraki etiketli noktaya kadarki adımlar okunur;
  /// kalan adımlar o etiket okutulunca söylenir. Ara noktaların çoğu
  /// etiketsiz olduğundan ([NodeKind.waypoint]) bu, ilk etiketli noktaya
  /// kadarki tüm adımlardır.
  _RouteOutcome _walkOutcome({
    required RouteResult route,
    required NavigationNode start,
    required NavigationNode legTarget,
    required Map<int, NavigationNode> nodesById,
    required String Function(String distance) guidedSummary,
    required String guidedArrivalHint,
    String? plainSummary,
    String? plainArrivalHint,
    RouteStatus status = RouteStatus.found,
    String? transitionGroup,
    TransitionOption? transition,
    bool fresh = false,
    String? spokenSummary,
  }) {
    final List<String> steps;
    final List<NavigationNode?> stepTargets;
    final List<double> stepMeters;
    if (canGuide(route, start)) {
      steps = buildGuidedInstructions(
        route: route,
        nodesById: nodesById,
        start: start,
        summary: guidedSummary,
        arrivalHint: guidedArrivalHint,
        stepLengthMeters: _stepLength,
      );
      final legs = buildLegs(route: route, nodesById: nodesById, start: start);
      stepTargets = [for (final leg in legs) leg.target];
      stepMeters = [for (final leg in legs) leg.meters];
    } else {
      final plain = buildRouteInstructions(
        route: route,
        nodesById: nodesById,
        destination: legTarget,
        stepLengthMeters: _stepLength,
      );
      steps = [
        plainSummary ?? plain.first,
        ...plain.skip(1),
        ?plainArrivalHint,
      ];
      stepTargets = [
        for (final c in route.connections) nodesById[c.destinationNodeId],
      ];
      stepMeters = [for (final c in route.connections) c.distance];
    }

    // Seste: özet + ilk adım; sonrakiler "Sonraki adım" ile tek tek okunur.
    final guided = canGuide(route, start);
    final walkLines = _stepLines(steps.sublist(1), plainArrivalHint, guided);
    // Asansör/merdiven adımları yürüyüşten sonra gelir; her biri ayrı bir
    // adımdır ve "Sonraki adım" bekler.
    final transitionLines = transition == null
        ? const <String>[]
        : transitionSteps(transition);
    final lines = [...walkLines, ...transitionLines];
    final meters = [
      for (var i = 0; i < walkLines.length; i++)
        i < stepMeters.length ? stepMeters[i] : 0.0,
      for (final _ in transitionLines) 0.0,
    ];
    // Kart okutulacak ilk nokta; asansör kartı istenmez (adımlar kartsız
    // ilerler, okunursa konumu doğrular).
    var cardIndex = stepTargets.indexWhere(
      (n) => n?.nfcId != null && !(n!.kind?.isTransition ?? false),
    );
    if (cardIndex < 0 || cardIndex >= walkLines.length) {
      cardIndex = lines.length - 1;
    }
    // Asansöre/merdivene varan adım ve kat değiştirme adımları kısa
    // adımlarla birleşmez.
    final merged = mergeShortSteps(
      lines,
      meters: meters,
      cardStep: cardIndex,
      standalone: {
        for (final (i, n) in stepTargets.indexed)
          if (i < walkLines.length && (n?.kind?.isTransition ?? false)) i,
        for (var i = walkLines.length; i < lines.length; i++) i,
      },
      stepLength: _stepLength,
      maxShortSteps: _shortStepLimit,
    );
    final stepLines = merged.lines;
    final cardStep = merged.cardStep;
    // Yolculuğun başında adım ekranı açılır; sürerken açık kalıyorsa
    // adımlar yine düğmeyle ilerler.
    final panel = fresh || stepPanelOpen.value;
    final firstStep = stepSpeech(
      stepLines,
      0,
      cardStep: cardStep,
      panel: panel,
      finalPrompt: transition == null
          ? null
          : l10n.transitionDonePrompt(transition, panel: panel),
    );
    final hint = stepLines.length > 1 ? l10n.repeatHintMulti : l10n.repeatHint;

    // Yolculuğun başında: tanıtım (hedef, toplam yol; [spokenSummary] boşsa
    // okunmaz), adım ekranı, adım sayısı ve 1. adım. Yolculuk sürerken
    // yalnızca adım okunur (toplam mesafe bir kez söylenir).
    final summary = spokenSummary ?? steps.first;
    final spoken = [
      if (fresh) ...[
        if (summary.isNotEmpty) summary,
        ?_panelIntro,
        if (stepLines.length > 1) l10n.stepCount(stepLines.length),
      ],
      firstStep.text,
    ].join(' ');

    return _RouteOutcome(
      status,
      [
        steps.first,
        // Ekranda plan yönlü adımlar numaralıdır; düz rotanın adımları
        // zaten "İlk önce", "Son olarak" diye başlar.
        for (final (i, l) in stepLines.indexed)
          stepLines.length == 1 || !guided ? l : '${i + 1}. $l',
        hint,
      ],
      spoken: spoken,
      fresh: fresh,
      nodeIds: {
        start.id!,
        for (final c in route.connections) c.destinationNodeId,
      },
      door: route.connections.last.doorSide,
      meters: route.totalDistanceMeters,
      legTarget: legTarget,
      nextStep: stepLines.isEmpty ? null : stepLines.first,
      steps: stepLines,
      stepMeters: merged.meters,
      cardStep: cardStep,
      waitsOk: firstStep.waitsOk,
      transitionGroup: transitionGroup,
      transition: transition,
    );
  }

  /// Adım adım okunacak satırlar. Düz rotada ayrı satır olan varış ipucu
  /// son adıma eklenir; plan yönlü rotada zaten son adımın içindedir.
  List<String> _stepLines(
    List<String> lines,
    String? arrivalHint,
    bool guided,
  ) {
    if (guided || arrivalHint == null || lines.length < 2) return lines;
    return [
      ...lines.sublist(0, lines.length - 2),
      '${lines[lines.length - 2]} ${lines.last}',
    ];
  }

  /// Hedef başka kattayken: seçim istemi, seçilen geçişe yürüyüş ve kat
  /// değiştirme adımları ya da (geçişin önündeyken) yalnızca kat
  /// değiştirme adımları. Asansör de merdiven gibi kartsız ilerler: son
  /// adımda "Sonraki adım" denince kat değişir.
  _RouteOutcome _floorChangeOutcome({
    required NavigationNode start,
    required NavigationNode destination,
    required List<NavigationNode> nodes,
    required Map<int, NavigationNode> nodesById,
    required RoutePlanner planner,
    required String? transitionGroup,
    bool continuing = false,
    bool afterChoice = false,
  }) {
    final found = findTransitionOptions(
      start: start,
      toFloor: destination.floor!,
      nodes: nodes,
      planner: planner,
      destination: destination,
    );
    // Seçilmiş geçiş (yolculuk sürerken) en yakın olmasa da korunur; yeni
    // seçimde her türün yalnızca en yakını sunulur.
    final chosen = found.available
        .where((o) => o.group == transitionGroup)
        .firstOrNull;
    final options = nearestPerKind(found.available);

    if (chosen == null) {
      if (options.isEmpty) {
        return _RouteOutcome.fail(
          RouteStatus.noRoute,
          found.unboundHere.isEmpty
              ? l10n.noTransition(destination)
              : l10n.unboundTransitions(destination, found.unboundHere),
        );
      }
      if (options.length > 1) {
        return _RouteOutcome(
          RouteStatus.chooseTransition,
          buildTransitionPrompt(destination, options),
          options: options,
        );
      }
    }
    // Tek seçenek varsa o kullanılır.
    final option = chosen ?? options.single;

    final panel = !continuing || stepPanelOpen.value;
    if (option.here.id == start.id) {
      return _transitionOutcome(
        start: start,
        destination: destination,
        option: option,
        panel: panel,
        fresh: !continuing,
      );
    }

    final route = option.route;
    // Yolculuğun başında iki kattaki toplam yürüyüş bir kez söylenir.
    final trip = option.tripMeters;
    final tripDistance = continuing || trip == null
        ? null
        : formatDistance(trip, _stepLength);
    String summary(String legDistance) => continuing
        ? l10n.continuingVia(destination, option)
        : transitionRouteSummary(
            destination,
            option,
            legDistance,
            tripDistance: tripDistance,
          );
    // Adım ekranında varış ipucu gerekmez: sıradaki adım kat değiştirme
    // talimatıdır. Sesli kullanımda "tamam" beklenir.
    final arrivalHint = panel ? '' : l10n.transitionWalkHint;
    return _walkOutcome(
      route: route,
      start: start,
      legTarget: option.here,
      nodesById: nodesById,
      guidedSummary: summary,
      guidedArrivalHint: arrivalHint,
      plainSummary: summary(
        formatDistance(route.totalDistanceMeters, _stepLength),
      ),
      plainArrivalHint: arrivalHint.isEmpty ? null : arrivalHint,
      transitionGroup: option.group,
      transition: option,
      fresh: !continuing,
      // Seçimden sonra tanıtım okunmaz (soru mesafeleri söyledi); tek
      // seçenekte kat değişimi burada tanıtılır. Önce gidilecek noktaya
      // mesafe söylenmez; 1. adım zaten oraya götürür.
      spokenSummary: tripDistance == null
          ? null
          : afterChoice
          ? ''
          : transitionTripIntro(destination, option, tripDistance),
    );
  }

  /// Asansörün/merdivenin önündeyken: yalnızca kat değiştirme adımları
  /// ([transitionSteps]); son adımda "Sonraki adım" kat değiştirir.
  _RouteOutcome _transitionOutcome({
    required NavigationNode start,
    required NavigationNode destination,
    required TransitionOption option,
    required bool panel,
    required bool fresh,
  }) {
    final steps = transitionSteps(option);
    final first = stepSpeech(
      steps,
      0,
      panel: panel,
      finalPrompt: l10n.transitionDonePrompt(option, panel: panel),
    );
    return _RouteOutcome(
      RouteStatus.found,
      [
        for (final (i, l) in steps.indexed)
          steps.length == 1 ? l : '${i + 1}. $l',
      ],
      spoken: [
        if (fresh) ...[
          ?_panelIntro,
          if (steps.length > 1) l10n.stepCount(steps.length),
        ],
        first.text,
      ].join(' '),
      nodeIds: {start.id!, option.there.id!},
      meters: option.tripMeters,
      legTarget: destination,
      nextStep: steps.first,
      steps: steps,
      stepMeters: [for (final _ in steps) 0.0],
      waitsOk: first.waitsOk,
      transitionGroup: option.group,
      transition: option,
      fresh: fresh,
    );
  }

  /// Rota sonucunu yayımlar. Asansör/merdiven seçimi bir soru olduğu için
  /// sorulduktan sonra mikrofon kendiliğinden açılır.
  Future<void> _publishOutcome(
    int request,
    _RouteOutcome outcome, {
    String? header,
  }) async {
    final navigating = outcome.status == RouteStatus.found;
    final opensPanel = outcome.fresh && navigating;
    final lines = [?header, ...outcome.lines];
    final spoken = [?header, outcome.spokenText].join(' ');
    if (request == _routeRequest && navigating) {
      if (outcome.steps.isNotEmpty) {
        _stepIndex = 0;
        _showStep(0);
      }
      if (opensPanel) {
        stepPanelOpen.value = true;
        _panelIntroduced = true;
      }
    } else if (request == _routeRequest) {
      stepPanelOpen.value = false;
    }
    // Adım ekranı açıksa adım sonrası mikrofon açılmaz; seçim sorusu ise
    // her zaman cevap bekler.
    if (outcome.status == RouteStatus.chooseTransition ||
        (outcome.waitsOk && !_stepsByButton)) {
      if (request != _routeRequest) return;
      routeStatus.value = outcome.status;
      routeLines.assignAll(lines);
      _lastPublished = spoken;
      await _askAndListen(request, spoken);
      return;
    }
    await _publish(request, outcome.status, lines, spoken: spoken);
  }

  /// Sonucu yalnızca hâlâ en güncel istekse yazar; önce STT'yi kapatır,
  /// sonra [spoken] (verilmediyse satırların tamamı) bir kez seslendirilir.
  Future<void> _publish(
    int request,
    RouteStatus status,
    List<String> lines, {
    String? spoken,
  }) async {
    if (request != _routeRequest) return;
    routeStatus.value = status;
    routeLines.assignAll(lines);
    // Yolculuk bitti ya da başka bir sonuç (varış, bulunamadı...): adım
    // ekranı kapanır, sonuç ana ekranda okunur.
    if (status != RouteStatus.found) {
      stepPanelOpen.value = false;
    }
    final text = spoken ?? lines.join(' ');
    _lastAnnouncement = text;
    _lastPublished = text;

    // Mikrofon kapatılamasa da metin okunmaya çalışılır.
    await _stopListening(always: true);
    if (request != _routeRequest) return;
    unawaited(_speak(text));
  }

  /// Mikrofonu kapatıp [text]'i seslendirir (ekrandaki rotayı değiştirmez).
  Future<void> _say(String text) async {
    _lastAnnouncement = text;
    await _stopListening(always: true);
    unawaited(_speak(text));
  }

  /// Seslendirir ve ses gerçekten bitene kadar bekler (sonra mikrofon
  /// açılacaksa; bkz. [TtsService.speakAndWait]).
  Future<void> _speakAndWait(String text) async {
    try {
      await _tts.speakAndWait(text);
    } catch (_) {
      // TTS çalışmasa da akış sürer.
    }
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.speak(text);
    } catch (_) {
      // Metin ekranda kalır; TTS hatası rota durumunu bozmaz.
    }
  }

  NodeRepository _repository() =>
      NodeRepository(Get.find<DatabaseService>().db);

  SettingsRepository _settings() =>
      SettingsRepository(Get.find<DatabaseService>().db);

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _tagWorker?.dispose();
    _speechWorker?.dispose();
    _noSpeechWorker?.dispose();
    _awakeWorker?.dispose();
    if (_awake) unawaited(ScreenAwake.set(false));
    super.onClose();
  }
}

/// Ekrandaki numarası ("2. ") çıkarılmış talimat. Adımlar numarasız
/// okunur; numara yalnızca ekranda ("2. adım / 5").
String withoutNumber(String line) =>
    line.replaceFirst(RegExp(r'^\d+\.\s*'), '');

/// [steps] listesindeki [index]. adımın okunuşu. Son adım, verilirse
/// [finalPrompt] ile (kat değiştirme: "İnince sonraki adıma geçin.")
/// biter; kart noktasına ([cardStep]) varan adım "Oradaki kartı okutun."
/// ile biter ve "tamam" beklemez ([waitsOk]). Adım ekranı kapalıyken
/// ([panel] `false`) ilk adımda "tamam" ipucu verilir.
@visibleForTesting
({String text, bool waitsOk}) stepSpeech(
  List<String> steps,
  int index, {
  int? cardStep,
  bool panel = false,
  String? finalPrompt,
}) {
  if (steps.length == 1) {
    final tail = finalPrompt ?? (panel ? null : l10n.repeatHint);
    return (
      text: [withoutNumber(steps.single), ?tail].join(' '),
      waitsOk: finalPrompt != null,
    );
  }
  final last = index == steps.length - 1;
  final atCard = index == cardStep && !last;
  return (
    text: [
      withoutNumber(steps[index]),
      if (last) ...[
        ?finalPrompt,
      ] else if (atCard)
        l10n.continueHint
      else if (index == 0 && !panel)
        l10n.stepByStepHint,
    ].join(' '),
    waitsOk: (!last && !atCard) || (last && finalPrompt != null),
  );
}

/// En fazla bu kadar adımlık (3 m) talimat kısa sayılır ve sonraki
/// talimatla tek adımda birleşir.
const shortStepMaxSteps = 5;

/// [meters] metrelik talimat kısa mı? Söylenen "yaklaşık N adım" ile aynı
/// yuvarlama ([approxSteps]) kullanılır; kullanıcının duyduğu sayı ≤ 5 ise
/// kısadır.
@visibleForTesting
bool isShortStep(
  double meters,
  double stepLength, [
  int maxShortSteps = shortStepMaxSteps,
]) =>
    maxShortSteps > 0 &&
    stepLength > 0 &&
    approxSteps(meters, stepLength) <= maxShortSteps;

/// [start] talimatıyla aynı adımda birleşecek son talimatın sırası. Kısa
/// talimatlar sonrakine eklenir; kart noktasına varan talimat ([cardStep])
/// ve son talimat birleşmeyi bitirir. Mesafesi bilinmeyen talimat kısa
/// sayılmaz. [standalone] talimatlar (asansöre/merdivene varış, kat
/// değiştirme adımları) hiçbir talimatla birleşmez.
@visibleForTesting
int stepGroupEnd(
  int count,
  int start, {
  int? cardStep,
  List<double> meters = const [],
  double stepLength = HomeController.defaultStepLength,
  int maxShortSteps = shortStepMaxSteps,
  Set<int> standalone = const {},
}) {
  var end = start;
  while (end < count - 1 &&
      end != cardStep &&
      !standalone.contains(end) &&
      !standalone.contains(end + 1) &&
      end < meters.length &&
      isShortStep(meters[end], stepLength, maxShortSteps)) {
    end++;
  }
  return end;
}

/// Kısa talimatları ([isShortStep]) sonraki talimatla tek adımda
/// birleştirir: adım ekranında bir "Sonraki" basışı her zaman bir adımdır
/// ve adım sayısı birleşik adımları sayar. Gruplar [stepGroupEnd] ile
/// bulunur; [cardStep] ve [standalone] yeni sıralara çevrilir.
@visibleForTesting
({List<String> lines, List<double> meters, int? cardStep, Set<int> standalone})
mergeShortSteps(
  List<String> lines, {
  List<double> meters = const [],
  int? cardStep,
  Set<int> standalone = const {},
  double stepLength = HomeController.defaultStepLength,
  int maxShortSteps = shortStepMaxSteps,
}) {
  final outLines = <String>[];
  final outMeters = <double>[];
  final outStandalone = <int>{};
  int? outCard;
  var start = 0;
  while (start < lines.length) {
    final end = stepGroupEnd(
      lines.length,
      start,
      cardStep: cardStep,
      meters: meters,
      stepLength: stepLength,
      maxShortSteps: maxShortSteps,
      standalone: standalone,
    );
    final group = outLines.length;
    outLines.add(
      [for (var i = start; i <= end; i++) withoutNumber(lines[i])].join(' '),
    );
    var sum = 0.0;
    for (var i = start; i <= end && i < meters.length; i++) {
      sum += meters[i];
    }
    outMeters.add(sum);
    if (cardStep != null && cardStep >= start && cardStep <= end) {
      outCard = group;
    }
    if (standalone.any((i) => i >= start && i <= end)) outStandalone.add(group);
    start = end + 1;
  }
  return (
    lines: outLines,
    meters: outMeters,
    cardStep: outCard,
    standalone: outStandalone,
  );
}
