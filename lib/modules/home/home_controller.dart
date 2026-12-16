import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/guidance.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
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

  /// Hedefe varıldı.
  arrived,

  /// Hedef çözümleniyor / rota hesaplanıyor.
  processing,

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

/// Rota akışının ekranda gösterilen ve seslendirilen Türkçe mesajları.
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

  static String notFound(String spoken) =>
      '"${spoken.trim()}" adında kayıtlı bir hedef bulunamadı.';
  static String ambiguous(String spoken, int count) =>
      '"${spoken.trim()}" adıyla $count kayıtlı yer var. '
      'Hedef belirsiz olduğu için rota başlatılmadı.';
  static String alreadyThere(String name) => 'Zaten hedeftesiniz: $name.';
  static String noTransition(NavigationNode destination) =>
      '${destination.name} ${floorName(destination.floor!)}ta, ancak kat '
      'değiştirmek için kullanılabilir asansör veya merdiven bulunamadı.';
  static String unboundTransitions(
    NavigationNode destination,
    List<NavigationNode> unbound,
  ) =>
      '${destination.name} ${floorName(destination.floor!)}ta. Kat '
      'değiştirmek için ${unbound.map((n) => n.name).join(' ve ')} '
      'etiketi henüz eşleştirilmediği için rota başlatılamadı.';
}

/// Bir rota hesaplamasının yayımlanacak sonucu.
class _RouteOutcome {
  final RouteStatus status;
  final List<String> lines;

  /// Takip edilmeye devam edecek hedef (rota, seçim veya kat değişimi).
  final NavigationNode? target;
  final List<TransitionOption> options;

  /// Bu yolculuk için seçilen geçiş grubu.
  final String? transitionGroup;

  /// Kat değiştirme talimatının verildiği etiket noktası.
  final int? floorChangeAt;

  const _RouteOutcome(
    this.status,
    this.lines, {
    this.target,
    this.options = const [],
    this.transitionGroup,
    this.floorChangeAt,
  });
}

class HomeController extends GetxController {
  final SttService _stt = Get.find<SttService>();
  final TtsService _tts = Get.find<TtsService>();
  final NfcService _nfc = Get.find<NfcService>();

  // STT
  RxBool get sttAvailable => _stt.isAvaliable;
  RxBool get isListening => _stt.isListening;
  RxString get recognizedText => _stt.recognizedText;

  // NFC
  RxBool get nfcAvailable => _nfc.isAvaliable;
  RxBool get isScanning => _nfc.isScanning;
  RxString get lastTagId => _nfc.lastTagId;

  // Konum doğrulama (UID okumadan ayrı tutulur)
  final Rx<LocationStatus> locationStatus = LocationStatus.none.obs;
  final Rxn<NavigationNode> currentNode = Rxn<NavigationNode>();

  // Rota. [routeLines] ekranda satır satır gösterilen ve aynı sırayla
  // seslendirilen metindir; ilk satır durum/özet satırıdır.
  final Rx<RouteStatus> routeStatus = RouteStatus.idle.obs;
  final RxList<String> routeLines = <String>[].obs;

  // Rotası bulunmuş, henüz ulaşılmamış hedef. Varış kontrolü bununla yapılır.
  // Ara etiket okumalarında ve kat değişiminde korunur.
  final Rxn<NavigationNode> activeDestination = Rxn<NavigationNode>();

  /// Hedef başka kattayken sunulan asansör/merdiven seçenekleri; boşsa
  /// seçim beklenmiyor.
  final RxList<TransitionOption> transitionOptions = <TransitionOption>[].obs;

  /// Aktif hedef için seçilen geçiş grubu (ör. `SAG_ASANSOR`).
  String? _transitionGroup;

  /// Kat değiştirme talimatı en son hangi etiket noktasında verildi.
  int? _floorChangeAt;

  Worker? _tagWorker;
  Worker? _speechWorker;

  /// Her yeni hedef isteğinde ve başlangıç değişiminde artar; geç biten
  /// eski bir işlem bu sayı değiştiyse sonucunu yazmaz.
  int _routeRequest = 0;
  int _lastSttSession = 0;

  @override
  void onInit() {
    super.onInit();
    // NfcService.onTagDiscovered yerine Rx alanı dinlenir; böylece test
    // sayfasının geri çağırmayı sıfırlaması ana ekranı etkilemez.
    _tagWorker = ever<String>(_nfc.lastTagId, _verifyTag);
    // Yalnızca nihai STT sonuçları dinlenir; kısmi sonuçlar rota başlatmaz.
    _speechWorker = ever<SttFinalResult?>(_stt.finalResult, _onFinalSpeech);
  }

  Future<void> toggleListening() async {
    await _tts.stop();
    await _stt.toggleListening();
  }

  Future<void> toggleNfcScan() async {
    if (_nfc.isScanning.value) {
      await _nfc.stopSession();
    } else {
      await _nfc.startSession();
    }
  }

  Future<void> _verifyTag(String uid) async {
    if (uid.isEmpty) return;
    // Yeni başlangıç: eski rota ve devam eden hesaplama geçersiz.
    _clearRoute();
    locationStatus.value = LocationStatus.checking;
    currentNode.value = null;
    try {
      final node = await _repository().findByNfcId(uid);
      // Bu sırada başka bir etiket okunduysa eski sonucu yazma.
      if (uid != _nfc.lastTagId.value) return;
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

      if (node != null) await _onLocationVerified(node);
    } catch (_) {
      if (uid != _nfc.lastTagId.value) return;
      locationStatus.value = LocationStatus.error;
    }
  }

  void _onFinalSpeech(SttFinalResult? result) {
    // Aynı oturumun sonucu ikinci kez gelirse ikinci anons başlamaz.
    if (result == null || result.sessionId <= _lastSttSession) return;
    _lastSttSession = result.sessionId;
    requestRouteTo(result.text);
  }

  Future<void> requestRouteTo(String destinationText) async {
    // Asansör/merdiven seçimi bekleniyorsa ve cümle bir seçimse.
    final choice = matchTransitionChoice(destinationText, transitionOptions);
    if (choice != null) {
      await chooseTransition(choice);
      return;
    }

    final request = ++_routeRequest;
    routeLines.clear();

    final start = currentNode.value;
    if (locationStatus.value != LocationStatus.verified || start == null) {
      await _publish(
        request,
        const _RouteOutcome(RouteStatus.needsLocation, [
          RouteMessages.needsLocation,
        ]),
      );
      return;
    }

    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      start,
      destinationText: destinationText,
    );
    await _publish(request, outcome);
  }

  /// Kat değişimi için asansör veya merdiveni seçer (düğme veya ses).
  /// Rota, bu kattaki geçiş etiketine kadar hesaplanır; hedef korunur.
  Future<void> chooseTransition(TransitionOption option) async {
    final target = activeDestination.value;
    if (target == null) return;
    final request = ++_routeRequest;
    final start = currentNode.value;
    if (locationStatus.value != LocationStatus.verified || start == null) {
      // Seçim, hedef ve seçenekler korunarak doğrulanmış konum bekler.
      routeStatus.value = RouteStatus.needsLocation;
      routeLines.assignAll(const [RouteMessages.needsLocation]);
      unawaited(_speak(RouteMessages.needsLocation));
      return;
    }
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      start,
      knownDestination: target,
      transitionGroup: option.group,
    );
    await _publish(request, outcome);
  }

  /// Okunan etiket doğrulanınca: hedefse varış, değilse hedef korunarak
  /// yeni konumdan yeniden rota (kat değişimi sürüyorsa seçilen geçişle).
  Future<void> _onLocationVerified(NavigationNode node) async {
    final target = activeDestination.value;
    if (target == null) return;
    final request = ++_routeRequest; // eski hesaplamaları geçersiz kılar

    if (node.id == target.id) {
      await _publish(
        request,
        _RouteOutcome(RouteStatus.arrived, [buildArrivalMessage(target)]),
      );
      return;
    }

    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      node,
      knownDestination: target,
      transitionGroup: _transitionGroup,
    );
    await _publish(request, outcome);
  }

  /// [knownDestination] verilirse metin eşleştirmesi atlanır (yeniden rota).
  /// Hedef başka kattaysa [transitionGroup] seçilen asansör/merdivendir;
  /// verilmediyse seçenekler sunulur.
  Future<_RouteOutcome> _computeRoute(
    NavigationNode start, {
    String? destinationText,
    NavigationNode? knownDestination,
    String? transitionGroup,
  }) async {
    try {
      final repo = _repository();
      final nodes = await repo.findAll();

      final NavigationNode destination;
      if (knownDestination != null) {
        destination = knownDestination;
      } else {
        final spoken = destinationText ?? '';
        switch (matchDestination(spoken, nodes)) {
          case DestinationEmpty():
            return const _RouteOutcome(RouteStatus.emptyDestination, [
              RouteMessages.emptyDestination,
            ]);
          case DestinationNotFound():
            return _RouteOutcome(RouteStatus.notFound, [
              RouteMessages.notFound(spoken),
            ]);
          case DestinationAmbiguous(:final candidates):
            return _RouteOutcome(RouteStatus.ambiguous, [
              RouteMessages.ambiguous(spoken, candidates.length),
            ]);
          case DestinationFound(:final node):
            destination = node;
        }
      }

      if (destination.id == start.id) {
        return _RouteOutcome(RouteStatus.alreadyThere, [
          RouteMessages.alreadyThere(destination.name),
        ]);
      }

      final connections = await repo.findAllConnections();
      final planner = RoutePlanner(
        nodeIds: [for (final n in nodes) n.id!],
        connections: connections,
      );
      final nodesById = {for (final n in nodes) n.id!: n};

      if (needsFloorChange(start, destination, nodes)) {
        return _floorChangeOutcome(
          start: start,
          destination: destination,
          nodes: nodes,
          nodesById: nodesById,
          planner: planner,
          transitionGroup: transitionGroup,
        );
      }

      final route = planner.findRoute(start.id!, destination.id!);
      if (route == null || route.isEmpty) {
        return const _RouteOutcome(RouteStatus.noRoute, [
          RouteMessages.noRoute,
        ]);
      }
      final lines = canGuide(route, start)
          ? buildGuidedInstructions(
              route: route,
              nodesById: nodesById,
              start: start,
              summary: (meters, steps) =>
                  '${destination.name} için rota hazır. Toplam yaklaşık '
                  '$meters metre, $steps adım.',
              arrivalHint: arrivalHintFor(destination),
            )
          : buildRouteInstructions(
              route: route,
              nodesById: nodesById,
              destination: destination,
            );
      return _RouteOutcome(RouteStatus.found, lines, target: destination);
    } on DatabaseException {
      return const _RouteOutcome(RouteStatus.databaseError, [
        RouteMessages.databaseError,
      ]);
    } catch (_) {
      // Eksik servis kaydı, tutarsız graf verisi (ArgumentError) vb.
      return const _RouteOutcome(RouteStatus.error, [RouteMessages.error]);
    }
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
  }) {
    final found = findTransitionOptions(
      start: start,
      toFloor: destination.floor!,
      nodes: nodes,
      planner: planner,
    );
    final options = found.available;
    final chosen = options.where((o) => o.group == transitionGroup).firstOrNull;

    if (chosen == null) {
      if (options.isEmpty) {
        return _RouteOutcome(RouteStatus.noRoute, [
          found.unboundHere.isEmpty
              ? RouteMessages.noTransition(destination)
              : RouteMessages.unboundTransitions(
                  destination,
                  found.unboundHere,
                ),
        ]);
      }
      if (options.length > 1) {
        return _RouteOutcome(
          RouteStatus.chooseTransition,
          buildTransitionPrompt(destination, options),
          target: destination,
          options: options,
        );
      }
    }
    // Tek seçenek varsa o kullanılır.
    final option = chosen ?? options.single;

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
              activeDestination.value?.id == destination.id,
        ),
        target: destination,
        transitionGroup: option.group,
        floorChangeAt: start.id,
      );
    }

    final route = option.route;
    final lines = canGuide(route, start)
        ? buildGuidedInstructions(
            route: route,
            nodesById: nodesById,
            start: start,
            summary: (meters, steps) =>
                transitionRouteSummary(destination, option, meters, steps),
            arrivalHint: transitionArrivalHint,
          )
        : [
            transitionRouteSummary(
              destination,
              option,
              formatMeters(route.totalDistanceMeters),
              route.connections.length,
            ),
            ...buildRouteInstructions(
              route: route,
              nodesById: nodesById,
              destination: option.here,
            ).skip(1),
            transitionArrivalHint,
          ];
    return _RouteOutcome(
      RouteStatus.found,
      lines,
      target: destination,
      transitionGroup: option.group,
    );
  }

  /// Sonucu yalnızca hâlâ en güncel istekse yazar; önce STT'yi kapatır,
  /// sonra metnin tamamını bir kez seslendirir. Sonuçta hedef yoksa aktif
  /// hedef ve kat değişimi durumu temizlenir (varış dahil).
  Future<void> _publish(int request, _RouteOutcome outcome) async {
    if (request != _routeRequest) return;
    final lines = outcome.lines;
    routeStatus.value = outcome.status;
    routeLines.assignAll(lines);
    activeDestination.value = outcome.target;
    transitionOptions.assignAll(outcome.options);
    _transitionGroup = outcome.transitionGroup;
    _floorChangeAt = outcome.floorChangeAt;

    try {
      await _stt.stopListening();
    } catch (_) {
      // Mikrofon kapatılamasa da metin okunmaya çalışılır.
    }
    if (request != _routeRequest) return;
    unawaited(_speak(lines.join(' ')));
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.speak(text);
    } catch (_) {
      // Metin ekranda kalır; TTS hatası rota durumunu bozmaz.
    }
  }

  /// Eski rotayı ve devam eden hesaplamayı geçersiz kılar.
  void _clearRoute() {
    _routeRequest++;
    if (routeStatus.value == RouteStatus.idle && routeLines.isEmpty) return;
    routeStatus.value = RouteStatus.idle;
    routeLines.clear();
    unawaited(_tts.stop().catchError((_) {}));
  }

  NodeRepository _repository() =>
      NodeRepository(Get.find<DatabaseService>().db);

  @override
  void onClose() {
    _tagWorker?.dispose();
    _speechWorker?.dispose();
    super.onClose();
  }
}
