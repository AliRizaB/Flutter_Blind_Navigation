import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';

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
  /// rota seçilen asansör/merdiven etiketine kadardır.
  found,

  /// Hedef başka katta; asansör/merdiven seçimi bekleniyor.
  chooseTransition,

  /// Geçiş etiketi okundu; kat değiştirme talimatı verildi, diğer kattaki
  /// bir etiket bekleniyor.
  changeFloor,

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
  static const stepByStepHint = 'Hazır olunca "tamam" deyin.';
  static const notHeardRetry = 'Sizi duyamadım. Lütfen tekrar söyleyin.';
  static const notHeard =
      'Sizi duyamadım. Tekrar denemek için mikrofona dokunun.';
  static const notHeardStep =
      'Sizi duyamadım. Hazır olunca mikrofona dokunup "tamam" deyin.';
  static const lastStep = 'Bu son adım.';
  static const noMoreSteps =
      'Başka adım yok. Son adımı tekrar duymak için "tekrar et" deyin.';
  static const firstStepAlready = 'İlk adımdasınız.';

  /// Adım ekranı açılınca (yolculuğun başında) bir kez okunur.
  static const stepPanelIntro =
      'Adım ekranı açıldı. Ekranın sağ yarısı "Sonraki adım", sol yarısı '
      '"Önceki adım" düğmesidir; en üstte "Kapat" düğmesi var.';

  /// Kartsız merdivene varan yürüyüş adımının sonu: merdiven talimatı ayrı
  /// bir adımdır ve "tamam" denince okunur.
  static const stairsWalkHint =
      'Merdivenin başına gelince "tamam" deyin; merdiven talimatını '
      'okuyacağım.';

  /// Adım ekranı açıkken [stairsWalkHint] yerine: onay istenmez.
  static const stairsWalkHintPanel = 'Sonraki adımda merdiven talimatı var.';

  static const cancelled =
      'Rota iptal edildi. Gitmek istediğiniz yeri söyleyin.';
  static const stepPanelClosed =
      'Adım ekranı kapandı. Sesli komutlar çalışmaya devam ediyor.';

  /// "Kayboldum": kart bulup okutma ricası (her cevabın sonunda).
  static const lostSearch =
      'Durun ve yakındaki duvarlarda, kapı kenarlarında bir kart arayın. '
      'Kartı okutunca rota oradan yeniden hesaplanır.';
  static const lostUnknown = 'Konumunuz henüz bilinmiyor. $lostSearch';
  static String lostLast(String name, {required bool estimated}) => estimated
      ? 'Tahmini konumunuz: ${shortPlaceName(name)}; kartla doğrulanmadı.'
      : 'Son okunan kart: ${shortPlaceName(name)}.';
  static String lostNearest(List<(String, String)> places) =>
      'Oradan en yakın kartlı noktalar: '
      '${places.map((p) => '${shortPlaceName(p.$1)}, yaklaşık ${p.$2}').join('; ')}.';

  /// Hedef listesi açılınca (TalkBack kapalıyken) okunur.
  static String pickerIntro(int count) =>
      'Hedef seçme listesi açıldı, $count yer var. Bir yere dokununca adı '
      'okunur; seçmek için aynı yere yeniden dokunun. Geri dönmek için sol '
      'üstteki Geri düğmesine dokunun.';
  static String pickerPreview(String name, int? floor) =>
      '${shortPlaceName(name)}'
      '${floor == null ? '' : ', ${floorName(floor)}'}. Seçmek için yeniden '
      'dokunun.';

  /// Asansörle kat değişiminde "sonraki" denirse: kart bekleniyor.
  static const waitCard = 'Diğer kattaki kartı okutunca devam edeceğim.';

  /// Yolculuk sürerken (kart okundu, kat değişti) özet satırı; toplam
  /// mesafe yalnızca başta söylenir.
  static String continuing(NavigationNode target) =>
      'Hedef: ${shortPlaceName(target.name)}. Rota devam ediyor.';
  static String continuingVia(
    NavigationNode target,
    TransitionOption option,
  ) =>
      '${shortPlaceName(target.name)} ${floorName(target.floor!)}ta. Rota '
      'devam ediyor; önce ${option.here.name} noktasına gidin.';
  static String stepCount(int n) => 'Toplam $n adım.';
  static const stepAsk =
      'Adım uzunluğunu santim olarak söyleyin. Örneğin: adımım 65 santim.';

  static String notFound(String spoken) =>
      '"${spoken.trim()}" adında kayıtlı bir hedef bulunamadı.';
  static String ambiguous(
    String spoken,
    List<String> names, [
    String Function(String) nameOf = spokenPlaceName,
  ]) {
    final unique = names.map(nameOf).toSet();
    if (unique.length == 1) {
      return '"${spoken.trim()}" adıyla ${names.length} kayıtlı yer var. '
          'Hedef belirsiz olduğu için rota başlatılmadı.';
    }
    return '"${spoken.trim()}" için birden fazla yer bulundu: '
        '${unique.join(', ')}. Lütfen tam adını söyleyin.';
  }

  /// Belirsizlikte okunan hâli: uzun oda adları kısaltılır (oda kodu ve
  /// kişilerin adı, unvansız: "P104: Oğuzhan Arı ve Burak Arslan").
  static String ambiguousSpoken(String spoken, List<String> names) {
    final unique = names.map(shortPlaceName).toSet();
    // Kısalan ad yoksa (oda kodu + kişi adı biçiminde değilse) ya da kısa
    // adlar çakışıyorsa eski cümle, unvansız adlarla okunur.
    String untitled(String n) => spokenPlaceName(withoutTitles(n));
    final shortened = names.any((n) => shortPlaceName(n) != untitled(n));
    if (!shortened || unique.length != names.toSet().length) {
      return ambiguous(spoken, names, untitled);
    }
    return '"${spoken.trim()}" için ${unique.length} yer bulundu: '
        '${unique.join('; ')}. Oda kodunu ya da kişinin adını söyleyin.';
  }

  static String noTransition(NavigationNode destination) =>
      '${shortPlaceName(destination.name)} '
      '${floorName(destination.floor!)}ta, ancak kat değiştirmek için '
      'kullanılabilir asansör veya merdiven bulunamadı.';
  static String unboundTransitions(
    NavigationNode destination,
    List<NavigationNode> unbound,
  ) =>
      '${shortPlaceName(destination.name)} ${floorName(destination.floor!)}ta. '
      'Kat değiştirmek için ${unbound.map((n) => n.name).join(' ve ')} '
      'etiketi henüz eşleştirilmediği için rota başlatılamadı.';
  static String remainingVia(String name, String via, String distance) =>
      'Hedef: ${shortPlaceName(name)}. $via noktasına kalan yol $distance; '
      'orada kat değiştireceksiniz.';

  /// Sesle söylenen hedefin onay sorusu: "104 numaralı odaya gitmek
  /// istiyorsunuz, değil mi? Evet veya hayır deyin."
  static String confirm(String name) =>
      '${destinationPhrase(name)} gitmek istiyorsunuz, değil mi? '
      'Evet veya hayır deyin.';
  static const placesError = 'Kayıtlı yerler veritabanından okunamadı.';
  static String alreadyThere(String name) =>
      'Zaten hedeftesiniz: ${shortPlaceName(name)}.';
  static String arrived(String name, [DoorSide? door]) =>
      'Hedefe ulaştınız: ${shortPlaceName(name)}'
      '${door == null ? '' : ', ${door.phrase}'}.';
  static String location(String name) => 'Konumunuz: ${shortPlaceName(name)}.';

  /// Kartsız merdiven talimatından sonra: kat değişince "tamam" beklenir.
  /// Adım ekranı açıkken ([panel]) "tamam" istenmez; ekrandaki "Sonraki
  /// adım" düğmesi kullanılır.
  static String stairsDonePrompt(
    TransitionOption option, {
    bool panel = false,
  }) => panel
      ? 'Merdiveni bitirip ${floorName(option.there.floor!)}a gelince '
            'sonraki adıma geçin.'
      : 'Merdiveni bitirip ${floorName(option.there.floor!)}a gelince '
            '"tamam" deyin.';

  /// Merdivenle kat değişti; konum kartla doğrulanmadı.
  static String stairsArrived(NavigationNode node) =>
      'Merdivenle ${floorName(node.floor!)}a geldiniz. Tahmini konumunuz: '
      '${shortPlaceName(node.name)}.';
  static String locationEstimated(String name) =>
      'Tahmini konumunuz: ${shortPlaceName(name)}. Kartla doğrulanmadı; '
      'yoldaki ilk kartı okutun.';
  static String places(List<String> names) =>
      'Kayıtlı yerler: ${names.map(shortPlaceName).join(', ')}.';
  static String remaining(String name, String distance) =>
      'Hedef: ${shortPlaceName(name)}. Kalan yol $distance.';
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
/// adımlar), [spoken] seslendirilir (bir sonraki etiketli noktaya kadarki
/// adımlar).
/// "104" → "104 numaralı odaya", "P104" → "P104 numaralı odaya", diğer
/// adlar → "Toplantı Odası 1 hedefine". Türkçe yönelme eki ada göre
/// değiştiği için oda dışındaki adlarda ek "hedef" sözcüğüne verilir.
/// Unvanlar okunmaz ([shortPlaceName]).
String destinationPhrase(String name) {
  final trimmed = name.trim();
  return _roomCode.hasMatch(trimmed)
      ? '$trimmed numaralı odaya'
      : '${shortPlaceName(trimmed)} hedefine';
}

final _roomCode = RegExp(r'^[A-Za-zÇĞİÖŞÜçğıöşü]?\s?\d+[A-Za-z]?$');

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

  /// Kat değiştirme talimatının verildiği etiket noktası.
  final int? floorChangeAt;

  /// Kartsız merdivenle kat değişimi: yürüyüşün sonunda (veya merdivendeyken)
  /// talimat okunur ve "tamam" beklenir; "tamam" denince konum hedef kattaki
  /// merdiven noktası sayılır.
  final TransitionOption? stairs;

  /// Kısa olsa da önceki/sonraki talimatla birleştirilmeyen talimatlar:
  /// asansöre/merdivene varan adım ve merdiven talimatı. Bunlarda her zaman
  /// onay (ya da kart) beklenir.
  final Set<int> standalone;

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
    this.floorChangeAt,
    this.stairs,
    this.standalone = const {},
    this.fresh = false,
  }) : spoken = spoken ?? '';

  factory _RouteOutcome.fail(RouteStatus status, String line) =>
      _RouteOutcome(status, [line], spoken: line);

  /// Bu sonuçta yolculuk sürer mi (hedef korunur)?
  bool get keepsDestination =>
      status == RouteStatus.found ||
      status == RouteStatus.chooseTransition ||
      status == RouteStatus.changeFloor;

  String get spokenText => spoken.isEmpty ? lines.join(' ') : spoken;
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

  /// Kat değiştirme talimatı en son hangi etiket noktasında verildi.
  int? _floorChangeAt;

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

  /// Geçerli rotanın adımları ve "adım adım" modunda en son okunan adımın
  /// sırası (`null`: mod kapalı). Yeni rota hesaplanınca mod kapanır.
  /// Kısa adımlar sonrakiyle birlikte okunduğundan son okuma
  /// [_stepGroupStart]..[_stepIndex] aralığıdır.
  List<String> _routeSteps = const [];
  List<double> _stepMeters = const [];
  int? _cardStep;
  int? _stepIndex;
  int _stepGroupStart = 0;

  /// Kısa talimat sınırı (adım). Uygulamada sabit [shortStepMaxSteps];
  /// pilot denemeleri için yalnızca geliştirici ekranından değişir ve
  /// kaydedilmez (yeniden açılışta 5'e döner). 0: birleştirme kapalı.
  int _shortStepLimit = shortStepMaxSteps;

  /// Yürünen veya başında durulan kartsız merdiven; "tamam" denince kat
  /// değişir ([_climbStairs]).
  TransitionOption? _pendingStairs;

  /// Birleştirilmeyen talimatlar (asansör/merdiven adımları).
  Set<int> _standalone = const {};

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

  /// Konum biliniyor mu (kartla doğrulanmış ya da merdivenle tahmini)?
  bool get hasLocation =>
      locationStatus.value == LocationStatus.verified ||
      locationStatus.value == LocationStatus.estimated;
  int get shortStepLimit => _shortStepLimit;
  set shortStepLimit(int value) =>
      _shortStepLimit = value.clamp(0, maxShortStepLimit);

  /// Geliştirici ekranında seçilebilecek en büyük sınır.
  static const maxShortStepLimit = 20;

  /// [index] talimatından başlayan okuma (kısa adımlar birleşik).
  ({String text, bool waitsOk, int end}) _stepAt(int index) => stepSpeech(
    _routeSteps,
    index,
    cardStep: _cardStep,
    meters: _stepMeters,
    stepLength: _stepLength,
    maxShortSteps: _shortStepLimit,
    standalone: _standalone,
    panel: stepPanelOpen.value,
    finalPrompt: _pendingStairs == null
        ? null
        : RouteMessages.stairsDonePrompt(
            _pendingStairs!,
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
      layout.value = HomeLayout.fromName(
        await settings.getString(SettingKeys.homeLayout),
      );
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
      await _say(RouteMessages.unknownTag);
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
        lead ??
        RouteMessages.withNote(
          RouteMessages.location(node.name),
          node.arrivalNote,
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
          node.arrivalNote,
        ),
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
    // Kat değiştirme talimatı noktayı zaten söyler ("... doğrulandı").
    final header = switch (outcome.status) {
      RouteStatus.changeFloor => null,
      RouteStatus.found when lead == null =>
        '$location ${onRoute ? RouteMessages.onRoute : RouteMessages.offRoute}',
      _ => location,
    };
    await _publishOutcome(request, outcome, header: header);
  }

  /// "Tamam": kartsız merdiven çıkıldı/inildi. Konum, hedef kattaki aynı
  /// merdivenin noktası sayılır ([LocationStatus.estimated]) ve rota oradan
  /// devam eder; sonra okunan ilk kart konumu düzeltir.
  Future<void> _climbStairs() async {
    final option = _pendingStairs;
    if (option == null) return;
    final request = ++_routeRequest;
    _pendingConfirm = null;
    _pendingStairs = null;
    final there = option.there;
    currentNode.value = there;
    locationStatus.value = LocationStatus.estimated;
    if (kDebugMode) {
      debugPrint('[KAT] Merdivenle kat değişti; tahmini konum: ${there.name}');
    }
    await _arriveAt(request, there, lead: RouteMessages.stairsArrived(there));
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
      case LostCommand():
        await _lost();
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

  /// "Tamam" / "Sonraki": sıradaki talimat. Merdiven talimatından sonra
  /// kat değişir; asansörle kat değişiminde kart beklendiği söylenir.
  Future<void> _next() async {
    if (_pendingStairs != null &&
        (_routeSteps.isEmpty ||
            (_stepIndex != null && _stepIndex! >= _routeSteps.length - 1))) {
      await _climbStairs();
      return;
    }
    if (routeStatus.value == RouteStatus.changeFloor) {
      await _say(RouteMessages.waitCard);
      return;
    }
    await _speakStep(_stepIndex == null ? 0 : _stepIndex! + 1);
  }

  /// "Önceki adım": bir önceki talimat grubu.
  Future<void> _previous() async {
    if (routeStatus.value == RouteStatus.changeFloor) {
      await repeatRoute();
      return;
    }
    await _speakStep(
      _stepIndex == null
          ? -1
          : _stepGroupStart == 0
          ? -1
          : previousStepGroupStart(
              _routeSteps.length,
              _stepGroupStart,
              cardStep: _cardStep,
              meters: _stepMeters,
              stepLength: _stepLength,
              maxShortSteps: _shortStepLimit,
              standalone: _standalone,
            ),
    );
  }

  /// Adım ekranındaki "Sonraki adım" düğmesi: "tamam" demekle aynıdır.
  /// Açık mikrofon önce kapatılır (düğmeye basmak cevaptır).
  Future<void> nextStep() async {
    _pendingConfirm = null;
    await _stopListening();
    await _next();
    unawaited(Haptics.play(_atLastStep ? HapticCue.stepLast : HapticCue.stepNext));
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
        _pendingStairs == null &&
        i != null &&
        _routeSteps.isNotEmpty &&
        i >= _routeSteps.length - 1;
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
      await _say(RouteMessages.lostUnknown);
      return;
    }
    final parts = <String>[
      RouteMessages.lostLast(
        node.name,
        estimated: locationStatus.value == LocationStatus.estimated,
      ),
    ];
    final target = destination.value;
    final step = _stepIndex;
    if (target != null &&
        routeStatus.value == RouteStatus.found &&
        step != null &&
        _stepGroupStart < _routeSteps.length) {
      parts.add(
        'Hedef: ${shortPlaceName(target.name)}. Bulunduğunuz adım: '
        '${stepSentence(_stepGroupStart, _routeSteps[_stepGroupStart])}',
      );
    }
    try {
      final nearest = await _nearestCards(node);
      if (nearest.isNotEmpty) parts.add(RouteMessages.lostNearest(nearest));
    } catch (_) {
      // Veritabanı okunamazsa yalnızca kart arama ricası söylenir.
    }
    parts.add(RouteMessages.lostSearch);
    await _say(parts.join(' '));
  }

  /// [from] noktasından yürüyerek en yakın (aynı kattaki) en fazla [count]
  /// kartlı nokta ve mesafesi.
  Future<List<(String, String)>> _nearestCards(
    NavigationNode from, {
    int count = 2,
  }) async {
    final repo = _repository();
    final nodes = await repo.findAll();
    final planner = RoutePlanner(
      nodeIds: [for (final n in nodes) n.id!],
      connections: await repo.findAllConnections(),
    );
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
    await _say(RouteMessages.stepPanelClosed);
  }

  /// Adım ekranını yeniden açar ve bulunulan talimatı okur.
  Future<void> openStepPanel() async {
    if (!hasActiveSteps) return;
    stepPanelOpen.value = true;
    await repeatRoute();
  }

  /// Adım ekranı açılabilir mi (yolculuk sürüyor mu)?
  bool get hasActiveSteps =>
      routeStatus.value == RouteStatus.found ||
      routeStatus.value == RouteStatus.changeFloor;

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
    await _publish(request, RouteStatus.cancelled, const [
      RouteMessages.cancelled,
    ]);
  }

  /// Sesle konuşmadan "Neredeyim?" (düğme).
  Future<void> whereAmI() async {
    await _stopListening();
    await _whereAmI();
  }

  /// Ana ekran düzenini değiştirir ve kaydeder (geliştirici ekranı).
  Future<void> setLayout(HomeLayout value) async {
    layout.value = value;
    try {
      await _settings().setString(SettingKeys.homeLayout, value.name);
    } catch (_) {}
  }

  Future<void> _stopListening() async {
    try {
      if (_stt.isListening.value) await _stt.stopListening();
    } catch (_) {}
  }

  /// Adım ekranının başlığını ve metnini [first]..[last] talimatlarından
  /// yazar.
  void _showSteps(int first, int last) {
    final steps = _routeSteps;
    if (steps.isEmpty) return;
    stepPanelTitle.value = first == last
        ? '${first + 1}. adım / ${steps.length}'
        : '${first + 1}–${last + 1}. adımlar / ${steps.length}';
    stepPanelText.value = [
      for (var i = first; i <= last && i < steps.length; i++)
        steps.length == 1 ? steps[i] : stepSentence(i, steps[i]),
    ].join('\n\n');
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
          'kısalar onaysız sonrakiyle okunur',
      'Konuşma hızı: ${_tts.rate.toStringAsFixed(2)}',
      'Art arda duyulmayan dinleme: $_missedListens',
      'Onay bekleyen hedef: ${_pendingConfirm?.name ?? '-'}',
      for (final (i, s) in steps.indexed)
        '${step != null && i >= _stepGroupStart && i <= step ? '▶' : ' '} '
            '${stepSentence(i, s)}'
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

  /// "Tekrar et": rota kartında bir sonuç varsa onun anonsunu, yoksa son
  /// söyleneni yeniden seslendirir.
  Future<void> repeatRoute() async {
    final step = _stepIndex;
    if (step != null && step < _routeSteps.length) {
      if (_stepGroupStart == 0 && _lastPublished.isNotEmpty) {
        // Henüz "tamam" denmedi: özetle birlikte ilk anons tekrarlanır.
        final waits = _stepAt(0).waitsOk;
        if (waits && !_stepsByButton) {
          await _askAndListen(_routeRequest, _lastPublished);
        } else {
          await _say(_lastPublished);
        }
        return;
      }
      await _speakStep(_stepGroupStart);
      return;
    }
    final text = routeLines.isNotEmpty ? _lastPublished : _lastAnnouncement;
    if (text.isEmpty || routeStatus.value == RouteStatus.processing) {
      await _say(RouteMessages.nothingToRepeat);
      return;
    }
    await _say(text);
  }

  Future<void> _whereAmI() async {
    final node = currentNode.value;
    if (node == null || !hasLocation) {
      await _say(RouteMessages.whereUnknown);
      return;
    }
    var text = locationStatus.value == LocationStatus.estimated
        ? RouteMessages.locationEstimated(node.name)
        : RouteMessages.withNote(
            RouteMessages.location(node.name),
            node.arrivalNote,
          );
    final target = destination.value;
    final step = _stepIndex;
    final next = step != null && step < _routeSteps.length
        ? _routeSteps[step]
        : _nextStep;
    if (target != null && next != null) {
      text += ' Hedef: ${shortPlaceName(target.name)}. $next';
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
    final distance = formatDistance(meters, _stepLength);
    final via = _legTarget;
    await _say(
      via != null && via.id != target.id
          ? RouteMessages.remainingVia(target.name, via.name, distance)
          : RouteMessages.remaining(target.name, distance),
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

  /// Rotanın [index]. talimatını okur; kısaysa (≤ 5 adım) sonraki
  /// talimatlar da onay beklenmeden eklenir. Kart noktasına veya hedefe
  /// varmıyorsa ardından mikrofon açılır ve "tamam" beklenir. Sınırın
  /// dışındaysa kullanıcı uyarılır ve bulunulan adım korunur.
  Future<void> _speakStep(int index, {bool intro = false}) async {
    final steps = _routeSteps;
    if (routeStatus.value != RouteStatus.found || steps.isEmpty) {
      await _say(RouteMessages.noActiveRoute);
      return;
    }
    if (index >= steps.length) {
      _stepIndex = steps.length - 1;
      await _say(RouteMessages.noMoreSteps);
      return;
    }
    final first = index < 0;
    final i = first ? 0 : index;
    final step = _stepAt(i);
    _stepGroupStart = i;
    _stepIndex = step.end;
    _showSteps(i, step.end);
    final text = [
      if (first) RouteMessages.firstStepAlready,
      if (intro) RouteMessages.stepCount(steps.length),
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
      try {
        await _stt.stopListening();
      } catch (_) {}
      await _speakAndWait(RouteMessages.notHeardRetry);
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
        _stepAt(_stepGroupStart).waitsOk;
    try {
      await _stt.stopListening();
    } catch (_) {}
    unawaited(
      _speak(waitingOk ? RouteMessages.notHeardStep : RouteMessages.notHeard),
    );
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
        // Ekranda tam adlar; seste oda kodu ve kişi adları (unvansız).
        await _publish(
          request,
          RouteStatus.ambiguous,
          [
            RouteMessages.ambiguous(destinationText, [
              for (final c in candidates) c.name,
            ]),
          ],
          spoken: RouteMessages.ambiguousSpoken(destinationText, [
            for (final c in candidates) c.name,
          ]),
        );
      case DestinationFound(:final node) when node.id == startId:
        await _publish(request, RouteStatus.alreadyThere, [
          RouteMessages.alreadyThere(node.name),
        ]);
      case DestinationFound(:final node):
        // Ses yanlış duyulmuş olabilir ("toplantımız" → Toplantı Odası 1,
        // "104" → "114"): rota, kullanıcı anlaşılan hedefi onaylayınca
        // hesaplanır.
        _pendingConfirm = node;
        final question = RouteMessages.confirm(node.name);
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

  /// Listeden seçilen hedefe rota hesaplar. Kullanıcı hedefi açıkça seçtiği
  /// için onay sorulmaz. Dinleme sürüyorsa durdurulur.
  Future<void> selectDestination(NavigationNode node) async {
    final request = ++_routeRequest;
    _pendingConfirm = null;
    routeLines.clear();
    _clearNavigation();
    try {
      if (_stt.isListening.value) await _stt.stopListening();
    } catch (_) {}
    final startId = currentNode.value?.id;
    if (hasLocation && node.id == startId) {
      await _publish(request, RouteStatus.alreadyThere, [
        RouteMessages.alreadyThere(node.name),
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
      (w) => w.startsWith('asansör') || w.startsWith('merdiven'),
    )) {
      return null;
    }
    try {
      final repo = _repository();
      final nodes = await repo.findAll();
      final planner = RoutePlanner(
        nodeIds: [for (final n in nodes) n.id!],
        connections: await repo.findAllConnections(),
      );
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
      routeLines.assignAll(const [RouteMessages.needsLocation]);
      await _say(RouteMessages.needsLocation);
      return;
    }
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      start,
      target,
      transitionGroup: option.group,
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
      await _publish(req, RouteStatus.needsLocation, const [
        RouteMessages.needsLocation,
      ]);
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
    _floorChangeAt = outcome.floorChangeAt;
    _routeNodeIds = outcome.nodeIds;
    _arrivalDoor = outcome.door;
    _remainingMeters = outcome.meters;
    _legTarget = outcome.legTarget;
    _nextStep = outcome.nextStep;
    _routeSteps = outcome.steps;
    _stepMeters = outcome.stepMeters;
    _cardStep = outcome.cardStep;
    _stepIndex = null;
    _stepGroupStart = 0;
    _pendingStairs = outcome.stairs;
    _standalone = outcome.standalone;
  }

  void _clearNavigation() {
    destination.value = null;
    transitionOptions.clear();
    _transitionGroup = null;
    _floorChangeAt = null;
    _routeNodeIds = const {};
    _arrivalDoor = null;
    _remainingMeters = null;
    _legTarget = null;
    _nextStep = null;
    _routeSteps = const [];
    _stepMeters = const [];
    _cardStep = null;
    _stepIndex = null;
    _stepGroupStart = 0;
    _pendingStairs = null;
    _standalone = const {};
    stepPanelOpen.value = false;
  }

  /// [start]'tan [target]'a rota hesaplar. Hedef başka kattaysa
  /// [transitionGroup] seçilen asansör/merdivendir; verilmediyse seçenekler
  /// sunulur.
  ///
  /// [continuing]: yolculuk sürüyor (kart okundu, kat değişti). O zaman
  /// toplam mesafe yeniden söylenmez; yalnızca yolculuğun başında söylenir.
  Future<_RouteOutcome> _computeRoute(
    NavigationNode start,
    NavigationNode target, {
    String? transitionGroup,
    bool continuing = false,
  }) async {
    if (target.id == start.id) {
      return _RouteOutcome.fail(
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
        );
      }

      final route = planner.findRoute(start.id!, target.id!);
      if (route == null || route.isEmpty) {
        return _RouteOutcome.fail(RouteStatus.noRoute, RouteMessages.noRoute);
      }
      return _walkOutcome(
        route: route,
        start: start,
        legTarget: target,
        nodesById: nodesById,
        guidedSummary: (distance) => continuing
            ? RouteMessages.continuing(target)
            : '${shortPlaceName(target.name)} için rota hazır. Toplam '
                  '$distance.',
        plainSummary: continuing ? RouteMessages.continuing(target) : null,
        guidedArrivalHint: arrivalHintFor(target),
        fresh: !continuing,
      );
    } on DatabaseException {
      return _RouteOutcome.fail(
        RouteStatus.databaseError,
        RouteMessages.databaseError,
      );
    } catch (_) {
      // Eksik servis kaydı, tutarsız graf verisi (ArgumentError) vb.
      return _RouteOutcome.fail(RouteStatus.error, RouteMessages.error);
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
    TransitionOption? stairs,
    bool fresh = false,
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

    // Seste: özet + ilk talimat; sonrakiler "tamam" denince tek tek okunur.
    final walkLines = _stepLines(
      steps.sublist(1),
      plainArrivalHint,
      canGuide(route, start),
    );
    // Kartsız merdivende merdiven talimatı ayrı, son talimattır: yürüyüş
    // merdivenin başında biter ("tamam"), talimat okunur, merdiven bitince
    // yine "tamam" beklenir.
    final stairsLine = stairs == null ? null : stairsInstruction(stairs);
    final stepLines = [...walkLines, ?stairsLine];
    final meters = [...stepMeters, if (stairsLine != null) 0.0];
    var cardStep = stepTargets.indexWhere((n) => n?.nfcId != null);
    if (cardStep < 0) cardStep = stepLines.length - 1;
    // Asansöre/merdivene varan adım ve merdiven talimatı kısa talimatlarla
    // birleşmez; her biri ayrı onay (ya da kart) bekler.
    final standalone = {
      for (final (i, n) in stepTargets.indexed)
        if (i < walkLines.length && (n?.kind?.isTransition ?? false)) i,
      if (stairsLine != null) stepLines.length - 1,
    };
    // Yolculuğun başında adım ekranı açılır; sürerken açık kalıyorsa
    // adımlar yine düğmeyle ilerler.
    final panel = fresh || stepPanelOpen.value;
    final firstStep = stepSpeech(
      stepLines,
      0,
      cardStep: cardStep,
      meters: meters,
      stepLength: _stepLength,
      maxShortSteps: _shortStepLimit,
      standalone: standalone,
      panel: panel,
      finalPrompt: stairs == null
          ? null
          : RouteMessages.stairsDonePrompt(stairs, panel: panel),
    );
    final hint = stepLines.length > 1
        ? RouteMessages.repeatHintMulti
        : RouteMessages.repeatHint;

    // Yolculuğun başında "Talimat" komutu gibi: özet, adım ekranı, adım
    // sayısı, 1. adım. Yolculuk sürerken özet ve sayı okunmaz (toplam
    // mesafe bir kez söylenir).
    final spoken = [
      if (fresh) ...[
        steps.first,
        RouteMessages.stepPanelIntro,
        if (stepLines.length > 1) RouteMessages.stepCount(stepLines.length),
      ],
      firstStep.text,
    ].join(' ');

    return _RouteOutcome(
      status,
      [...steps, if (stairsLine != null) 'Merdiven: $stairsLine', hint],
      spoken: spoken,
      fresh: fresh,
      standalone: standalone,
      nodeIds: {
        start.id!,
        for (final c in route.connections) c.destinationNodeId,
      },
      door: route.connections.last.doorSide,
      meters: route.totalDistanceMeters,
      legTarget: legTarget,
      nextStep: steps.length > 1 ? steps[1] : null,
      steps: stepLines,
      stepMeters: meters,
      cardStep: cardStep,
      waitsOk: firstStep.waitsOk,
      transitionGroup: transitionGroup,
      stairs: stairs,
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

  /// Hedef başka kattayken: seçim istemi, seçilen geçişe rota veya (geçiş
  /// etiketindeyse) kat değiştirme talimatı. Kat ancak diğer kattaki bir
  /// etiket okununca değişmiş sayılır.
  _RouteOutcome _floorChangeOutcome({
    required NavigationNode start,
    required NavigationNode destination,
    required List<NavigationNode> nodes,
    required Map<int, NavigationNode> nodesById,
    required RoutePlanner planner,
    required String? transitionGroup,
    bool continuing = false,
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
              ? RouteMessages.noTransition(destination)
              : RouteMessages.unboundTransitions(
                  destination,
                  found.unboundHere,
                ),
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

    final cardlessStairs = option.here.isCardless;
    final panel = !continuing || stepPanelOpen.value;
    if (option.here.id == start.id && cardlessStairs) {
      // Merdivenin başındasınız (tahmini konum): talimat okunur, "tamam"
      // (ya da "Sonraki adım" düğmesi) beklenir.
      final lines = [
        stairsInstruction(option),
        RouteMessages.stairsDonePrompt(option, panel: panel),
      ];
      return _RouteOutcome(
        RouteStatus.changeFloor,
        lines,
        nodeIds: {start.id!, option.there.id!},
        transitionGroup: option.group,
        floorChangeAt: start.id,
        waitsOk: true,
        stairs: option,
        fresh: !continuing,
      );
    }
    if (option.here.id == start.id) {
      return _RouteOutcome(
        RouteStatus.changeFloor,
        buildFloorChangeInstructions(
          destination,
          option,
          // Aynı yolculukta aynı geçiş etiketi yeniden okundu: kat değişmedi.
          repeat:
              _floorChangeAt == start.id &&
              _transitionGroup == option.group &&
              this.destination.value?.id == destination.id,
        ),
        // Diğer kattaki karşılığı okununca "Doğru yoldasınız" denir.
        nodeIds: {start.id!, option.there.id!},
        transitionGroup: option.group,
        floorChangeAt: start.id,
        fresh: !continuing,
      );
    }

    final route = option.route;
    // Yolculuğun başında iki kattaki toplam yürüyüş bir kez söylenir.
    final trip = option.tripMeters;
    final tripDistance = continuing || trip == null
        ? null
        : 'yaklaşık ${formatDistance(trip, _stepLength)}';
    String summary(String legDistance) => continuing
        ? RouteMessages.continuingVia(destination, option)
        : transitionRouteSummary(
            destination,
            option,
            legDistance,
            tripDistance: tripDistance,
          );
    final arrivalHint = !cardlessStairs
        ? transitionArrivalHint
        : panel
        ? RouteMessages.stairsWalkHintPanel
        : RouteMessages.stairsWalkHint;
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
      plainArrivalHint: arrivalHint,
      transitionGroup: option.group,
      stairs: cardlessStairs ? option : null,
      fresh: !continuing,
    );
  }

  /// Rota sonucunu yayımlar. Asansör/merdiven seçimi bir soru olduğu için
  /// sorulduktan sonra mikrofon kendiliğinden açılır.
  Future<void> _publishOutcome(
    int request,
    _RouteOutcome outcome, {
    String? header,
  }) async {
    final navigating =
        outcome.status == RouteStatus.found ||
        outcome.status == RouteStatus.changeFloor;
    final opensPanel = outcome.fresh && navigating;
    final lines = [?header, ...outcome.lines];
    final spoken = [
      ?header,
      // Merdivenin başında başlayan yolculukta adım ekranı burada tanıtılır
      // (yürüyüş rotasında özetten sonra tanıtılır).
      if (opensPanel && outcome.status == RouteStatus.changeFloor)
        RouteMessages.stepPanelIntro,
      outcome.spokenText,
    ].join(' ');
    if (request == _routeRequest && navigating) {
      if (outcome.status == RouteStatus.found && outcome.steps.isNotEmpty) {
        _stepGroupStart = 0;
        _stepIndex = _stepAt(0).end;
        _showSteps(0, _stepIndex!);
      } else if (outcome.status == RouteStatus.changeFloor) {
        stepPanelTitle.value = 'Kat değiştirme';
        stepPanelText.value = outcome.lines.join('\n\n');
      }
      if (opensPanel) stepPanelOpen.value = true;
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
    if (status != RouteStatus.found && status != RouteStatus.changeFloor) {
      stepPanelOpen.value = false;
    }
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

/// "Adım adım" modunda okunan adım cümlesi: "2. adım: ...". Plan yönlü
/// rotalarda satırın kendi numarası ("2. ...") çıkarılır.
@visibleForTesting
String stepSentence(int index, String line) =>
    '${index + 1}. adım: ${line.replaceFirst(RegExp(r'^\d+\.\s*'), '')}';

/// [steps] listesindeki [index]. talimatın okunuşu. Son talimat "Bu son
/// adım." ile, kart noktasına ([cardStep]) varan talimat "kartı okutunca
/// devam edeceğim" ile biter; ikisinde de "tamam" beklenmez ([waitsOk]).
/// İlk talimatta "tamam" ipucu verilir. Tek talimatlı rotada numara
/// okunmaz.
///
/// [finalPrompt] verilirse (kartsız merdivene yürüyüş) son talimat "Bu son
/// adım." yerine onunla biter ve "tamam" beklenir.
///
/// [meters] verilirse kısa talimatlar ([isShortStep]) "tamam" beklenmeden
/// sonrakiyle birlikte okunur ([stepGroupEnd]); [end] okunan son talimattır
/// ve sonek ("son adım", kart ipucu, "tamam" beklemesi) ona göre seçilir.
@visibleForTesting
({String text, bool waitsOk, int end}) stepSpeech(
  List<String> steps,
  int index, {
  int? cardStep,
  List<double> meters = const [],
  double stepLength = HomeController.defaultStepLength,
  int maxShortSteps = shortStepMaxSteps,
  Set<int> standalone = const {},
  bool panel = false,
  String? finalPrompt,
}) {
  if (steps.length == 1) {
    // Tek talimat: numara ve "son adım" gereksiz.
    return (
      text: '${steps.single} ${finalPrompt ?? RouteMessages.repeatHint}',
      waitsOk: finalPrompt != null,
      end: 0,
    );
  }
  final end = stepGroupEnd(
    steps.length,
    index,
    cardStep: cardStep,
    meters: meters,
    stepLength: stepLength,
    maxShortSteps: maxShortSteps,
    standalone: standalone,
  );
  final last = end == steps.length - 1;
  final atCard = end == cardStep && !last;
  final waitsOk = (!last && !atCard) || (last && finalPrompt != null);
  return (
    text: [
      for (var i = index; i <= end; i++) stepSentence(i, steps[i]),
      if (last)
        finalPrompt ?? RouteMessages.lastStep
      else if (atCard)
        RouteMessages.continueHint
      else if (index == 0 && !panel)
        RouteMessages.stepByStepHint,
    ].join(' '),
    waitsOk: waitsOk,
    end: end,
  );
}

/// En fazla bu kadar adımlık (yaklaşık 3 m) talimat kısa sayılır ve onay
/// beklenmeden sonraki talimatla birlikte okunur.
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

/// [start] talimatıyla birlikte okunacak son talimatın sırası. Kısa
/// talimatlar sonrakine eklenir; kart noktasına varan talimat ([cardStep])
/// ve son talimat grubu bitirir (kart okutulmadan ilerlenmez). Mesafesi
/// bilinmeyen talimat kısa sayılmaz.
///
/// [standalone] talimatlar (asansöre/merdivene varış, merdiven talimatı)
/// hiçbir grupla birleşmez: önlerindeki kısa talimat grubu orada biter ve
/// kendileri tek başına okunup onay bekler.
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

/// [index] talimatından önceki grubun ilk talimatı ("önceki" komutu).
/// Gruplar baştan hesaplanır; böylece "önceki" her zaman ilk duyulan
/// birleşik okumaya döner.
@visibleForTesting
int previousStepGroupStart(
  int count,
  int index, {
  int? cardStep,
  List<double> meters = const [],
  double stepLength = HomeController.defaultStepLength,
  int maxShortSteps = shortStepMaxSteps,
  Set<int> standalone = const {},
}) {
  var start = 0;
  var previous = 0;
  while (start < index && start < count) {
    previous = start;
    start =
        stepGroupEnd(
          count,
          start,
          cardStep: cardStep,
          meters: meters,
          stepLength: stepLength,
          maxShortSteps: maxShortSteps,
          standalone: standalone,
        ) +
        1;
  }
  return previous;
}
