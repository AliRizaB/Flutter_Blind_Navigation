import 'package:flutter/foundation.dart';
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

class NfcService extends GetxService {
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

  /// Testlerde zamanı ilerletmek için değiştirilebilir.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  DateTime? _lastReadAt;
  final RxString loggingMessage = 'NFC kontrol ediliyor...'.obs;

  void Function(String tagId)? onTagDiscovered;

  Future<NfcService> init() async {
    await refreshAvailability();
    return this;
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
    if (next != NfcState.enabled) isScanning.value = false;
    loggingMessage.value = switch (next) {
      NfcState.enabled => 'NFC Hazır',
      NfcState.disabled => 'NFC kapalı',
      NfcState.unsupported => 'Bu telefonda NFC yok',
    };
  }

  Future<void> startSession() async {
    if (!isAvaliable.value || isScanning.value) return;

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
  void reportTag(String id) {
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

  String? _extractTagId(NfcTag tag) {
    final androidTag = NfcTagAndroid.from(tag);
    if (androidTag != null) {
      return formatNfcUid(androidTag.id);
    }
    return null;
  }

  Future<void> stopSession() async {
    if (!isScanning.value) return;
    await NfcManager.instance.stopSession();
    isScanning.value = false;
  }

  @override
  void onClose() {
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
