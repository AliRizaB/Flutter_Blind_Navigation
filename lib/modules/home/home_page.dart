import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/modules/home/home_layouts.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_page.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Dijital Kampüs Asistanı ana ekranı (gereksinim belgesi, sayfa 12).
///
/// Ekrandaki sıra yukarıdan aşağıya: başlık → Listeden hedef seç → Konumumu
/// listeden seç → mikrofon → duyulan metin → NFC durumu → NFC düğmesi → rota
/// (varsa).
///
/// TalkBack okuma sırası ise kullanım sıklığına göredir: mikrofon → rota →
/// NFC → başlık → Listeden hedef seç → Konumumu listeden seç → (debug
/// derlemesinde) geliştirici düğmesi. Uygulama açılınca TalkBack odağı
/// mikrofondadır; çift dokunmak dinlemeyi başlatır. Sıra
/// `test/accessibility/accessibility_test.dart` ile denetlenir.
///
/// TalkBack kapalıyken ekranın boş bir yerine çift dokunmak da dinlemeyi
/// başlatır (düğmeyi aramadan).
///
/// Değişen metinler "canlı bölge" (liveRegion) değildir: uygulama zaten
/// kendi sesiyle okur; TalkBack ayrıca okursa iki ses çakışır ve mikrofon
/// TalkBack'i duyar.
///
/// Düğmelerin yeri sabittir: boyu değişebilen rota kartı en alttadır ve
/// duyulan metin sabit yükseklikte bir alanda gösterilir; böylece STT
/// hatası veya yeni rota mikrofon/NFC düğmesini kaydırmaz.
///
/// v9: düzen ([HomeLayout]) geliştirici ekranından seçilir: A bu klasik
/// ekran, B ve C kaydırmasız tek sayfa düzenleridir ([BigMicLayout],
/// [QuadrantLayout]). Yolculukta üç düzende de ekranı kaplayan adım ekranı
/// ([StepPanel]) açılır; geri tuşu onu kapatır.
class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final layout = controller.layout.value;
      final panel = controller.stepPanelOpen.value;
      final choice =
          layout == HomeLayout.quadrants &&
          hasPendingChoice(
            controller.routeStatus.value,
            controller.transitionOptions.toList(),
          );
      return PopScope(
        canPop: !panel,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && controller.stepPanelOpen.value) {
            controller.closeStepPanel();
          }
        },
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: switch (layout) {
                        HomeLayout.classic => const _ClassicBody(),
                        HomeLayout.bigMic => const BigMicLayout(),
                        HomeLayout.quadrants => const QuadrantLayout(),
                      },
                    ),
                  ),
                ),
                if (kDebugMode && layout != HomeLayout.classic && !panel)
                  // En sonda okunur: sıra anahtarı olmayan bir düğme
                  // düzenin okuma sırasını bozar (durum şeridi başa geçer).
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Semantics(
                      sortKey: const OrdinalSortKey(_debugOrder),
                      child: const _DebugButton(),
                    ),
                  ),
                if (choice && !panel)
                  const Positioned.fill(child: ChoicePanel()),
                if (panel) const Positioned.fill(child: StepPanel()),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Geliştirici düğmesinin okuma sırası: her şeyden sonra.
const double _debugOrder = 100;

/// Düzen A: v8'e kadarki kaydırılan ekran.
class _ClassicBody extends GetView<HomeController> {
  const _ClassicBody();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onDoubleTap: () {
        if (controller.sttAvailable.value) controller.toggleListening();
      },
      // ListView değil: ListView her öğeyi ayrı bir anlamsal düğüme sarar
      // (o zaman _Ordered'ın okuma sırası anahtarı etkisiz kalır) ve ekran
      // dışındaki öğeleri kurmaz (büyük yazıda mikrofon TalkBack'e
      // görünmez). İçerik kısa; hepsi her zaman kurulur.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(),
            SizedBox(height: 20),
            _Ordered(4, _ListCard.destination()),
            SizedBox(height: 12),
            _Ordered(5, _ListCard.location()),
            SizedBox(height: 32),
            _Ordered(0, _MicSection()),
            SizedBox(height: 32),
            _Ordered(2, _NfcCard()),
            _Ordered(1, _RouteCard()),
          ],
        ),
      ),
    );
  }
}

/// Geliştirici ekranı düğmesi (yalnızca debug derlemesinde).
class _DebugButton extends StatelessWidget {
  const _DebugButton();

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: l10n.debugTooltip,
    iconSize: 28,
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    icon: const Icon(Icons.bug_report_outlined),
    onPressed: () => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const BasicTestPage())),
  );
}

/// TalkBack okuma sırasını ekrandaki yerden bağımsız belirler.
class _Ordered extends StatelessWidget {
  final double order;
  final Widget child;

  const _Ordered(this.order, this.child);

  @override
  Widget build(BuildContext context) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );
}

/// Başlık ve (debug) geliştirici düğmesi. İkisi ayrı okuma sırası
/// anahtarı taşır; geliştirici düğmesi kullanıcı düğmelerinden sonra okunur.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _Ordered(
            3,
            Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.appTitle,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.appSubtitle,
                    style: text.titleSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (kDebugMode) const _Ordered(_debugOrder, _DebugButton()),
      ],
    );
  }
}

/// Mikrofon kullanmadan seçim kartı; dokununca kayıtlı yerlerin listesi
/// açılır ([PlacePickerPage]). İki ayrı kart: "Listeden hedef seç" seçilen
/// yere rota hesaplar; "Konumumu listeden seç" kart okutulamadığında
/// başlangıç konumunu belirler (ilk okunan kart doğrular).
class _ListCard extends GetView<HomeController> {
  final bool _location;

  const _ListCard.destination() : _location = false;
  const _ListCard.location() : _location = true;

  Future<void> _open(BuildContext context) => _location
      ? openLocationPicker(context, controller)
      : openPlacePicker(context, controller);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = _location ? l10n.pickLocation : l10n.manualSelect;
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      focusable: true,
      label: title,
      hint: _location ? l10n.pickLocationHint : l10n.manualSelectHint,
      excludeSemantics: true,
      onTap: () => _open(context),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(context),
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
                    child: Icon(
                      _location
                          ? Icons.my_location_outlined
                          : Icons.list_alt_outlined,
                      color: AppColors.petrol,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _location
                              ? l10n.pickLocationSubtitle
                              : l10n.manualSelectSubtitle,
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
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

      // Görünen etiket dinlerken değişir; TalkBack etiketi ise sabittir:
      // odaktaki düğmenin etiketi değişince TalkBack onu yeniden okur ve
      // mikrofon bu sesi hedef sanır.
      final label = !available
          ? l10n.sttUnavailable
          : listening
          ? l10n.stopListening
          : l10n.sayDestination;
      final semanticLabel = available ? l10n.sayDestination : label;
      final hint = available ? l10n.micHintClassic : l10n.sttNeedsPermission;

      final message = !available
          ? l10n.sttNeedsPermission
          : listening
          ? (heard.isEmpty ? l10n.listeningEllipsis : l10n.heard(heard))
          : (heard.isEmpty ? l10n.tapAndSay : l10n.heard(heard));
      final messageStyle = text.bodyLarge!.copyWith(
        color: AppColors.textSecondary,
      );
      final lineHeight =
          MediaQuery.textScalerOf(context).scale(messageStyle.fontSize ?? 16) *
          (messageStyle.height ?? 1.5);

      return Column(
        children: [
          Semantics(
            container: true,
            button: true,
            enabled: available,
            focusable: available,
            label: semanticLabel,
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
            label: message,
            excludeSemantics: true,
            // Metin uzasa/kısalsa da yükseklik değişmez (2 satır); taşan
            // kısım "…" ile kesilir, TalkBack yine tamamını okur.
            child: SizedBox(
              height: lineHeight * 2,
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: messageStyle,
              ),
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
      final options = status == RouteStatus.chooseTransition
          ? controller.transitionOptions.toList()
          : const <TransitionOption>[];

      final processing = status == RouteStatus.processing;
      final summary = processing
          ? l10n.routeCalculating
          : (lines.isEmpty ? '' : lines.first);
      final steps = processing ? const <String>[] : lines.skip(1);
      final (icon, color) = switch (status) {
        RouteStatus.idle || RouteStatus.processing => (
          Icons.hourglass_top,
          AppColors.textSecondary,
        ),
        RouteStatus.confirming => (Icons.help_outline, AppColors.warning),
        RouteStatus.cancelled => (Icons.info_outline, AppColors.textSecondary),
        RouteStatus.found => (Icons.directions_walk, AppColors.success),
        RouteStatus.chooseTransition => (Icons.alt_route, AppColors.warning),
        RouteStatus.alreadyThere ||
        RouteStatus.arrived => (Icons.flag_outlined, AppColors.success),
        RouteStatus.needsLocation => (Icons.nfc, AppColors.warning),
        RouteStatus.emptyDestination ||
        RouteStatus.notFound ||
        RouteStatus.ambiguous => (Icons.help_outline, AppColors.warning),
        RouteStatus.noRoute => (Icons.wrong_location, AppColors.warning),
        RouteStatus.databaseError ||
        RouteStatus.error => (Icons.error_outline, AppColors.error),
      };

      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.routeTitle,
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
                if (controller.hasActiveSteps &&
                    !controller.stepPanelOpen.value) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    label: l10n.openStepPanel,
                    hint: l10n.stepPanelHint,
                    excludeSemantics: true,
                    onTap: controller.openStepPanel,
                    child: FilledButton.icon(
                      onPressed: controller.openStepPanel,
                      icon: const Icon(Icons.directions_walk),
                      label: Text(l10n.openStepPanel),
                    ),
                  ),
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
        ? l10n.hereDistance
        : l10n.metersLong(formatMeters(option.route.totalDistanceMeters));
    final label = l10n.goWith(option.choiceLabel(controller.transitionOptions));
    return Semantics(
      button: true,
      label: label,
      hint: '${shortPlaceName(option.here.name)}, $distance.',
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

          final nfcState = controller.nfcState.value;
          final scan = !available
              ? _Status(
                  Icons.portable_wifi_off,
                  AppColors.error,
                  nfcState == NfcState.unsupported
                      ? l10n.nfcMissingShort
                      : l10n.nfcOffShort,
                )
              : scanning
              ? _Status(Icons.nfc, AppColors.success, l10n.nfcScanning)
              : _Status(
                  Icons.pause_circle_outline,
                  AppColors.textSecondary,
                  l10n.nfcStopped,
                );

          final tag = uid.isEmpty
              ? _Status(
                  Icons.label_off_outlined,
                  AppColors.textSecondary,
                  l10n.noTagYet,
                )
              : _Status(
                  Icons.label_outline,
                  AppColors.textPrimary,
                  l10n.tagRead(uid),
                );

          final location = switch (status) {
            LocationStatus.none => _Status(
              Icons.location_off_outlined,
              AppColors.warning,
              l10n.locUnverified,
            ),
            LocationStatus.checking => _Status(
              Icons.hourglass_top,
              AppColors.textSecondary,
              l10n.locChecking,
            ),
            LocationStatus.verified => _Status(
              Icons.check_circle_outline,
              AppColors.success,
              l10n.locVerified(shortPlaceName(node?.name ?? '')),
            ),
            // Merdivenle kat değişti ya da konum listeden seçildi.
            LocationStatus.estimated => _Status(
              Icons.location_searching,
              AppColors.warning,
              l10n.locEstimated(shortPlaceName(node?.name ?? '')),
            ),
            LocationStatus.unknownTag => _Status(
              Icons.error_outline,
              AppColors.warning,
              l10n.locUnknownTag,
            ),
            LocationStatus.error => _Status(
              Icons.error_outline,
              AppColors.error,
              l10n.locDbError,
            ),
          };

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.nfcSectionTitle,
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
                  scanning ? l10n.nfcStop : l10n.nfcStart,
                  textAlign: TextAlign.center,
                ),
              ),
              if (available && !scanning) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.nfcHelp,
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

/// Simge + metin; durum yalnızca renkle verilmez. Canlı bölge değildir:
/// değişiklikleri uygulama kendi sesiyle söyler.
class _StatusRow extends StatelessWidget {
  final _Status status;

  const _StatusRow(this.status);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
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
