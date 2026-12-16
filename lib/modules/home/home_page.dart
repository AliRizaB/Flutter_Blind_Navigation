import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_page.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Dijital Kampüs Asistanı ana ekranı (gereksinim belgesi, sayfa 12).
///
/// Odak sırası yukarıdan aşağıya: başlık → Manuel Konum Seç → mikrofon →
/// duyulan metin → rota (varsa) → NFC durumu → NFC düğmesi.
class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: const [
                _Header(),
                SizedBox(height: 20),
                _ManualLocationCard(),
                SizedBox(height: 32),
                _MicSection(),
                SizedBox(height: 32),
                _RouteCard(),
                _NfcCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dijital Kampüs Asistanı',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'İç Mekân Navigasyonu',
                  style: text.titleSmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (kDebugMode)
          IconButton(
            tooltip: 'Paket test ekranı (geliştirici)',
            iconSize: 28,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const BasicTestPage()),
            ),
          ),
      ],
    );
  }
}

/// Hedef/konum seçimi henüz bağlı değil; kart bunu açıkça söyler ve
/// devre dışı bir düğme olarak duyurulur.
class _ManualLocationCard extends StatelessWidget {
  const _ManualLocationCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      enabled: false,
      label: 'Manuel Konum Seç',
      hint: 'Henüz kullanılamıyor. Bu özellik sonraki sürümde eklenecek.',
      excludeSemantics: true,
      child: Card(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.keyboard_alt_outlined,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manuel Konum Seç',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule,
                            size: 18,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Henüz kullanılamıyor',
                              style: text.bodyMedium?.copyWith(
                                color: AppColors.warning,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.lock_outline, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dokunarak başlatılan / durdurulan sesli hedef girişi (SttService).
class _MicSection extends GetView<HomeController> {
  const _MicSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Obx(() {
      final available = controller.sttAvailable.value;
      final listening = controller.isListening.value;
      final heard = controller.recognizedText.value;

      final String label;
      final String hint;
      if (!available) {
        label = 'Ses tanıma kullanılamıyor';
        hint = 'Mikrofon izni veya Türkçe konuşma tanıma gerekli.';
      } else if (listening) {
        label = 'Dinlemeyi durdur';
        hint = 'Dinleniyor. Durdurmak için dokunun.';
      } else {
        label = 'Hedefi söyle';
        hint = 'Dokunun ve gitmek istediğiniz yeri söyleyin.';
      }

      return Column(
        children: [
          Semantics(
            container: true,
            button: true,
            enabled: available,
            focusable: available,
            label: label,
            hint: hint,
            excludeSemantics: true,
            onTap: available ? controller.toggleListening : null,
            child: InkWell(
              onTap: available ? controller.toggleListening : null,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Container(
                      width: 168,
                      height: 168,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFBFE7EB),
                        border: Border.all(
                          color: listening
                              ? AppColors.petrol
                              : Colors.transparent,
                          width: 4,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 128,
                        height: 128,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: available
                              ? AppColors.petrol
                              : AppColors.textSecondary,
                        ),
                        child: Icon(
                          !available
                              ? Icons.mic_off
                              : listening
                              ? Icons.stop_rounded
                              : Icons.mic,
                          size: 56,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              !available
                  ? 'Mikrofon izni veya Türkçe konuşma tanıma gerekli.'
                  : listening
                  ? (heard.isEmpty ? 'Dinleniyor…' : 'Duyulan: $heard')
                  : (heard.isEmpty
                        ? 'Dokunun ve gitmek istediğiniz yeri söyleyin.'
                        : 'Duyulan: $heard'),
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ],
      );
    });
  }
}

/// Sesli hedefin sonucu: durum/özet satırı (değişince TalkBack okur) ve
/// rota bulunduysa numaralı adımlar. Gösterilen metin, seslendirilen
/// metnin aynısıdır. Henüz hedef istenmediyse yer kaplamaz.
class _RouteCard extends GetView<HomeController> {
  const _RouteCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Obx(() {
      final status = controller.routeStatus.value;
      final lines = controller.routeLines.toList();
      if (status == RouteStatus.idle) return const SizedBox.shrink();

      final processing = status == RouteStatus.processing;
      final summary = processing
          ? 'Rota hesaplanıyor…'
          : (lines.isEmpty ? '' : lines.first);
      final steps = processing ? const <String>[] : lines.skip(1);
      final options = status == RouteStatus.chooseTransition
          ? controller.transitionOptions.toList()
          : const <TransitionOption>[];
      final (icon, color) = switch (status) {
        RouteStatus.idle || RouteStatus.processing => (
          Icons.hourglass_top,
          AppColors.textSecondary,
        ),
        RouteStatus.found => (Icons.directions_walk, AppColors.success),
        RouteStatus.chooseTransition => (Icons.alt_route, AppColors.warning),
        RouteStatus.changeFloor => (Icons.swap_vert, AppColors.success),
        RouteStatus.arrived => (Icons.check_circle, AppColors.success),
        RouteStatus.alreadyThere => (Icons.flag_outlined, AppColors.success),
        RouteStatus.needsLocation => (Icons.nfc, AppColors.warning),
        RouteStatus.emptyDestination ||
        RouteStatus.notFound ||
        RouteStatus.ambiguous => (Icons.help_outline, AppColors.warning),
        RouteStatus.noRoute => (Icons.wrong_location, AppColors.warning),
        RouteStatus.databaseError ||
        RouteStatus.error => (Icons.error_outline, AppColors.error),
      };

      return Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Rota',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _StatusRow(_Status(icon, color, summary)),
                for (final step in steps) ...[
                  const SizedBox(height: 8),
                  Text(
                    step,
                    style: text.bodyLarge?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
                for (final option in options) ...[
                  const SizedBox(height: 12),
                  _TransitionButton(option),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Kat değişimi için asansör/merdiven seçim düğmesi. Sesle "asansör" veya
/// "merdiven" demekle aynı işi yapar.
class _TransitionButton extends GetView<HomeController> {
  final TransitionOption option;

  const _TransitionButton(this.option);

  @override
  Widget build(BuildContext context) {
    final distance = option.route.isEmpty
        ? 'bulunduğunuz yer'
        : 'yaklaşık ${formatMeters(option.route.totalDistanceMeters)} metre';
    final label = '${option.label} ile git';
    return Semantics(
      button: true,
      label: label,
      hint: '${option.here.name}, $distance.',
      excludeSemantics: true,
      onTap: () => controller.chooseTransition(option),
      child: FilledButton.icon(
        onPressed: () => controller.chooseTransition(option),
        icon: Icon(
          option.kind == NodeKind.elevator ? Icons.elevator : Icons.stairs,
        ),
        label: Text('$label ($distance)', textAlign: TextAlign.center),
      ),
    );
  }
}

/// NFC tarama durumu, okunan UID ve konum doğrulaması ayrı satırlarda.
class _NfcCard extends GetView<HomeController> {
  const _NfcCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Obx(() {
          final available = controller.nfcAvailable.value;
          final scanning = controller.isScanning.value;
          final uid = controller.lastTagId.value;
          final status = controller.locationStatus.value;
          final node = controller.currentNode.value;

          final scan = !available
              ? const _Status(
                  Icons.portable_wifi_off,
                  AppColors.error,
                  'NFC kapalı veya desteklenmiyor',
                )
              : scanning
              ? const _Status(
                  Icons.nfc,
                  AppColors.success,
                  'NFC taraması açık: etiket bekleniyor',
                )
              : const _Status(
                  Icons.pause_circle_outline,
                  AppColors.textSecondary,
                  'NFC taraması kapalı',
                );

          final tag = uid.isEmpty
              ? const _Status(
                  Icons.label_off_outlined,
                  AppColors.textSecondary,
                  'Henüz etiket okunmadı',
                )
              : _Status(
                  Icons.label_outline,
                  AppColors.textPrimary,
                  'Okunan etiket: $uid',
                );

          final location = switch (status) {
            LocationStatus.none => const _Status(
              Icons.location_off_outlined,
              AppColors.warning,
              'Konum doğrulanmadı',
            ),
            LocationStatus.checking => const _Status(
              Icons.hourglass_top,
              AppColors.textSecondary,
              'Konum kontrol ediliyor…',
            ),
            LocationStatus.verified => _Status(
              Icons.check_circle_outline,
              AppColors.success,
              'Konum doğrulandı: ${node?.name ?? ''}',
            ),
            LocationStatus.unknownTag => const _Status(
              Icons.error_outline,
              AppColors.warning,
              'Konum doğrulanmadı: bu etiket kayıtlı değil',
            ),
            LocationStatus.error => const _Status(
              Icons.error_outline,
              AppColors.error,
              'Konum doğrulanmadı: veritabanı okunamadı',
            ),
          };

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'NFC ile konum',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _StatusRow(scan),
              const SizedBox(height: 8),
              _StatusRow(tag),
              const SizedBox(height: 8),
              _StatusRow(location),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: available ? controller.toggleNfcScan : null,
                icon: Icon(scanning ? Icons.stop_circle_outlined : Icons.nfc),
                label: Text(
                  scanning ? 'NFC taramasını durdur' : 'NFC taramasını başlat',
                  textAlign: TextAlign.center,
                ),
              ),
              if (available && !scanning) ...[
                const SizedBox(height: 8),
                Text(
                  'Taramayı başlattıktan sonra telefonunuzun arka üst kısmını '
                  'en yakın etikete yaklaştırın.',
                  style: text.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          );
        }),
      ),
    );
  }
}

class _Status {
  final IconData icon;
  final Color color;
  final String text;

  const _Status(this.icon, this.color, this.text);
}

/// Simge + metin; durum yalnızca renkle verilmez. Değişince TalkBack okur.
class _StatusRow extends StatelessWidget {
  final _Status status;

  const _StatusRow(this.status);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: status.text,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(status.icon, color: status.color, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              status.text,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
