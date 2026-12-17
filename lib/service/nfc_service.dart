import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

/// Telefonun NFC durumu.
enum NfcState {
  /// NFC açık; etiket okunabilir.
  enabled,

  /// Telefonda NFC var ama Ayarlar'dan kapatılmış.
  disabled,

  /// Telefonda NFC donanımı yok.
  unsupported,
}

class NfcService extends GetxService with WidgetsBindingObserver {
  /// Son kontrol edilen NFC durumu. [isAvaliable] bunun `enabled` hâlidir.
  final Rx<NfcState> state = NfcState.unsupported.obs;

  final RxBool isAvaliable = false.obs;
  final RxBool isScanning = false.obs;
  final RxString lastTagId = ''.obs;

  /// Her etiket okunuşunda artar. Aynı etiket tekrar okutulduğunda
  /// [lastTagId] değişmez; dinleyiciler bu sayacı izler.
  final RxInt tagReadCount = 0.obs;

  /// Aynı etiket bu süre içinde tekrar okunursa yok sayılır: telefon,
  /// kart üzerinde tutulurken aynı etiketi art arda birkaç kez algılayıp
  /// anonsu kesik kesik yeniden başlatabiliyor.
  static const repeatWindow = Duration(seconds: 2);

  /// NFC'nin Ayarlar'dan açılıp kapatılmasını yakalamak için kontrol aralığı.
  static const pollInterval = Duration(seconds: 2);

  /// Testlerde zamanı ilerletmek için değiştirilebilir.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  DateTime? _lastReadAt;
  final RxString loggingMessage = 'NFC kontrol ediliyor...'.obs;

  void Function(String tagId)? onTagDiscovered;

  Timer? _pollTimer;

  /// Uygulama taramayı istiyor mu? NFC kapalıyken istenen tarama, NFC
  /// açılınca kendiliğinden başlar.
  bool _wantScanning = false;

  /// Üst üste kontrol yapılmasını engeller.
  bool _checking = false;

  Future<NfcService> init() async {
    WidgetsBinding.instance.addObserver(this);
    await refreshAvailability();
    _startPolling();
    return this;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => _poll());
  }

  /// Uygulama arka plandayken kontrol durur; öne gelince yeniden başlar.
  /// Taramanın yeniden başlatılması ve sesli bildirim `HomeController`'dadır.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      _startPolling();
    } else if (lifecycle == AppLifecycleState.paused) {
      _pollTimer?.cancel();
    }
  }

  /// Uygulama açıkken NFC Ayarlar'dan açılıp kapatılabilir: durum güncellenir;
  /// tarama istenmişse ve NFC açıldıysa oturum başlatılır.
  Future<void> _poll() async {
    if (_checking) return;
    _checking = true;
    try {
      final now = await refreshAvailability();
      if (now == NfcState.enabled && _wantScanning && !isScanning.value) {
        await _beginSession();
      }
    } finally {
      _checking = false;
    }
  }

  /// NFC durumunu yeniden sorar (ör. kullanıcı Ayarlar'dan açıp
  /// uygulamaya döndüğünde) ve [state] / [isAvaliable] alanlarını günceller.
  Future<NfcState> refreshAvailability() async {
    NfcState next;
    try {
      next = switch (await NfcManager.instance.checkAvailability()) {
        NfcAvailability.enabled => NfcState.enabled,
        NfcAvailability.disabled => NfcState.disabled,
        NfcAvailability.unsupported => NfcState.unsupported,
      };
    } catch (_) {
      next = NfcState.unsupported;
    }
    applyState(next);
    return next;
  }

  /// [state] ve [isAvaliable] alanlarını birlikte günceller.
  @protected
  void applyState(NfcState next) {
    state.value = next;
    isAvaliable.value = next == NfcState.enabled;
    if (next != NfcState.enabled) {
      isScanning.value = false;
    } else if (isScanning.value) {
      return; // "NFC etiketi bekleniyor" mesajı korunur.
    }
    loggingMessage.value = switch (next) {
      NfcState.enabled => 'NFC Hazır',
      NfcState.disabled => 'NFC kapalı',
      NfcState.unsupported => 'Bu telefonda NFC yok',
    };
  }

  /// Taramayı başlatır. NFC şu an kapalıysa istek saklanır; NFC açılınca
  /// tarama kendiliğinden başlar.
  Future<void> startSession() async {
    _wantScanning = true;
    if (!isAvaliable.value || isScanning.value) return;
    await _beginSession();
  }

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
          if (id != null && id.isNotEmpty) reportTag(id);
        },
      );
    } catch (e) {
      isScanning.value = false;
      loggingMessage.value = 'NFC taraması başlatılamadı';
      if (kDebugMode) debugPrint('[NFC] Tarama başlatılamadı: $e');
    }
  }

  /// Okunan etiketi yayınlar. Testlerde donanım yerine çağrılır.
  ///
  /// Aynı etiket [repeatWindow] içinde yeniden okunursa yok sayılır (kart
  /// hâlâ telefonun üzerinde). Kart çekilip yeniden okutulursa yeniden
  /// yayınlanır: konum yeniden doğrulanır ve talimat yeniden verilir (ör.
  /// kat değişmeden aynı geçiş etiketi).
  void reportTag(String id) {
    if (id.isEmpty) return;
    final now = clock();
    final last = _lastReadAt;
    _lastReadAt = now;
    if (id == lastTagId.value &&
        last != null &&
        now.difference(last) < repeatWindow) {
      // Kart hâlâ telefonun üzerinde: süre her okumada yenilenir, böylece
      // kart çekilip yeniden okutulana kadar tekrar anons yapılmaz.
      return;
    }
    lastTagId.value = id;
    loggingMessage.value = 'Okunan Etiket: $id';
    tagReadCount.value++;
    onTagDiscovered?.call(id);
  }

  /// [reportTag] ile aynıdır; eski çağrılar için korunur.
  void handleTagId(String id) => reportTag(id);

  String? _extractTagId(NfcTag tag) {
    final androidTag = NfcTagAndroid.from(tag);
    if (androidTag != null) {
      return formatNfcUid(androidTag.id);
    }
    return null;
  }

  Future<void> stopSession() async {
    _wantScanning = false;
    if (!isScanning.value) return;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // Oturum zaten düşmüş olabilir (NFC kapatıldı); sorun değil.
    }
    isScanning.value = false;
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    stopSession();
    super.onClose();
  }
}

/// Etiketin donanım UID baytlarını veritabanında aranan biçime çevirir:
/// büyük harfli, iki nokta ile ayrılmış hex (ör. `04:A1:2B:9C:11:00:80`).
String formatNfcUid(List<int> bytes) {
  return bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(':');
}
