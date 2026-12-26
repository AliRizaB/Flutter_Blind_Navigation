import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';

/// Kullanıcının duyduğu ve gördüğü bütün metinler. Her dil kendi
/// dosyasında uygular: Türkçe [TrStrings] (`strings_tr.dart`), İngilizce
/// [EnStrings] (`strings_en.dart`). Geçerli dil `l10n` ile alınır
/// (`l10n.dart`).
///
/// Yer adları, merdiven talimatları ve uyarı notları veriden gelir ve
/// verideki dilde okunur. Geliştirici araçları (saha verisi, test ekranı,
/// harita) yalnızca Türkçedir.
abstract class AppStrings {
  const AppStrings();

  // ---------------------------------------------------------------------
  // Sayılar, mesafe, yer adları
  // ---------------------------------------------------------------------

  /// Ondalık ayırıcı: Türkçe "2,5", İngilizce "2.5".
  String get decimalSeparator;

  /// "5 metre" / "5 metre (yaklaşık 8 adım)". [meters] biçimlenmiş sayıdır.
  String distance(String meters, [int? steps]);

  /// "P104 (Ali ve Ayşe)" kısa adındaki bağlaç.
  String get and;

  /// Yalnızca sayıdan oluşan adın okunuşu: "103 numaralı oda".
  String roomNumber(String digits);

  /// "zemin kat", "1. kat".
  String floorName(int floor);

  /// "zemin katta", "on the ground floor".
  String onFloor(int floor);

  /// "zemin kata", "to the ground floor".
  String toFloor(int floor);

  /// Dönüş/hareket cümlesi: "Sola dönün".
  String turn(TurnDirection direction);

  /// Varışta kapının yeri: "sağınızdaki kapı".
  String door(DoorSide side);

  /// Rotanın ilk adımında duruş: "Kapıya sırtınızı verin". Ara noktada
  /// `null` (ara noktadan rota anlatılmaz).
  String? facing(NodeKind kind);

  /// Asansör/merdiven düğmesi ve sesli seçimdeki ad.
  String transitionLabel(NodeKind kind);

  /// Aynı türden iki seçenek varsa taraflı ad: "Sol merdiven".
  /// [side] veriden gelir ("sağ"/"sol").
  String sideLabel(String side, String label);

  // ---------------------------------------------------------------------
  // Rota cümleleri (route_instructions.dart, guidance.dart)
  // ---------------------------------------------------------------------

  String routeReady(String place, String distance);
  String get firstPrefix;
  String get thenPrefix;
  String get lastPrefix;
  String nextPoint(String place);
  String arrivalPoint(String place);
  String pointNumber(int id);
  String moveForward(String distance);
  String moveTurn(TurnDirection turn, String distance);
  String moveFloor(TurnDirection turn, String meters);

  /// Kartla varış (tam adla).
  String arrivedFull(String name);

  String get arrivalHintStairs;
  String get arrivalHintElevator;
  String get arrivalHintUnbound;
  String get arrivalHintRoom;
  String get arrivalHintPoint;

  // ---------------------------------------------------------------------
  // Kat değiştirme (floor_transition.dart)
  // ---------------------------------------------------------------------

  List<String> transitionPrompt(
    NavigationNode destination,
    List<TransitionOption> options,
  );
  String transitionRouteSummary(
    NavigationNode destination,
    TransitionOption option,
    String legDistance, {
    String? tripDistance,
  });
  String transitionTripIntro(
    NavigationNode destination,
    TransitionOption option,
    String tripDistance,
  );
  String stairsFallback(TransitionOption option);

  /// Asansör adımları: binme ve kat düğmesi, sonra iniş (ayrı adımlar).
  List<String> elevatorSteps(TransitionOption option);

  /// Kat değiştirme adımlarının sonu: merdiven bitince / asansörden inince
  /// sonraki adıma geçilir ([panel]) ya da "tamam" denir.
  String transitionDonePrompt(TransitionOption option, {bool panel = false});

  /// "Sonraki adım" ile kat değişti (konum tahmini).
  String transitionArrived(TransitionOption option);

  /// Sesli kullanımda asansöre/merdivene varan adımın sonu.
  String get transitionWalkHint;

  // ---------------------------------------------------------------------
  // Ana akış (HomeController)
  // ---------------------------------------------------------------------

  String get needsLocation;
  String get emptyDestination;
  String get noRoute;
  String get databaseError;
  String get error;
  String get repeatHint;
  String get repeatHintMulti;
  String get continueHint;
  String get unknownTag;

  /// Kart okundu ama konumu veritabanından okunamadı (sesli).
  String get tagReadError;

  /// Uygulama açılınca, TalkBack kapalıyken söylenir.
  String get appReady;

  /// Telefonun metin okuma motorunda uygulama dilinde ses yok ya da
  /// indirilmemiş (açılışta ve dil değişince söylenir).
  String get ttsVoiceMissing;
  String get nothingToRepeat;
  String get noActiveRoute;
  String get onRoute;
  String get listening;
  String get offRoute;
  String get declined;
  String get whereUnknown;
  String get noPlaces;
  String get nfcOff;
  String get nfcMissing;
  String get nfcOn;
  String get stepByStepHint;
  String get notHeardRetry;
  String get notHeard;
  String get notHeardStep;
  String get noMoreSteps;
  String get firstStepAlready;
  String get stepPanelIntro;
  String get stepPanelIntroShort;
  String get cancelled;
  String get stepPanelClosed;
  String get stepAsk;
  String get placesError;

  String get lostSearch;
  String get lostUnknown;
  String lostLast(String name, {required bool estimated});
  String lostNearest(List<(String, String)> places);
  String lostStep(String target, String stepSentence);

  String calibrationIntro(double meters);
  String get calibrationStarted;
  String get calibrationNeedStart;
  String get calibrationAsk;
  String get calibrationAskAgain;
  String get calibrationCancelled;
  String get calibrationNotRunning;
  String calibrationSaved(double meters, int steps, double length);
  String calibrationOdd(double meters, int steps);

  String pickerIntro(int count);
  String locationPickerIntro(int count);
  String pickerIntroShort(int count);
  String locationPickerIntroShort(int count);
  String locationSelected(String name);
  String get pickLocationFirst;
  String pickerPreview(String name, int? floor);

  String continuing(NavigationNode target);
  String continuingVia(NavigationNode target, TransitionOption option);
  String stepCount(int n);
  String stepTitle(int number, int total);

  String notFound(String spoken);
  String ambiguousSame(String spoken, int count);
  String ambiguousList(String spoken, List<String> names);
  String ambiguousPeople(String spoken, List<String> names);
  String noTransition(NavigationNode destination);
  String unboundTransitions(
    NavigationNode destination,
    List<NavigationNode> unbound,
  );
  String remainingVia(String name, String via, String distance);
  String confirm(String name);
  String alreadyThere(String name);
  String arrived(String name, [DoorSide? door]);
  String location(String name);
  String locationEstimated(String name);
  String places(List<String> names);
  String remaining(String name, String distance);
  String whereTarget(String target, String next);
  String stepSaved(double meters);

  String get rateNormal;
  String get rateSlowest;
  String get rateFastest;
  String get rateSlower;
  String get rateFaster;

  // ---------------------------------------------------------------------
  // Ekran (home_page, home_layouts, place_picker_page)
  // ---------------------------------------------------------------------

  String get appTitle;
  String get appSubtitle;
  String get debugTooltip;
  String get manualSelect;
  String get manualSelectHint;
  String get manualSelectSubtitle;
  String get sttUnavailable;
  String get sttNone;
  String get sttNeedsPermission;
  String get stopListening;
  String get sayDestination;
  String get micHintClassic;
  String get micHintBig;
  String get listeningEllipsis;
  String get listeningTapToStop;
  String heard(String text);
  String get tapAndSay;
  String get routeCalculating;
  String get routeTitle;
  String get openStepPanel;
  String get stepPanelHint;
  String get hereDistance;
  String metersLong(String meters);
  String metersShort(String meters);
  String goWith(String label);
  String get nfcMissingShort;

  /// Ekrandaki kısa NFC kapalı uyarısı.
  String get nfcOffShort;
  String get nfcScanning;
  String get nfcStopped;
  String get noTagYet;
  String tagRead(String uid);
  String get locUnverified;
  String get locChecking;
  String locVerified(String name);
  String locEstimated(String name);
  String get locUnknownTag;
  String get locDbError;
  String get nfcSectionTitle;
  String get nfcStart;
  String get nfcStop;
  String get nfcHelp;

  String get stepScreen;
  String get close;
  String get closeStepScreen;
  String get closeHint;
  String get whereAmI;
  String get whereAmIHint;

  /// Adım ekranının sağ üst köşesindeki Neredeyim düğmesinin ipucu.
  String get whereAmIPanelHint;
  String get previousStep;
  String get previousHint;
  String get nextStep;
  String get nextHint;
  String get talk;
  String get talkHint;
  String get choiceScreen;
  String get cancel;
  String get cancelHint;
  String get no;
  String get noHint;
  String get yes;
  String get yesHint;
  String get atYourPlace;
  String changeFloorHere(String label);
  String changeFloorAway(String label, String meters);
  String statusLocation(String name);
  String statusEstimated(String name);
  String get statusUnknownTag;
  String get statusNoLocation;
  String get statusIdle;
  String get repeat;
  String get repeatButtonHint;
  String get pickFromList;
  String get pickFromListHint;

  String get pickerTitle;
  String get locationPickerTitle;
  String get pickLocation;
  String get pickLocationHint;

  /// Klasik ekrandaki konum kartının alt yazısı.
  String get pickLocationSubtitle;
  String get back;
  String get loadingPlaces;
  String get floorUnknownTitle;
  String get tapAgainToSelect;
  String get youAreHere;
  String get stairsNoCard;
  String get elevatorNoCard;
  String get tagNotBound;

  // ---------------------------------------------------------------------
  // Dilden bağımsız yardımcılar
  // ---------------------------------------------------------------------

  /// Birden fazla yere uyan söz. Uzun oda adları kısaltılır (oda kodu ve
  /// kişilerin adı, unvansız). Kısalan ad yoksa ya da kısa adlar
  /// çakışıyorsa unvansız adlarla okunur.
  String ambiguousSpoken(String spoken, List<String> names) {
    final unique = names.map(shortPlaceName).toSet();
    String untitled(String n) => spokenPlaceName(withoutTitles(n));
    final shortened = names.any((n) => shortPlaceName(n) != untitled(n));
    if (!shortened || unique.length != names.toSet().length) {
      return ambiguous(spoken, names, untitled);
    }
    return ambiguousPeople(spoken, unique.toList());
  }

  String ambiguous(
    String spoken,
    List<String> names, [
    String Function(String) nameOf = spokenPlaceName,
  ]) {
    final unique = names.map(nameOf).toSet();
    return unique.length == 1
        ? ambiguousSame(spoken, names.length)
        : ambiguousList(spoken, unique.toList());
  }

  /// Uyarı notunu cümle olarak ekler ("Dikkat: merdiven başı.").
  String withNote(String text, String? note) {
    if (note == null || note.trim().isEmpty) return text;
    final n = note.trim();
    return '$text ${RegExp(r'[.!?]$').hasMatch(n) ? n : '$n.'}';
  }
}
