import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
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

  /// Rota bulundu; tarif ekranda ve seslendirildi.
  found,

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
}

typedef _RouteOutcome = (RouteStatus, List<String>, NavigationNode?);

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
  final Rxn<NavigationNode> activeDestination = Rxn<NavigationNode>();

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
        debugPrint(
          node == null
              ? '[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: $uid'
              : '[NFC] Etiket UID: $uid → ${node.name} '
                    '(node_id: ${node.id})',
        );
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
    final request = ++_routeRequest;
    routeLines.clear();

    final startId = currentNode.value?.id;
    if (locationStatus.value != LocationStatus.verified || startId == null) {
      await _publish(request, RouteStatus.needsLocation, const [
        RouteMessages.needsLocation,
      ]);
      return;
    }

    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(
      startId,
      destinationText: destinationText,
    );
    await _publish(request, outcome.$1, outcome.$2, target: outcome.$3);
  }

  /// Okunan etiket doğrulanınca: hedefse varış, değilse hedefe yeni
  /// konumdan yeniden rota.
  Future<void> _onLocationVerified(NavigationNode node) async {
    final target = activeDestination.value;
    if (target == null) return;

    if (node.id == target.id) {
      final request = ++_routeRequest; // eski hesaplamaları geçersiz kılar
      await _publish(request, RouteStatus.arrived, [
        buildArrivalMessage(target),
      ]);
      return;
    }

    final startId = node.id;
    if (startId == null) return;
    await _rerouteTo(target, startId);
  }

  Future<void> _rerouteTo(NavigationNode target, int startId) async {
    final request = ++_routeRequest;
    routeStatus.value = RouteStatus.processing;
    final outcome = await _computeRoute(startId, knownDestination: target);
    await _publish(request, outcome.$1, outcome.$2, target: outcome.$3);
  }

  /// [knownDestination] verilirse metin eşleştirmesi atlanır (yeniden rota).
  Future<_RouteOutcome> _computeRoute(
    int startId, {
    String? destinationText,
    NavigationNode? knownDestination,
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
            return (
              RouteStatus.emptyDestination,
              [RouteMessages.emptyDestination],
              null,
            );
          case DestinationNotFound():
            return (
              RouteStatus.notFound,
              [RouteMessages.notFound(spoken)],
              null,
            );
          case DestinationAmbiguous(:final candidates):
            return (
              RouteStatus.ambiguous,
              [RouteMessages.ambiguous(spoken, candidates.length)],
              null,
            );
          case DestinationFound(:final node):
            destination = node;
        }
      }

      if (destination.id == startId) {
        return (
          RouteStatus.alreadyThere,
          [RouteMessages.alreadyThere(destination.name)],
          null,
        );
      }

      final connections = await repo.findAllConnections();
      final planner = RoutePlanner(
        nodeIds: [for (final n in nodes) n.id!],
        connections: connections,
      );
      final route = planner.findRoute(startId, destination.id!);
      if (route == null || route.isEmpty) {
        return (RouteStatus.noRoute, [RouteMessages.noRoute], null);
      }
      return (
        RouteStatus.found,
        buildRouteInstructions(
          route: route,
          nodesById: {for (final n in nodes) n.id!: n},
          destination: destination,
        ),
        destination,
      );
    } on DatabaseException {
      return (RouteStatus.databaseError, [RouteMessages.databaseError], null);
    } catch (_) {
      // Eksik servis kaydı, tutarsız graf verisi (ArgumentError) vb.
      return (RouteStatus.error, [RouteMessages.error], null);
    }
  }

  /// Sonucu yalnızca hâlâ en güncel istekse yazar; önce STT'yi kapatır,
  /// sonra metnin tamamını bir kez seslendirir. [target] yalnızca rota
  /// bulunduysa verilir; aksi hâlde aktif hedef temizlenir (varış dahil).
  Future<void> _publish(
    int request,
    RouteStatus status,
    List<String> lines, {
    NavigationNode? target,
  }) async {
    if (request != _routeRequest) return;
    routeStatus.value = status;
    routeLines.assignAll(lines);
    activeDestination.value = target;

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
