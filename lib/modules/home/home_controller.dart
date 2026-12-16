import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/routing/voice_commands.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/haptics.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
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

  /// Rota bulundu; tarif ekranda ve seslendirildi.
  found,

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

/// Uygulamanın ekranda gösterilen ve seslendirilen Türkçe mesajları.
abstract class RouteMessages {
  static const needsLocation =
      'Önce bulunduğunuz yerdeki NFC etiketini okutun. '
      'Başlangıç konumu olmadan rota hesaplanamaz.';
  static const emptyDestination =
      'Hedef anlaşılamadı. Gitmek istediğiniz yeri tekrar söyleyin.';
  static const noRoute = 'Bu konumdan hedefe rota bulunamadı.';
  static const databaseError =
      'Rota verisi veritabanından okunamadı. Lütfen tekrar deneyin.';
  static const error = 'Rota hesaplanırken beklenmeyen bir hata oluştu.';
  static const repeatHint = 'Yolu tekrar duymak için "Tekrar et" deyin.';
  static const repeatHintMulti =
      'Yolu tekrar duymak için "Tekrar et", tamamını duymak için '
      '"Tüm yolu söyle" deyin.';
  static const continueHint = 'Oradaki kartı okutunca devam edeceğim.';
  static const unknownTag =
      'Bu etiket kayıtlı değil. Lütfen başka bir etiket okutun.';
  static const nothingToRepeat =
      'Tekrar edilecek bir şey yok. Önce gitmek istediğiniz yeri söyleyin.';
  static const noActiveRoute = 'Şu anda etkin bir rota yok.';
  static const onRoute = 'Doğru yoldasınız.';
  static const listening = 'Dinliyorum.';
  static const offRoute = 'Rotadan çıktınız. Yeni rota hesaplandı.';
  static const declined = 'Tamam. Gitmek istediğiniz yeri tekrar söyleyin.';
  static const whereUnknown =
      'Konumunuz henüz bilinmiyor. En yakın NFC kartını okutun.';
  static const noPlaces = 'Henüz kayıtlı yer yok.';
  static const nfcOff =
      "Telefonunuzun NFC özelliği kapalı. Konum bulmak için Ayarlar'dan "
      "NFC'yi açın.";
  static const nfcMissing = 'Bu telefonda NFC yok. Konum kartları okunamaz.';
  static const nfcOn = 'NFC açıldı. Konum kartlarını okutabilirsiniz.';
  static const stepAsk =
      'Adım uzunluğunu santim olarak söyleyin. Örneğin: adımım 65 santim.';

  static String notFound(String spoken) =>
      '"${spoken.trim()}" adında kayıtlı bir hedef bulunamadı.';
  static String ambiguous(String spoken, List<String> names) {
    final unique = names.map(spokenPlaceName).toSet();
    if (unique.length == 1) {
      return '"${spoken.trim()}" adıyla ${names.length} kayıtlı yer var. '
          'Hedef belirsiz olduğu için rota başlatılmadı.';
    }
    return '"${spoken.trim()}" için birden fazla yer bulundu: '
        '${unique.join(', ')}. Lütfen tam adını söyleyin.';
  }

  static String confirm(String name) =>
      'Hedef: ${spokenPlaceName(name)}. Doğru mu? Evet veya hayır deyin.';
  static String alreadyThere(String name) =>
      'Zaten hedeftesiniz: ${spokenPlaceName(name)}.';
  static String arrived(String name, [DoorSide? door]) =>
      'Hedefe ulaştınız: ${spokenPlaceName(name)}'
      '${door == null ? '' : ', ${door.phrase}'}.';
  static String location(String name) => 'Konumunuz: ${spokenPlaceName(name)}.';
  static String places(List<String> names) =>
      'Kayıtlı yerler: ${names.map(spokenPlaceName).join(', ')}.';
  static String remaining(String name, String distance) =>
      'Hedef: ${spokenPlaceName(name)}. Kalan yol $distance.';
  static String stepSaved(double meters) =>
      'Adım uzunluğu ${(meters * 100).round()} santim olarak kaydedildi.';

  /// Uyarı notunu cümle olarak ekler ("Dikkat: merdiven başı.").
  static String withNote(String text, String? note) {
    if (note == null || note.trim().isEmpty) return text;
    final n = note.trim();
    return '$text ${RegExp(r'[.!?]$').hasMatch(n) ? n : '$n.'}';
  }
}

/// Bir rota hesaplamasının sonucu. [lines] ekranda gösterilir (tüm
/// adımlar), [spoken] seslendirilir (yalnızca sıradaki adım).
typedef _RouteOutcome = ({
  RouteStatus status,
  List<String> lines,
  String spoken,
  Set<int> nodeIds,
  DoorSide? door,
  double? meters,
  String? nextStep,
});

class HomeController extends GetxController with WidgetsBindingObserver {
  final SttService _stt = Get.find<SttService>();
  final TtsService _tts = Get.find<TtsService>();
  final NfcService _nfc = Get.find<NfcService>();

  /// TalkBack açık mı? Açıksa mikrofon, TalkBack'in sesi bitsin diye kısa
  /// bir süre geç açılır. Testlerde değiştirilir.
  @visibleForTesting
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

  /// Kısmi eşleşen ve onay bekleyen hedef.
  NavigationNode? _pendingConfirm;

  /// Son söylenen herhangi bir şey (konum, komut cevabı...).
  String _lastAnnouncement = '';

  /// Ekrandaki rota kartının son anonsu (rota, varış, bulunamadı...).
  /// "Tekrar et" bunu tercih eder: "Daha yavaş konuşuyorum" gibi kısa
  /// komut cevapları yolun yerine geçmesin.
  String _lastPublished = '';

  Worker? _tagWorker;
  Worker? _speechWorker;

  /// Her yeni istekte ve etiket okunuşunda artar; geç biten eski bir işlem
  /// bu sayı değiştiyse sonucunu yazmaz.
  int _routeRequest = 0;
  int _lastSttSession = 0;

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

    // Görme engelli kullanıcı "NFC taramasını başlat" düğmesini aramak
    // zorunda kalmasın: tarama uygulama açılınca başlar. NFC kapalıysa
    // veya yoksa bu sesle söylenir.
    final state = _nfc.state.value;
    if (state == NfcState.enabled) {
      unawaited(_nfc.startSession());
    } else {
      unawaited(_say(_nfcMessage(state)));
    }
    unawaited(_loadSettings());
  }

  String _nfcMessage(NfcState state) => switch (state) {
    NfcState.enabled => RouteMessages.nfcOn,
    NfcState.disabled => RouteMessages.nfcOff,
    NfcState.unsupported => RouteMessages.nfcMissing,
  };

  Future<void> _loadSettings() async {
    try {
      final settings = _settings();
      final rate = await settings.getDouble(SettingKeys.speechRate);
      if (rate != null) await _tts.setRate(rate);
      _stepLength =
          await settings.getDouble(SettingKeys.stepLength) ?? _stepLength;
    } catch (_) {
      // Ayarlar okunamazsa varsayılanlar kullanılır.
    }
  }

  /// Mikrofonu açar/kapatır. Açarken önce "Dinliyorum." söylenir ve
  /// bitmesi beklenir (kendi sesimiz tanınmasın), ardından titreşimle
  /// konuşma zamanı bildirilir.
  Future<void> toggleListening() async {
    await _tts.stop();
    if (!_stt.isListening.value && _stt.isAvaliable.value) {
      await _speakAndWait(RouteMessages.listening);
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
    try {
      await _stt.stopListening();
    } catch (_) {}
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
    final request = ++_routeRequest;
    _pendingConfirm = null;
    locationStatus.value = LocationStatus.checking;
    currentNode.value = null;

    final NavigationNode? node;
    try {
      node = await _repository().findByNfcId(uid);
    } catch (_) {
      if (readNo != _nfc.tagReadCount.value) return;
      locationStatus.value = LocationStatus.error;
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
      debugPrint(
        node == null
            ? '[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: $uid'
            : '[NFC] Etiket UID: $uid → ${node.name} '
                  '(node_id: ${node.id})',
      );
    }

    unawaited(
      Haptics.play(node == null ? HapticCue.tagUnknown : HapticCue.tagKnown),
    );
    if (node == null) {
      await _say(RouteMessages.unknownTag);
      return;
    }
    final location = RouteMessages.withNote(
      RouteMessages.location(node.name),
      node.note,
    );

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
        RouteMessages.withNote(
          RouteMessages.arrived(node.name, door),
          node.note,
        ),
      ]);
      return;
    }

    final onRoute = _routeNodeIds.contains(node.id);
    routeStatus.value = RouteStatus.processing;
    routeLines.clear();
    final outcome = await _computeRoute(node.id!, target);
    if (request != _routeRequest) return;
    if (outcome.status == RouteStatus.found) _applyRoute(target, outcome);
    final header = outcome.status == RouteStatus.found
        ? '$location ${onRoute ? RouteMessages.onRoute : RouteMessages.offRoute}'
        : location;
    await _publish(request, outcome.status, [
      header,
      ...outcome.lines,
    ], spoken: '$header ${outcome.spoken}');
  }

  void _onFinalSpeech(SttFinalResult? result) {
    // Aynı oturumun sonucu ikinci kez gelirse ikinci anons başlamaz.
    if (result == null || result.sessionId <= _lastSttSession) return;
    _lastSttSession = result.sessionId;
    if (kDebugMode) {
      // Saha denemesi için: eşleştirmeye giden metnin birebir hâli.
      debugPrint('[STT] Duyulan: "${result.text}"');
    }
    unawaited(handleSpeech(result.text));
  }

  /// Nihai STT metnini işler: önce bekleyen onay sorusu (evet/hayır), sonra
  /// sesli komutlar, en son hedef olarak.
  @visibleForTesting
  Future<void> handleSpeech(String text) async {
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
          routeLines.assignAll([RouteMessages.declined]);
          await _askAndListen(request, RouteMessages.declined);
          return;
        case null:
          break; // Yeni bir istek olarak işlenir.
      }
    }

    switch (parseVoiceCommand(text)) {
      case RepeatCommand():
        await _repeatUnlessPlaceNamed(text);
      case WhereAmICommand():
        await _whereAmI();
      case RemainingCommand():
        await _remaining();
      case ListPlacesCommand():
        await _listPlaces();
      case FullRouteCommand():
        await _fullRoute();
      case SpeechRateCommand(:final change):
        await _changeRate(change, thenRepeat: isRepeatCommand(text));
      case StepLengthCommand(:final meters):
        await _setStepLength(meters);
      case null:
        await requestRouteTo(text);
    }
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

  /// "Tekrar et": rota kartında bir sonuç varsa onun anonsunu, yoksa son
  /// söyleneni yeniden seslendirir.
  Future<void> repeatRoute() async {
    final text = routeLines.isNotEmpty ? _lastPublished : _lastAnnouncement;
    if (text.isEmpty || routeStatus.value == RouteStatus.processing) {
      await _say(RouteMessages.nothingToRepeat);
      return;
    }
    await _say(text);
  }

  Future<void> _whereAmI() async {
    final node = currentNode.value;
    if (node == null || locationStatus.value != LocationStatus.verified) {
      await _say(RouteMessages.whereUnknown);
      return;
    }
    var text = RouteMessages.withNote(
      RouteMessages.location(node.name),
      node.note,
    );
    final target = destination.value;
    if (target != null && _nextStep != null) {
      text += ' Hedef: ${spokenPlaceName(target.name)}. $_nextStep';
    }
    await _say(text);
  }

  Future<void> _remaining() async {
    final target = destination.value;
    final meters = _remainingMeters;
    if (target == null || meters == null) {
      await _say(RouteMessages.noActiveRoute);
      return;
    }
    await _say(
      RouteMessages.remaining(target.name, formatDistance(meters, _stepLength)),
    );
  }

  Future<void> _listPlaces() async {
    try {
      final nodes = await _repository().findAll();
      await _say(
        nodes.isEmpty
            ? RouteMessages.noPlaces
            : RouteMessages.places([for (final n in nodes) n.name]),
      );
    } catch (_) {
      await _say(RouteMessages.databaseError);
    }
  }

  Future<void> _fullRoute() async {
    if (routeStatus.value != RouteStatus.found || routeLines.isEmpty) {
      await _say(RouteMessages.noActiveRoute);
      return;
    }
    await _say(routeLines.join(' '));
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
      0 => 'Normal hızda konuşuyorum.',
      _ when now == before =>
        change < 0 ? 'En yavaş hızdayım.' : 'En hızlı hızdayım.',
      < 0 => 'Daha yavaş konuşuyorum.',
      _ => 'Daha hızlı konuşuyorum.',
    });
  }

  Future<void> _setStepLength(double? meters) async {
    if (meters == null) {
      await _say(RouteMessages.stepAsk);
      return;
    }
    _stepLength = meters;
    try {
      await _settings().setDouble(SettingKeys.stepLength, meters);
    } catch (_) {}
    await _say(RouteMessages.stepSaved(meters));
  }

  /// Doğrulanmış NFC başlangıcından [destinationText] ile söylenen yere
  /// rota hesaplar. Ad kısmi eşleştiyse önce "Hedef: X. Doğru mu?" diye
  /// sorar ve cevabı dinler.
  ///
  /// Sesli hedefin tek giriş noktasıdır; ileride manuel hedef seçimi de
  /// aynı fonksiyonu çağırmalıdır.
  Future<void> requestRouteTo(String destinationText) async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    routeLines.clear();
    _clearNavigation();

    final startId = currentNode.value?.id;
    if (locationStatus.value != LocationStatus.verified || startId == null) {
      await _publish(request, RouteStatus.needsLocation, const [
        RouteMessages.needsLocation,
      ]);
      return;
    }

    routeStatus.value = RouteStatus.processing;
    final List<NavigationNode> nodes;
    try {
      nodes = await _repository().findAll();
    } on DatabaseException {
      await _publish(request, RouteStatus.databaseError, const [
        RouteMessages.databaseError,
      ]);
      return;
    } catch (_) {
      await _publish(request, RouteStatus.error, const [RouteMessages.error]);
      return;
    }
    if (request != _routeRequest) return;

    switch (matchDestination(destinationText, nodes)) {
      case DestinationEmpty():
        await _publish(request, RouteStatus.emptyDestination, const [
          RouteMessages.emptyDestination,
        ]);
      case DestinationNotFound():
        await _publish(request, RouteStatus.notFound, [
          RouteMessages.notFound(destinationText),
        ]);
      case DestinationAmbiguous(:final candidates):
        await _publish(request, RouteStatus.ambiguous, [
          RouteMessages.ambiguous(destinationText, [
            for (final c in candidates) c.name,
          ]),
        ]);
      case DestinationFound(:final node) when node.id == startId:
        await _publish(request, RouteStatus.alreadyThere, [
          RouteMessages.alreadyThere(node.name),
        ]);
      case DestinationFound(:final node, exact: false):
        // Yanlış duyma olabilir ("toplantımız" → Toplantı Odası 1).
        _pendingConfirm = node;
        final question = RouteMessages.confirm(node.name);
        routeStatus.value = RouteStatus.confirming;
        routeLines.assignAll([question]);
        await _askAndListen(request, question);
      case DestinationFound(:final node):
        await _routeTo(node, request: request);
    }
  }

  /// Bilinen hedefe ([target]) bulunulan konumdan rota hesaplar ve
  /// seslendirir.
  Future<void> _routeTo(NavigationNode target, {int? request}) async {
    final req = request ?? ++_routeRequest;
    final startId = currentNode.value?.id;
    if (locationStatus.value != LocationStatus.verified || startId == null) {
      await _publish(req, RouteStatus.needsLocation, const [
        RouteMessages.needsLocation,
      ]);
      return;
    }
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(startId, target);
    if (req != _routeRequest) return;
    if (outcome.status == RouteStatus.found) _applyRoute(target, outcome);
    await _publish(req, outcome.status, outcome.lines, spoken: outcome.spoken);
  }

  void _applyRoute(NavigationNode target, _RouteOutcome outcome) {
    destination.value = target;
    _routeNodeIds = outcome.nodeIds;
    _arrivalDoor = outcome.door;
    _remainingMeters = outcome.meters;
    _nextStep = outcome.nextStep;
  }

  void _clearNavigation() {
    destination.value = null;
    _routeNodeIds = const {};
    _arrivalDoor = null;
    _remainingMeters = null;
    _nextStep = null;
  }

  /// [startId]'den [target]'a rota hesaplar.
  Future<_RouteOutcome> _computeRoute(
    int startId,
    NavigationNode target,
  ) async {
    _RouteOutcome fail(RouteStatus status, String line) => (
      status: status,
      lines: [line],
      spoken: line,
      nodeIds: const {},
      door: null,
      meters: null,
      nextStep: null,
    );

    if (target.id == startId) {
      return fail(
        RouteStatus.alreadyThere,
        RouteMessages.alreadyThere(target.name),
      );
    }
    try {
      final repo = _repository();
      final nodes = await repo.findAll();
      final connections = await repo.findAllConnections();
      final planner = RoutePlanner(
        nodeIds: [for (final n in nodes) n.id!],
        connections: connections,
      );
      final route = planner.findRoute(startId, target.id!);
      if (route == null || route.isEmpty) {
        return fail(RouteStatus.noRoute, RouteMessages.noRoute);
      }
      final steps = buildRouteInstructions(
        route: route,
        nodesById: {for (final n in nodes) n.id!: n},
        destination: target,
        stepLengthMeters: _stepLength,
      );
      final multi = route.connections.length > 1;
      final hint = multi
          ? RouteMessages.repeatHintMulti
          : RouteMessages.repeatHint;
      // Ekranda tüm adımlar; seste yalnızca özet + sıradaki adım. Sonraki
      // adım o noktadaki kart okutulunca söylenir.
      return (
        status: RouteStatus.found,
        lines: [...steps, hint],
        spoken: [
          steps[0],
          steps[1],
          if (multi) RouteMessages.continueHint,
          hint,
        ].join(' '),
        nodeIds: {
          startId,
          for (final c in route.connections) c.destinationNodeId,
        },
        door: route.connections.last.doorSide,
        meters: route.totalDistanceMeters,
        nextStep: steps[1],
      );
    } on DatabaseException {
      return fail(RouteStatus.databaseError, RouteMessages.databaseError);
    } catch (_) {
      // Eksik servis kaydı, tutarsız graf verisi (ArgumentError) vb.
      return fail(RouteStatus.error, RouteMessages.error);
    }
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
    final text = spoken ?? lines.join(' ');
    _lastAnnouncement = text;
    _lastPublished = text;

    try {
      await _stt.stopListening();
    } catch (_) {
      // Mikrofon kapatılamasa da metin okunmaya çalışılır.
    }
    if (request != _routeRequest) return;
    unawaited(_speak(text));
  }

  /// Mikrofonu kapatıp [text]'i seslendirir (ekrandaki rotayı değiştirmez).
  Future<void> _say(String text) async {
    _lastAnnouncement = text;
    try {
      await _stt.stopListening();
    } catch (_) {}
    unawaited(_speak(text));
  }

  /// Seslendirir ve bitmesini bekler (sonra mikrofon açılacaksa).
  Future<void> _speakAndWait(String text) async {
    try {
      await _tts.speak(text).timeout(const Duration(seconds: 8));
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
    super.onClose();
  }
}
