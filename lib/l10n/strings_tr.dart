import 'package:flutter_blind_navigation/l10n/app_strings.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';

/// Türkçe metinler (varsayılan dil).
class TrStrings extends AppStrings {
  const TrStrings();

  static String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

  /// "merdivenle" / "asansörle".
  static String _byKind(NodeKind kind) =>
      kind == NodeKind.elevator ? 'asansörle' : 'merdivenle';

  // Sayılar, mesafe, yer adları ------------------------------------------

  @override
  String get decimalSeparator => ',';

  @override
  String distance(String meters, [int? steps]) =>
      steps == null ? '$meters metre' : '$meters metre (yaklaşık $steps adım)';

  @override
  String get and => 've';

  @override
  String roomNumber(String digits) => '$digits numaralı oda';

  @override
  String floorName(int floor) => floor == 0 ? 'zemin kat' : '$floor. kat';

  @override
  String onFloor(int floor) => '${floorName(floor)}ta';

  @override
  String toFloor(int floor) => '${floorName(floor)}a';

  @override
  String turn(TurnDirection direction) => switch (direction) {
    TurnDirection.left => 'Sola dönün',
    TurnDirection.right => 'Sağa dönün',
    TurnDirection.forward => 'Düz ilerleyin',
    TurnDirection.backward => 'Geri dönün',
    TurnDirection.upStairs => 'Merdivenden yukarı çıkın',
    TurnDirection.downStairs => 'Merdivenden aşağı inin',
    TurnDirection.upElevator => 'Asansörle yukarı çıkın',
    TurnDirection.downElevator => 'Asansörle aşağı inin',
  };

  @override
  String door(DoorSide side) => switch (side) {
    DoorSide.left => 'solunuzdaki kapı',
    DoorSide.right => 'sağınızdaki kapı',
    DoorSide.front => 'karşınızdaki kapı',
  };

  @override
  String? facing(NodeKind kind) => switch (kind) {
    NodeKind.room => 'Kapıya sırtınızı verin',
    NodeKind.entrance => 'Giriş kapısına sırtınızı verin',
    NodeKind.elevator => 'Asansör kapısına sırtınızı verin',
    NodeKind.stairs => 'Merdivene sırtınızı verin',
    NodeKind.waypoint => null,
  };

  @override
  String transitionLabel(NodeKind kind) =>
      kind == NodeKind.elevator ? 'Asansör' : 'Merdiven';

  @override
  String sideLabel(String side, String label) =>
      '${_cap(side)} ${label.toLowerCase()}';

  // Rota cümleleri --------------------------------------------------------

  @override
  String routeReady(String place, String distance) =>
      '$place için rota hazır. Toplam $distance.';
  @override
  String get firstPrefix => 'İlk önce ';
  @override
  String get thenPrefix => 'Sonra ';
  @override
  String get lastPrefix => 'Son olarak ';
  @override
  String nextPoint(String place) => 'Sonraki nokta: $place';
  @override
  String arrivalPoint(String place) => 'Varış noktası: $place';
  @override
  String pointNumber(int id) => '$id numaralı nokta';
  @override
  String moveForward(String distance) => '$distance düz ilerleyin.';
  @override
  String moveTurn(TurnDirection turn, String distance) =>
      '${this.turn(turn)} ve $distance ilerleyin.';
  @override
  String moveFloor(TurnDirection turn, String meters) =>
      '${this.turn(turn)} ($meters metre).';
  @override
  String arrivedFull(String name) => 'Hedefe ulaştınız: $name.';
  @override
  String get arrivalHintStairs =>
      'Burada kart yok; merdivenin başına geldiniz.';
  @override
  String get arrivalHintElevator =>
      'Burada kart yok; asansörün önüne geldiniz.';
  @override
  String get arrivalHintUnbound =>
      'Bu noktanın etiketi henüz eşleştirilmedi; varış doğrulanamaz.';
  @override
  String get arrivalHintRoom => 'Kapıdaki etiketi okutun.';
  @override
  String get arrivalHintPoint => 'Buradaki etiketi okutun.';

  // Kat değiştirme --------------------------------------------------------

  @override
  List<String> transitionPrompt(
    NavigationNode destination,
    List<TransitionOption> options,
  ) {
    final question = options.map((o) => '${_byKind(o.kind)} mi').join(', ');
    final words = options.map((o) => '"${o.label.toLowerCase()}"').toSet();
    return [
      '${shortPlaceName(destination.name)} ${onFloor(destination.floor!)}. '
          '${_cap(question)} gitmek istersiniz?',
      for (final o in options)
        o.route.isEmpty
            ? '${o.label}: bulunduğunuz yerde.'
            : '${o.label}: '
                  '${formatMeters(o.route.totalDistanceMeters)} metre uzakta.',
      'Seçmek için ${words.join(' ya da ')} deyin.',
    ];
  }

  @override
  String transitionRouteSummary(
    NavigationNode destination,
    TransitionOption option,
    String legDistance, {
    String? tripDistance,
  }) =>
      '${shortPlaceName(destination.name)} ${onFloor(destination.floor!)}. '
      '${tripDistance == null ? '' : 'Toplam yol $tripDistance; arada '
                '${_byKind(option.kind)} kat değiştireceksiniz. '}'
      'Önce ${option.here.name} noktasına gidin: '
      '${tripDistance == null ? 'toplam ' : ''}$legDistance.';

  @override
  String transitionTripIntro(
    NavigationNode destination,
    TransitionOption option,
    String tripDistance,
  ) =>
      '${shortPlaceName(destination.name)} ${onFloor(destination.floor!)}. '
      'Toplam yol $tripDistance; arada ${_byKind(option.kind)} kat '
      'değiştireceksiniz.';

  @override
  List<String> elevatorSteps(TransitionOption option) => [
    'Asansörü çağırın, binin ve ${floorName(option.there.floor!)} düğmesine '
        'basın.',
    'Asansör ${onFloor(option.there.floor!)} durup kapı açılınca inin.',
  ];

  @override
  String transitionDonePrompt(TransitionOption option, {bool panel = false}) {
    final then = panel ? 'sonraki adıma geçin.' : '"tamam" deyin.';
    return option.kind == NodeKind.elevator
        ? 'İnince $then'
        : 'Merdiveni bitirip ${toFloor(option.there.floor!)} gelince $then';
  }

  @override
  String transitionArrived(TransitionOption option) =>
      '${_cap(_byKind(option.kind))} ${toFloor(option.there.floor!)} geldiniz.';

  @override
  String get transitionWalkHint => 'Varınca "tamam" deyin.';

  @override
  String stairsFallback(TransitionOption option) =>
      '${turn(floorChangeDirection(option))} ve '
      '${toFloor(option.there.floor!)} gelin.';

  // Ana akış --------------------------------------------------------------

  @override
  String get needsLocation =>
      'Önce bulunduğunuz yerdeki NFC etiketini okutun. '
      'Başlangıç konumu olmadan rota hesaplanamaz.';
  @override
  String get emptyDestination =>
      'Hedef anlaşılamadı. Gitmek istediğiniz yeri tekrar söyleyin.';
  @override
  String get noRoute => 'Bu konumdan hedefe rota bulunamadı.';
  @override
  String get databaseError =>
      'Rota verisi veritabanından okunamadı. Lütfen tekrar deneyin.';
  @override
  String get error => 'Rota hesaplanırken beklenmeyen bir hata oluştu.';
  @override
  String get repeatHint => 'Yolu tekrar duymak için "Tekrar et" deyin.';
  @override
  String get repeatHintMulti =>
      'Yolu tekrar duymak için "Tekrar et", tamamını duymak için '
      '"Tüm yolu söyle" deyin.';
  @override
  String get continueHint => 'Oradaki kartı okutun.';
  @override
  String get unknownTag =>
      'Bu etiket kayıtlı değil. Lütfen başka bir etiket okutun.';
  @override
  String get tagReadError =>
      'Kart okundu ama konum bilgisi okunamadı. Kartı yeniden okutun.';
  @override
  String get appReady =>
      'Uygulama hazır. Konum kartını okutun ya da hedefi söyleyin.';
  @override
  String get ttsVoiceMissing =>
      'Bu telefonda Türkçe konuşma sesi yüklü değil; sözler yanlış '
      "okunabilir. Ayarlar'da Metin okuma çıkışı bölümünden Türkçe sesi "
      'indirin.';
  @override
  String get nothingToRepeat =>
      'Tekrar edilecek bir şey yok. Önce gitmek istediğiniz yeri söyleyin.';
  @override
  String get noActiveRoute => 'Şu anda etkin bir rota yok.';
  @override
  String get onRoute => 'Doğru yoldasınız.';
  @override
  String get listening => 'Dinliyorum.';
  @override
  String get offRoute => 'Rotadan çıktınız. Yeni rota hesaplandı.';
  @override
  String get declined => 'Tamam. Gitmek istediğiniz yeri tekrar söyleyin.';
  @override
  String get whereUnknown =>
      'Konumunuz henüz bilinmiyor. En yakın NFC kartını okutun.';
  @override
  String get noPlaces => 'Henüz kayıtlı yer yok.';
  @override
  String get nfcOff =>
      "Telefonunuzun NFC özelliği kapalı. Konum bulmak için Ayarlar'dan "
      "NFC'yi açın.";
  @override
  String get nfcMissing => 'Bu telefonda NFC yok. Konum kartları okunamaz.';
  @override
  String get nfcOn => 'NFC açıldı. Konum kartlarını okutabilirsiniz.';
  @override
  String get stepByStepHint => 'Hazır olunca "tamam" deyin.';
  @override
  String get notHeardRetry => 'Sizi duyamadım. Lütfen tekrar söyleyin.';
  @override
  String get notHeard =>
      'Sizi duyamadım. Tekrar denemek için mikrofona dokunun.';
  @override
  String get notHeardStep =>
      'Sizi duyamadım. Hazır olunca mikrofona dokunup "tamam" deyin.';
  @override
  String get noMoreSteps => 'Başka adım yok.';
  @override
  String get firstStepAlready => 'İlk adımdasınız.';
  @override
  String get stepPanelIntro =>
      'Adım ekranı açıldı: altta Önceki ve Sonraki, ortada Konuş, üstte '
      'Kapat ve Neredeyim.';
  @override
  String get stepPanelIntroShort => 'Adım ekranı açıldı.';
  @override
  String get cancelled =>
      'Rota iptal edildi. Gitmek istediğiniz yeri söyleyin.';
  @override
  String get stepPanelClosed =>
      'Adım ekranı kapandı. Sesli komutlar çalışmaya devam ediyor.';
  @override
  String get stepAsk =>
      'Adım uzunluğunu santim olarak söyleyin. Örneğin: adımım 65 santim.';
  @override
  String get placesError => 'Kayıtlı yerler veritabanından okunamadı.';

  @override
  String get lostSearch =>
      'Durun ve en yakın NFC kartını bulup okutun; kartlar kapıların '
      'yanındaki duvarlarda. Kartı okutunca rota oradan yeniden hesaplanır.';
  @override
  String get lostUnknown => 'Konumunuz henüz bilinmiyor. $lostSearch';
  @override
  String lostLast(String name, {required bool estimated}) => estimated
      ? 'Tahmini konumunuz: ${shortPlaceName(name)}; kartla doğrulanmadı.'
      : 'Son okunan kart: ${shortPlaceName(name)}.';
  @override
  String lostStep(String target, String stepSentence) =>
      'Hedef: $target. Bulunduğunuz adım: $stepSentence';
  @override
  String lostNearest(List<(String, String)> places) =>
      'Oradan en yakın kartlı noktalar: '
      '${places.map((p) => '${shortPlaceName(p.$1)}, ${p.$2}').join('; ')}.';

  @override
  String calibrationIntro(double meters) =>
      "Adım ölçme. Başlangıç kartını, Test 1'i okutun. Sonra düz yürüyün, "
      'adımlarınızı sayın ve ${formatMeters(meters)} metre ilerideki bitiş '
      "kartını, Test 2'yi okutun. Bırakmak için \"test iptal\" deyin.";
  @override
  String get calibrationStarted =>
      'Başlangıç kartı okundu. Şimdi bitiş kartına kadar düz yürüyün ve '
      'adımlarınızı sayın. Bitiş kartını okutunca kaç adım attığınızı '
      'soracağım.';
  @override
  String get calibrationNeedStart =>
      "Bu bitiş kartı. Önce başlangıç kartını, Test 1'i okutun.";
  @override
  String get calibrationAsk =>
      'Bitiş kartı okundu. Kaç adım attınız? Sayıyı söyleyin.';
  @override
  String get calibrationAskAgain =>
      'Sayıyı anlayamadım. Kaç adım attınız? Örneğin: on beş.';
  @override
  String get calibrationNotRunning => 'Süren bir adım ölçmesi yok.';
  @override
  String get calibrationCancelled => 'Adım ölçme bırakıldı.';
  @override
  String calibrationSaved(double meters, int steps, double length) =>
      '${formatMeters(meters)} metrede $steps adım. Adım uzunluğunuz '
      'yaklaşık ${(length * 100).round()} santim olarak kaydedildi.';
  @override
  String calibrationOdd(double meters, int steps) =>
      '${formatMeters(meters)} metrede $steps adım alışılmadık bir sonuç; '
      'kaydedilmedi. Yeniden denemek için "adım bul" deyin.';

  @override
  String pickerIntro(int count) =>
      'Hedef seçme listesi açıldı, $count yer var. Bir yere dokununca adı '
      'okunur; seçmek için aynı yere yeniden dokunun. Geri dönmek için sol '
      'üstteki Geri düğmesine dokunun.';
  @override
  String pickerIntroShort(int count) => 'Hedef listesi, $count yer.';
  @override
  String locationPickerIntroShort(int count) =>
      'Konum listesi, $count kartlı yer.';
  @override
  String locationPickerIntro(int count) =>
      'Konum seçme listesi açıldı, $count kartlı yer var. Bir yere '
      'dokununca adı okunur; seçmek için aynı yere yeniden dokunun.';
  @override
  String locationSelected(String name) =>
      'Konumunuz: ${shortPlaceName(name)}. İlk okuttuğunuz kart konumu '
      'doğrular.';
  @override
  String get pickLocationFirst => 'Önce bulunduğunuz yeri seçin.';
  @override
  String pickerPreview(String name, int? floor) =>
      '${shortPlaceName(name)}'
      '${floor == null ? '' : ', ${floorName(floor)}'}. Seçmek için yeniden '
      'dokunun.';

  @override
  String continuing(NavigationNode target) =>
      'Hedef: ${shortPlaceName(target.name)}. Rota devam ediyor.';
  @override
  String continuingVia(NavigationNode target, TransitionOption option) =>
      '${shortPlaceName(target.name)} ${onFloor(target.floor!)}. Rota '
      'devam ediyor; önce ${option.here.name} noktasına gidin.';
  @override
  String stepCount(int n) => 'Toplam $n adım.';
  @override
  String stepTitle(int number, int total) => '$number. adım / $total';

  @override
  String notFound(String spoken) =>
      '"${spoken.trim()}" adında kayıtlı bir hedef bulunamadı.';
  @override
  String ambiguousSame(String spoken, int count) =>
      '"${spoken.trim()}" adıyla $count kayıtlı yer var. '
      'Hedef belirsiz olduğu için rota başlatılmadı.';
  @override
  String ambiguousList(String spoken, List<String> names) =>
      '"${spoken.trim()}" için birden fazla yer bulundu: '
      '${names.join(', ')}. Lütfen tam adını söyleyin.';
  @override
  String ambiguousPeople(String spoken, List<String> names) =>
      '"${spoken.trim()}" için ${names.length} yer bulundu: '
      '${names.join('; ')}. Oda kodunu ya da kişinin adını söyleyin.';
  @override
  String noTransition(NavigationNode destination) =>
      '${shortPlaceName(destination.name)} '
      '${onFloor(destination.floor!)}, ancak kat değiştirmek için '
      'kullanılabilir asansör veya merdiven bulunamadı.';
  @override
  String unboundTransitions(
    NavigationNode destination,
    List<NavigationNode> unbound,
  ) =>
      '${shortPlaceName(destination.name)} ${onFloor(destination.floor!)}. '
      'Kat değiştirmek için ${unbound.map((n) => n.name).join(' ve ')} '
      'etiketi henüz eşleştirilmediği için rota başlatılamadı.';
  @override
  String remainingVia(String name, String via, String distance) =>
      'Hedef: ${shortPlaceName(name)}. $via noktasına kalan yol $distance; '
      'orada kat değiştireceksiniz.';

  /// "104 numaralı odaya gidelim mi? Evet ya da hayır deyin."
  @override
  String confirm(String name) {
    final trimmed = name.trim();
    final phrase = isRoomCodeName(trimmed)
        ? '$trimmed numaralı odaya'
        : '${shortPlaceName(trimmed)} hedefine';
    return '$phrase gidelim mi? Evet ya da hayır deyin.';
  }

  @override
  String alreadyThere(String name) =>
      'Zaten hedeftesiniz: ${shortPlaceName(name)}.';
  @override
  String arrived(String name, [DoorSide? door]) =>
      'Hedefe ulaştınız: ${shortPlaceName(name)}'
      '${door == null ? '' : ', ${this.door(door)}'}.';
  @override
  String location(String name) => 'Konumunuz: ${shortPlaceName(name)}.';
  @override
  String locationEstimated(String name) =>
      'Tahmini konumunuz: ${shortPlaceName(name)}. Kartla doğrulanmadı; '
      'yoldaki ilk kartı okutun.';
  @override
  String places(List<String> names) =>
      'Kayıtlı yerler: ${names.map(shortPlaceName).join(', ')}.';
  @override
  String remaining(String name, String distance) =>
      'Hedef: ${shortPlaceName(name)}. Kalan yol $distance.';
  @override
  String whereTarget(String target, String next) => 'Hedef: $target. $next';
  @override
  String stepSaved(double meters) =>
      'Adım uzunluğu ${(meters * 100).round()} santim olarak kaydedildi.';

  @override
  String get rateNormal => 'Normal hızda konuşuyorum.';
  @override
  String get rateSlowest => 'En yavaş hızdayım.';
  @override
  String get rateFastest => 'En hızlı hızdayım.';
  @override
  String get rateSlower => 'Daha yavaş konuşuyorum.';
  @override
  String get rateFaster => 'Daha hızlı konuşuyorum.';

  // Ekran -----------------------------------------------------------------

  @override
  String get appTitle => 'Dijital Kampüs Asistanı';
  @override
  String get appSubtitle => 'İç Mekân Navigasyonu';
  @override
  String get debugTooltip => 'Paket test ekranı (geliştirici)';
  @override
  String get manualSelect => 'Listeden hedef seç';
  @override
  String get manualSelectHint => 'Gidilecek yerlerin listesini açar.';
  @override
  String get manualSelectSubtitle => 'Gitmek istediğiniz yeri listeden seçin';
  @override
  String get sttUnavailable => 'Ses tanıma kullanılamıyor';
  @override
  String get sttNone => 'Ses tanıma yok';
  @override
  String get sttNeedsPermission =>
      'Mikrofon izni veya Türkçe konuşma tanıma gerekli.';
  @override
  String get stopListening => 'Dinlemeyi durdur';
  @override
  String get sayDestination => 'Hedefi söyle';
  @override
  String get micHintClassic =>
      'Mikrofonu açar. "Dinliyorum" sesinden sonra gideceğiniz yeri söyleyin.';
  @override
  String get micHintBig =>
      'Mikrofonu açar. "Dinliyorum" sesinden sonra gideceğiniz yeri ya da '
      'bir komut söyleyin.';
  @override
  String get listeningEllipsis => 'Dinleniyor…';
  @override
  String get listeningTapToStop => 'Dinleniyor… durdurmak için dokunun';
  @override
  String heard(String text) => 'Duyulan: $text';
  @override
  String get tapAndSay => 'Dokunun ve gitmek istediğiniz yeri söyleyin.';
  @override
  String get routeCalculating => 'Rota hesaplanıyor…';
  @override
  String get routeTitle => 'Rota';
  @override
  String get openStepPanel => 'Adım ekranını aç';
  @override
  String get stepPanelHint => 'Adım ekranını açar; bulunulan adım okunur.';
  @override
  String get hereDistance => 'bulunduğunuz yer';
  @override
  String metersLong(String meters) => '$meters metre';
  @override
  String metersShort(String meters) => '$meters m';
  @override
  String goWith(String label) => '$label ile git';
  @override
  String get nfcMissingShort => 'Bu telefonda NFC yok';
  @override
  String get nfcOffShort => "NFC kapalı: Ayarlar'dan açın";
  @override
  String get nfcScanning => 'NFC taraması açık: etiket bekleniyor';
  @override
  String get nfcStopped => 'NFC taraması kapalı';
  @override
  String get noTagYet => 'Henüz etiket okunmadı';
  @override
  String tagRead(String uid) => 'Okunan etiket: $uid';
  @override
  String get locUnverified => 'Konum doğrulanmadı';
  @override
  String get locChecking => 'Konum kontrol ediliyor…';
  @override
  String locVerified(String name) => 'Konum doğrulandı: $name';
  @override
  String locEstimated(String name) =>
      'Tahmini konum: $name. İlk kart okununca doğrulanır.';
  @override
  String get locUnknownTag => 'Konum doğrulanmadı: bu etiket kayıtlı değil';
  @override
  String get locDbError => 'Konum doğrulanmadı: veritabanı okunamadı';
  @override
  String get nfcSectionTitle => 'NFC ile konum';
  @override
  String get nfcStart => 'NFC taramasını başlat';
  @override
  String get nfcStop => 'NFC taramasını durdur';
  @override
  String get nfcHelp =>
      'Taramayı başlattıktan sonra telefonunuzun arka üst kısmını '
      'en yakın etikete yaklaştırın.';

  @override
  String get stepScreen => 'Adım ekranı';
  @override
  String get close => 'Kapat';
  @override
  String get closeStepScreen => 'Adım ekranını kapat';
  @override
  String get closeHint =>
      'Sol üst köşe. Ana ekrana döner. Yol tarifi devam eder.';
  @override
  String get whereAmI => 'Neredeyim';
  @override
  String get whereAmIPanelHint => 'Sağ üst köşe. $whereAmIHint';
  @override
  String get whereAmIHint =>
      'Bulunduğunuz yeri söyler; yolculukta en yakın kartları da.';
  @override
  String get previousStep => 'Önceki adım';
  @override
  String get previousHint => 'Sol alt. Bir önceki talimatı yeniden okur.';
  @override
  String get nextStep => 'Sonraki adım';
  @override
  String get nextHint =>
      'Sağ alt. Adımı bitirince sıradaki talimatı okur; "tamam" ile aynı.';
  @override
  String get talk => 'Konuş';
  @override
  String get talkHint =>
      'Ortada. Mikrofonu açar: "tamam", "önceki", "tekrar et" ya da yeni bir '
      'hedef söyleyin.';
  @override
  String get choiceScreen => 'Seçim ekranı';
  @override
  String get cancel => 'Vazgeç';
  @override
  String get cancelHint => 'Seçimi ve hedefi bırakır, ana ekrana döner.';
  @override
  String get no => 'Hayır';
  @override
  String get noHint => 'Bu hedefe gitmek istemiyorum. Ekranın sol yarısı.';
  @override
  String get yes => 'Evet';
  @override
  String get yesHint =>
      'Bu hedefe gitmek istiyorum; rota hesaplanır. Ekranın sağ yarısı.';
  @override
  String get atYourPlace => 'bulunduğunuz yerde';
  @override
  String changeFloorHere(String label) =>
      '$label ile kat değiştir. Bulunduğunuz yerde.';
  @override
  String changeFloorAway(String label, String meters) =>
      '$label ile kat değiştir. $meters metre uzakta.';
  @override
  String statusLocation(String name) => 'Konum: $name';
  @override
  String statusEstimated(String name) => 'Tahmini konum: $name';
  @override
  String get statusUnknownTag => 'Bu kart kayıtlı değil';
  @override
  String get statusNoLocation => 'Konum bilinmiyor: en yakın kartı okutun';
  @override
  String get statusIdle => 'Gitmek istediğiniz yeri söyleyin.';
  @override
  String get repeat => 'Tekrar et';
  @override
  String get repeatButtonHint => 'Son söyleneni yeniden okur.';
  @override
  String get pickFromList => 'Listeden hedef seç';
  @override
  String get pickFromListHint =>
      'Konuşmadan hedef seçmek için gidilecek yerlerin listesini açar.';

  @override
  String get pickerTitle => 'Gidilecek yeri seçin';
  @override
  String get locationPickerTitle => 'Bulunduğunuz yeri seçin';
  @override
  String get pickLocation => 'Konumumu listeden seç';
  @override
  String get pickLocationHint =>
      'Kart okutmadan bulunduğunuz yeri seçmek için. İlk okuttuğunuz kart '
      'konumu doğrular.';
  @override
  String get pickLocationSubtitle =>
      'Kart okutamıyorsanız bulunduğunuz yeri seçin';
  @override
  String get back => 'Geri';
  @override
  String get loadingPlaces => 'Yerler yükleniyor';
  @override
  String get floorUnknownTitle => 'Kat bilgisi olmayan yerler';
  @override
  String get tapAgainToSelect => 'Seçmek için yeniden dokunun';
  @override
  String get youAreHere => 'Buradasınız';
  @override
  String get stairsNoCard => 'Merdiven (kart yok)';
  @override
  String get elevatorNoCard => 'Asansör (kart yok)';
  @override
  String get tagNotBound => 'Etiketi henüz eşleştirilmedi';
}
