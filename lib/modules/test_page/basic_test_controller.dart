import 'package:flutter/widgets.dart';
import 'package:flutter_blind_navigation/debug/graph_listing.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:get/get.dart';

class BasicTestController extends GetxController {
  final TtsService _tts = Get.find<TtsService>();
  RxString textToSpeak = 'HATA'.obs;

  final SttService stt = Get.find<SttService>();
  RxBool get isListening => stt.isListening;
  RxString get textRecognized => stt.recognizedText;
  RxString get statusMessage => stt.statusMessage;

  final NfcService nfcService = Get.find<NfcService>();
  RxString get readedNfcId => nfcService.lastTagId;
  RxBool get isScanning => nfcService.isScanning;

  Future<void> speakText() async {
    if (stt.isListening.value) {
      await stt.stopListening();
    }
    _tts.speak(textToSpeak.value);
  }

  Future<void> listenText() async {
    await _tts.stop();
    await stt.toggleListening();
  }

  Future<void> scanNfc() async {
    if (isScanning.value) {
      await nfcService.stopSession();
      return;
    }
    await nfcService.startSession();
  }

  /// Sesli komut düğmeleri: söylenecek cümle ve düğme etiketi. Cümle,
  /// mikrofondan gelmiş gibi ana ekranın akışına verilir.
  static const voiceCommands = <(String, String)>[
    ('Neredeyim', 'Neredeyim?'),
    ('Tekrar et', 'Tekrar et'),
    ('Ne kadar kaldı', 'Ne kadar kaldı?'),
    ('Hangi odalar var', 'Hangi odalar var?'),
    ('Tüm yolu söyle', 'Tüm yolu söyle'),
    ('Talimat', 'Talimat'),
    ('Tamam (sonraki)', 'Tamam'),
    ('Önceki adım', 'Önceki adım'),
    ('Daha yavaş', 'Daha yavaş konuş'),
    ('Daha hızlı', 'Daha hızlı konuş'),
    ('Normal hız', 'Normal hızda konuş'),
    ('Adımım 65 cm', 'Adımım 65 santim'),
    ('Kayboldum', 'Kayboldum'),
    ('Adım bul', 'Adım bul'),
    ('Evet', 'Evet'),
    ('Hayır', 'Hayır'),
    ('Asansör', 'Asansör'),
    ('Merdiven', 'Merdiven'),
  ];

  HomeController get _home => Get.find<HomeController>();

  /// Serbest komut/hedef metni.
  final commandInput = TextEditingController();

  /// Kutudaki metni gönderir ve kutuyu temizler.
  Future<void> sendTypedCommand() async {
    final text = commandInput.text;
    commandInput.clear();
    await sendCommand(text);
  }

  /// "Adım verisi": ana ekran akışının anlık durumu.
  final RxList<String> stepData = <String>[].obs;

  /// [text]'i mikrofondan duyulmuş gibi işler, sonra adım verisini yeniler.
  Future<void> sendCommand(String text) async {
    if (text.trim().isEmpty) return;
    await _home.handleSpeech(text);
    refreshStepData();
  }

  void refreshStepData() {
    final ready = Get.isRegistered<HomeController>();
    if (ready) {
      shortStepLimit.value = _home.shortStepLimit;
      hereId.value = _home.hasLocation ? _home.currentNode.value?.id : null;
      targetId.value = _home.destination.value?.id;
      routeIds.assignAll(_home.routeNodeIds);
    }
    stepData.assignAll(
      ready ? _home.debugSnapshot() : ['Ana ekran henüz açılmadı.'],
    );
  }

  /// Kısa talimat sınırı (adım): bu kadar ya da daha kısa talimatlar onay
  /// beklenmeden sonrakiyle okunur. Yalnızca pilot denemesi içindir;
  /// kaydedilmez, uygulama yeniden açılınca sabit değere döner.
  final RxInt shortStepLimit = shortStepMaxSteps.obs;

  /// Sınırı [delta] kadar değiştirir (0 ile
  /// [HomeController.maxShortStepLimit] arası) ve adım verisini yeniler.
  void changeShortStepLimit(int delta) {
    if (!Get.isRegistered<HomeController>()) return;
    _home.shortStepLimit = _home.shortStepLimit + delta;
    refreshStepData();
  }

  /// Sınırı sabit varsayılana ([shortStepMaxSteps]) döndürür.
  void resetShortStepLimit() {
    if (!Get.isRegistered<HomeController>()) return;
    _home.shortStepLimit = shortStepMaxSteps;
    refreshStepData();
  }

  /// Veritabanındaki noktalar (kata göre) ve bağlantılar.
  final RxString graphSummary = ''.obs;
  final RxMap<String, List<String>> nodeLinesByFloor =
      <String, List<String>>{}.obs;
  final RxList<String> connectionLines = <String>[].obs;

  /// Harita: veritabanındaki noktalar ve yönlü bağlantılar.
  final RxList<NavigationNode> mapNodes = <NavigationNode>[].obs;
  final RxList<NodeConnections> mapConnections = <NodeConnections>[].obs;

  /// Ana ekranın konumu, hedefi ve rotadaki noktalar (haritada vurgulanır).
  final Rxn<int> hereId = Rxn<int>();
  final Rxn<int> targetId = Rxn<int>();
  final RxSet<int> routeIds = <int>{}.obs;

  /// Kartsız rota denemesinde seçilen konum ve hedef.
  final Rxn<NavigationNode> simStart = Rxn<NavigationNode>();
  final Rxn<NavigationNode> simTarget = Rxn<NavigationNode>();

  /// Konum veya hedef olarak seçilebilen noktalar (ara noktalar hariç).
  List<NavigationNode> get places => [
    for (final n in mapNodes)
      if (!n.isWaypoint) n,
  ];

  /// Kart okutmadan konumu [node] yapar; hedef varsa rota yeniden hesaplanır.
  Future<void> debugLocate(NavigationNode node) async {
    if (!Get.isRegistered<HomeController>()) return;
    simStart.value = node;
    await _home.debugSetLocation(node);
    refreshStepData();
  }

  /// [node]'a rota ister (listeden seçilmiş gibi; onay sorulmaz).
  Future<void> debugGoTo(NavigationNode node) async {
    if (!Get.isRegistered<HomeController>()) return;
    simTarget.value = node;
    await _home.selectDestination(node);
    refreshStepData();
  }

  /// "Neredesiniz?" ve "Nereye?" seçimleriyle rotayı kartsız dener.
  Future<void> runSimulation() async {
    final start = simStart.value;
    final target = simTarget.value;
    if (start == null || target == null) return;
    await debugLocate(start);
    await debugGoTo(target);
  }

  /// Noktaları ve bağlantıları veritabanından yeniden okur.
  Future<void> loadGraph() async {
    try {
      final repo = NodeRepository(Get.find<DatabaseService>().db);
      final nodes = await repo.findAll();
      final connections = await repo.findAllConnections();
      final byId = {for (final n in nodes) n.id!: n};
      mapNodes.assignAll(nodes);
      mapConnections.assignAll(connections);
      graphSummary.value = describeGraphSummary(nodes, connections);
      nodeLinesByFloor.assignAll({
        for (final MapEntry(key: floor, value: list) in nodesByFloor(
          nodes,
        ).entries)
          floor == null
              ? 'Kat yok'
              : '$floor. kat ${floor == 0 ? '(zemin)' : ''}'.trim(): [
            for (final n in list) describeNode(n),
          ],
      });
      connectionLines.assignAll([
        for (final c in connections) describeConnection(c, byId),
      ]);
    } catch (e) {
      graphSummary.value = 'Veritabanı okunamadı: $e';
      nodeLinesByFloor.clear();
      connectionLines.clear();
      mapNodes.clear();
      mapConnections.clear();
    }
  }

  @override
  void onReady() {
    super.onReady();
    refreshStepData();
    loadGraph();
  }

  @override
  void onClose() {
    commandInput.dispose();
    nfcService.onTagDiscovered = null;
    super.onClose();
  }
}
