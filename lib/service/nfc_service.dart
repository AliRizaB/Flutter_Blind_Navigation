import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

class NfcService extends GetxService with WidgetsBindingObserver {
  final RxBool isAvaliable = false.obs;
  final RxBool isScanning = false.obs;
  final RxString lastTagId = ''.obs;
  final RxString loggingMessage = 'NFC kontrol ediliyor...'.obs;

  void Function(String tagId)? onTagDiscovered;

  Timer? _pollTimer;
  bool _wantScanning = false; // Kullanıcı/uygulama taramayı istiyor mu?
  bool _checking = false;     // Üst üste çalışmayı engeller

  Future<NfcService> init() async {
    WidgetsBinding.instance.addObserver(this);
    await _refresh();
    _startPolling();
    return this;
  }

  // ---- Dışarıya açık API ----

  Future<void> startSession() async {
    _wantScanning = true;
    await _refresh();
  }

  Future<void> stopSession() async {
    _wantScanning = false;
    await _stopInternal();
  }

  // ---- Durum takibi ----

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Ayarlardan NFC açılıp dönülmüş olabilir; oturumu temiz başlat.
      _stopInternal().then((_) => _refresh());
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _pollTimer?.cancel();
      _stopInternal(); // _wantScanning korunur, resume'da devam eder
    }
  }

  Future<void> _refresh() async {
    if (_checking) return;
    _checking = true;
    try {
      final availability = await NfcManager.instance.checkAvailability();
      final enabled = availability == NfcAvailability.enabled;
      isAvaliable.value = enabled;

      if (!enabled) {
        loggingMessage.value = 'NFC kapalı veya desteklenmiyor';
        if (isScanning.value) await _stopInternal(); // bayat isScanning'i temizle
        return;
      }

      if (_wantScanning && !isScanning.value) {
        await _beginSession();
      } else if (!isScanning.value) {
        loggingMessage.value = 'NFC Hazır';
      }
    } catch (e) {
      loggingMessage.value = 'NFC kontrol hatası: $e';
    } finally {
      _checking = false;
    }
  }

  // ---- Oturum ----

  Future<void> _beginSession() async {
    isScanning.value = true;
    loggingMessage.value = 'NFC etiketi bekleniyor';
    try {
      await NfcManager.instance.startSession(
        pollingOptions: {
          // TODO: Hangi NFC tagi kullanıyorsak bunun etiketini buraya yaz
          NfcPollingOption.iso14443,
        },
        onDiscovered: (NfcTag tag) async {
          final id = _extractTagId(tag);
          if (id != null) handleTagId(id);
        },
      );
    } catch (e) {
      isScanning.value = false;
      loggingMessage.value = 'NFC oturumu başlatılamadı: $e';
    }
  }

  /// Okunan etiketi yayınlar. Aynı etiket art arda okunsa da yayınlanır
  /// (`trigger`): kullanıcı etiketi tekrar okutunca konum yeniden doğrulanır
  /// ve talimat yeniden verilir (ör. kat değişmeden aynı geçiş etiketi).
  void handleTagId(String id) {
    if (id.isEmpty) return;
    lastTagId.trigger(id);
    loggingMessage.value = 'Okunan Etiket: $id';
    onTagDiscovered?.call(id);
  }

  Future<void> _stopInternal() async {
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // Oturum zaten düşmüş olabilir (NFC kapatıldı); sorun değil.
    }
    isScanning.value = false;
  }

  String? _extractTagId(NfcTag tag) {
    final androidTag = NfcTagAndroid.from(tag);
    if (androidTag != null) return _bytesToHex(androidTag.id);
    return null;
  }

  String _bytesToHex(Uint8List bytes) => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(':');

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _stopInternal();
    super.onClose();
  }
}