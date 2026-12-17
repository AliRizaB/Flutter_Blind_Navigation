import 'package:flutter/widgets.dart';
import 'package:flutter_blind_navigation/debug/graph_listing.dart';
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
    stepData.assignAll(
      Get.isRegistered<HomeController>()
          ? _home.debugSnapshot()
          : ['Ana ekran henüz açılmadı.'],
    );
  }

  /// Veritabanındaki noktalar (kata göre) ve bağlantılar.
  final RxString graphSummary = ''.obs;
  final RxMap<String, List<String>> nodeLinesByFloor =
      <String, List<String>>{}.obs;
  final RxList<String> connectionLines = <String>[].obs;

  /// Noktaları ve bağlantıları veritabanından yeniden okur.
  Future<void> loadGraph() async {
    try {
      final repo = NodeRepository(Get.find<DatabaseService>().db);
      final nodes = await repo.findAll();
      final connections = await repo.findAllConnections();
      final byId = {for (final n in nodes) n.id!: n};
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
