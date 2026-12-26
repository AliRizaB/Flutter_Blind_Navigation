import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/place_picker_page.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Kayıtlı yerler listesini açar; seçilen yere rota hesaplanır. Konum
/// bilinmiyorsa (kart okunmadı, listeden seçilmedi) ardından konum listesi
/// açılır. "Önce bulunduğunuz yeri seçin." konum listesinin tanıtımıyla tek
/// konuşmada söylenir ([PlacePickerPage.locationNeeded]); ayrı söylenince
/// tanıtım onu yarıda kesiyordu.
Future<void> openPlacePicker(
  BuildContext context,
  HomeController controller,
) async {
  final navigator = Navigator.of(context);
  final node = await navigator.push<NavigationNode>(
    MaterialPageRoute(builder: (_) => const PlacePickerPage()),
  );
  if (node == null) return;
  if (!controller.hasLocation) {
    final here = await navigator.push<NavigationNode>(
      MaterialPageRoute(
        builder: (_) =>
            const PlacePickerPage(forLocation: true, locationNeeded: true),
      ),
    );
    if (here == null) return;
    await controller.selectLocation(here, announce: false);
  }
  await controller.selectDestination(node);
}

/// Konum listesini açar (klasik ekrandaki "Konumumu listeden seç"); seçilen
/// yer tahmini konum olur, ilk okunan kart doğrular.
Future<void> openLocationPicker(
  BuildContext context,
  HomeController controller,
) async {
  final here = await Navigator.of(context).push<NavigationNode>(
    MaterialPageRoute(builder: (_) => const PlacePickerPage(forLocation: true)),
  );
  if (here != null) await controller.selectLocation(here);
}

/// [style]'ı, [text]'in en uzun kelimesi (yazı ölçeğiyle) [maxWidth]'e
/// sığacak kadar küçültür; sığıyorsa olduğu gibi bırakır. Böylece yazı
/// kelime bölünmeden satırlara sarılır ve telefonun yazı boyutu ayarı
/// yalnızca gerçekten sığmayan kelimede sınırlanır. Ölçüm ekrana çizilecek
/// yazı tipiyle (temadan gelen aile dahil) yapılır.
TextStyle fitWords(
  BuildContext context,
  String text,
  TextStyle style,
  double maxWidth,
) {
  if (!maxWidth.isFinite || maxWidth <= 0) return style;
  final scaler = MediaQuery.textScalerOf(context);
  final shown = DefaultTextStyle.of(context).style.merge(style);
  var widest = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    final painter = TextPainter(
      text: TextSpan(text: word, style: shown),
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  if (widest <= maxWidth) return style;
  // %2 pay: ölçüm ile çizim arasındaki yuvarlama farkı satırı bölmesin.
  return style.copyWith(fontSize: style.fontSize! * maxWidth / widest * 0.98);
}

/// Ekranı kaplayan büyük düğme: simge, kısa yazı ve TalkBack için sabit
/// etiket + ipucu. Etiket değişmez (TalkBack odaktaki düğmeyi yeniden okur
/// ve mikrofon bunu duyar).
///
/// Yazı telefonun yazı boyutu ayarına uyar ve kelime bölünmeden satırlara
/// sarılır ([fitWords]); yalnızca en uzun kelime sığmıyorsa küçülür. Alan
/// darsa önce simge küçülür. Hepsi yine sığmazsa (çok büyük yazı ayarı, çok
/// küçük ekran) içerik bir bütün olarak küçültülür. Beyaz düğmelerin açık
/// zeminde görünmesi için kenarlığı vardır.
class BigButton extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final String? subtitle;

  const BigButton({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.onTap,
    this.background = AppColors.petrol,
    this.foreground = Colors.white,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      hint: hint,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: enabled ? background : AppColors.textSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          // Beyaz düğme açık zeminde 1,12:1 kalıyordu (WCAG 1.4.11: 3:1).
          side: enabled && background == Colors.white
              ? BorderSide(color: foreground, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                final labelStyle = fitWords(
                  context,
                  label,
                  TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                  width,
                );
                final subtitleStyle = fitWords(
                  context,
                  subtitle ?? '',
                  TextStyle(fontSize: 18, color: foreground),
                  width,
                );
                final iconSize = box.hasBoundedHeight
                    ? (box.maxHeight * 0.3).clamp(28.0, 64.0)
                    : 64.0;
                return Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: width.isFinite ? width : null,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: iconSize, color: foreground),
                          const SizedBox(height: 8),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: labelStyle,
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              subtitle!,
                              textAlign: TextAlign.center,
                              style: subtitleStyle,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Üstteki "Kapat"/"Vazgeç"/"Neredeyim" düğmesi (en az 72 dp yükseklik).
///
/// Simge yazının üstündedir: yan yana dururken dar düğmede yazı 8 dp'ye
/// kadar küçülüyordu. Yazı telefonun yazı boyutuna uyar, kelime bölünmeden
/// sarılır ([fitWords]); düğme gerekirse uzar.
class _TopBarButton extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final String hint;
  final VoidCallback onTap;
  final IconData icon;
  final Color color;

  const _TopBarButton({
    required this.label,
    required this.semanticLabel,
    required this.hint,
    required this.onTap,
    this.icon = Icons.close,
    this.color = AppColors.textPrimary,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: semanticLabel,
    hint: hint,
    excludeSemantics: true,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 72),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: color, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: LayoutBuilder(
              builder: (context, box) => Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 28, color: color),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: fitWords(
                      context,
                      label,
                      TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                      box.maxWidth,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ekranın üstüne açılan pencere iskeleti: karartılmış arka plan, altındaki
/// ekran TalkBack'ten gizlenir ([BlockSemantics]).
class _Overlay extends StatelessWidget {
  final String name;
  final Widget child;

  const _Overlay({required this.name, required this.child});

  @override
  Widget build(BuildContext context) => BlockSemantics(
    child: Material(
      color: Colors.black54,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Semantics(
              // Ekran adı (namesRoute) duyurulmaz: TalkBack onu uygulamanın
              // kendi konuşmasıyla aynı anda okuyordu.
              scopesRoute: true,
              explicitChildNodes: true,
              label: name,
              child: Padding(padding: const EdgeInsets.all(12), child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Adım ekranı (v11). Yerleri sabit beş büyük düğme; görmeden dokunarak
/// öğrenilir:
///
///     Kapat        | Neredeyim
///     ------- Konuş --------   (küçük talimat satırı)
///     Önceki adım  | Sonraki adım
///
/// "Sonraki adım" "tamam" demekle aynıdır; merdiven talimatında kat
/// değişimini onaylar. "Neredeyim" "Kayboldum"u da kapsar (son kart,
/// bulunulan adım, en yakın kartlar). Mikrofon yalnızca "Konuş"a
/// dokununca açılır.
class StepPanel extends GetView<HomeController> {
  const StepPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(width: 12, height: 12);
    return _Overlay(
      name: l10n.stepScreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  sortKey: const OrdinalSortKey(4),
                  child: _TopBarButton(
                    label: l10n.close,
                    semanticLabel: l10n.closeStepScreen,
                    hint: l10n.closeHint,
                    onTap: controller.closeStepPanel,
                  ),
                ),
              ),
              gap,
              Expanded(
                child: Semantics(
                  sortKey: const OrdinalSortKey(3),
                  child: _TopBarButton(
                    label: l10n.whereAmI,
                    semanticLabel: l10n.whereAmI,
                    hint: l10n.whereAmIPanelHint,
                    icon: Icons.my_location,
                    color: AppColors.warning,
                    onTap: controller.whereAmI,
                  ),
                ),
              ),
            ],
          ),
          gap,
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Gören bir yardımcı ve deneme ekibi için küçük talimat satırı.
                Semantics(
                  sortKey: const OrdinalSortKey(5),
                  container: true,
                  child: Obx(
                    () => Text(
                      '${controller.stepPanelTitle.value}: '
                      '${controller.stepPanelText.value}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(2),
                    child: const MicButton(inPanel: true),
                  ),
                ),
              ],
            ),
          ),
          gap,
          Expanded(
            flex: 3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(1),
                    child: BigButton(
                      label: l10n.previousStep,
                      hint: l10n.previousHint,
                      icon: Icons.arrow_back_rounded,
                      background: Colors.white,
                      foreground: AppColors.petrol,
                      onTap: controller.previousStep,
                    ),
                  ),
                ),
                gap,
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(0),
                    child: BigButton(
                      label: l10n.nextStep,
                      hint: l10n.nextHint,
                      icon: Icons.arrow_forward_rounded,
                      onTap: controller.nextStep,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seçim penceresi (düzen C): onay sorusu (Hayır | Evet) ya da kat değişimi
/// (Merdiven | Asansör). Üstte "Vazgeç".
class ChoicePanel extends GetView<HomeController> {
  const ChoicePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Obx(() {
      final status = controller.routeStatus.value;
      final lines = controller.routeLines.toList();
      return _Overlay(
        name: l10n.choiceScreen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBarButton(
              label: l10n.cancel,
              semanticLabel: l10n.cancel,
              hint: l10n.cancelHint,
              onTap: controller.cancelNavigation,
            ),
            const SizedBox(height: 12),
            Expanded(
              flex: 2,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: SingleChildScrollView(
                    child: Text(
                      lines.isEmpty ? '' : lines.first,
                      style: text.titleLarge?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(flex: 3, child: ChoiceButtons(status: status)),
          ],
        ),
      );
    });
  }
}

/// Bekleyen seçimin büyük düğmeleri, yan yana: onayda "Hayır" solda,
/// "Evet" sağda; kat değişiminde en yakın merdiven ve asansör.
class ChoiceButtons extends GetView<HomeController> {
  final RouteStatus status;

  const ChoiceButtons({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final List<Widget> buttons;
    if (status == RouteStatus.confirming) {
      buttons = [
        BigButton(
          label: l10n.no,
          hint: l10n.noHint,
          icon: Icons.close_rounded,
          background: Colors.white,
          foreground: AppColors.error,
          onTap: () => controller.answerConfirm(false),
        ),
        BigButton(
          label: l10n.yes,
          hint: l10n.yesHint,
          icon: Icons.check_rounded,
          background: AppColors.success,
          onTap: () => controller.answerConfirm(true),
        ),
      ];
    } else {
      buttons = [
        for (final o in controller.transitionOptions)
          BigButton(
            label: o.label,
            subtitle: o.route.isEmpty
                ? l10n.atYourPlace
                : l10n.metersShort(formatMeters(o.route.totalDistanceMeters)),
            hint: o.route.isEmpty
                ? l10n.changeFloorHere(o.label)
                : l10n.changeFloorAway(
                    o.label,
                    formatMeters(o.route.totalDistanceMeters),
                  ),
            icon: o.kind == NodeKind.elevator ? Icons.elevator : Icons.stairs,
            onTap: () => controller.chooseTransition(o),
          ),
      ];
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: b),
        ],
      ],
    );
  }
}

/// Bekleyen bir seçim var mı (onay sorusu ya da asansör/merdiven)?
bool hasPendingChoice(RouteStatus status, List<TransitionOption> options) =>
    status == RouteStatus.confirming ||
    (status == RouteStatus.chooseTransition && options.isNotEmpty);

/// Tek sayfa düzenlerinin üst şeridi: konum, durum ve duyulan metin; NFC
/// kapalıysa uyarı. NFC kimliği gibi kullanıcıya yararsız ayrıntı yok.
class StatusStrip extends GetView<HomeController> {
  const StatusStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Obx(() {
      final node = controller.currentNode.value;
      final location = switch (controller.locationStatus.value) {
        LocationStatus.verified => l10n.statusLocation(
          shortPlaceName(node!.name),
        ),
        LocationStatus.estimated => l10n.statusEstimated(
          shortPlaceName(node!.name),
        ),
        LocationStatus.checking => l10n.locChecking,
        LocationStatus.unknownTag => l10n.statusUnknownTag,
        _ => l10n.statusNoLocation,
      };
      final status = controller.routeStatus.value;
      final lines = controller.routeLines;
      final route = switch (status) {
        RouteStatus.idle => l10n.statusIdle,
        RouteStatus.processing => l10n.routeCalculating,
        _ => lines.isEmpty ? '' : lines.first,
      };
      final nfc = switch (controller.nfcState.value) {
        NfcState.enabled => null,
        NfcState.disabled => l10n.nfcOffShort,
        NfcState.unsupported => l10n.nfcMissingShort,
      };
      final heard = controller.isListening.value
          ? (controller.recognizedText.value.isEmpty
                ? l10n.listeningEllipsis
                : l10n.heard(controller.recognizedText.value))
          : null;
      final all = [?nfc, location, route, ?heard];
      return Semantics(
        container: true,
        label: all.join('. '),
        excludeSemantics: true,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (nfc != null)
                  Text(
                    nfc,
                    style: text.titleMedium?.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  route,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyLarge?.copyWith(color: AppColors.textPrimary),
                ),
                if (heard != null)
                  Text(
                    heard,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Büyük mikrofon düğmesi; mikrofon yalnızca dokununca açılır. Düzen B/C'de
/// "Hedefi söyle", adım ekranında ([inPanel]) beyaz "Konuş". TalkBack
/// etiketi dinlerken de değişmez.
class MicButton extends GetView<HomeController> {
  final bool inPanel;

  const MicButton({super.key, this.inPanel = false});

  @override
  Widget build(BuildContext context) => Obx(() {
    final available = controller.sttAvailable.value;
    final listening = controller.isListening.value;
    return BigButton(
      label: !available
          ? l10n.sttNone
          : inPanel
          ? l10n.talk
          : l10n.sayDestination,
      subtitle: listening ? l10n.listeningTapToStop : null,
      hint: !available
          ? l10n.sttNeedsPermission
          : inPanel
          ? l10n.talkHint
          : l10n.micHintBig,
      icon: listening ? Icons.stop_rounded : Icons.mic,
      background: inPanel ? Colors.white : AppColors.petrol,
      foreground: inPanel ? AppColors.petrol : Colors.white,
      onTap: available ? controller.toggleListening : null,
    );
  });
}

/// Düzen B: kaydırma yok. Üstte durum şeridi, ortada büyük mikrofon, altta
/// sabit seçim alanı: bekleyen seçim varsa onun düğmeleri, yolculuk
/// sürüyorsa "Adım ekranı", yoksa "Listeden hedef seç" ve "Tekrar et".
class BigMicLayout extends GetView<HomeController> {
  const BigMicLayout({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            sortKey: const OrdinalSortKey(2),
            child: const StatusStrip(),
          ),
          const SizedBox(height: 12),
          Expanded(
            flex: 5,
            child: Semantics(
              sortKey: const OrdinalSortKey(0),
              child: const MicButton(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            flex: 3,
            child: Semantics(
              sortKey: const OrdinalSortKey(1),
              container: true,
              explicitChildNodes: true,
              child: Obx(() {
                final status = controller.routeStatus.value;
                final options = controller.transitionOptions.toList();
                if (hasPendingChoice(status, options)) {
                  return ChoiceButtons(status: status);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: controller.hasActiveSteps
                          ? const _OpenStepsButton()
                          : _PlacesButton(),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: _RepeatButton()),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Düzen C: kaydırma yok. Üstte durum şeridi, altında dört büyük düğme:
/// Konuş, Tekrar et, Neredeyim, Listeden hedef seç (yolculukta "Adım ekranı").
/// Seçimler ekranı kaplayan pencerede çıkar ([ChoicePanel]).
class QuadrantLayout extends GetView<HomeController> {
  const QuadrantLayout({super.key});

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(width: 12, height: 12);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            sortKey: const OrdinalSortKey(4),
            child: const StatusStrip(),
          ),
          gap,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(0),
                    child: const MicButton(),
                  ),
                ),
                gap,
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(1),
                    child: const _RepeatButton(),
                  ),
                ),
              ],
            ),
          ),
          gap,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(2),
                    child: BigButton(
                      label: l10n.whereAmI,
                      hint: l10n.whereAmIHint,
                      icon: Icons.my_location,
                      background: Colors.white,
                      foreground: AppColors.petrol,
                      onTap: controller.whereAmI,
                    ),
                  ),
                ),
                gap,
                Expanded(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(3),
                    child: Obx(() {
                      // Durum değişince düğme yenilenir.
                      controller.routeStatus.value;
                      return controller.hasActiveSteps
                          ? const _OpenStepsButton()
                          : _PlacesButton();
                    }),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RepeatButton extends GetView<HomeController> {
  const _RepeatButton();

  @override
  Widget build(BuildContext context) => BigButton(
    label: l10n.repeat,
    hint: l10n.repeatButtonHint,
    icon: Icons.replay_rounded,
    background: Colors.white,
    foreground: AppColors.petrol,
    onTap: controller.repeatRoute,
  );
}

class _PlacesButton extends GetView<HomeController> {
  @override
  Widget build(BuildContext context) => BigButton(
    label: l10n.pickFromList,
    hint: l10n.pickFromListHint,
    icon: Icons.list_alt_rounded,
    background: Colors.white,
    foreground: AppColors.petrol,
    onTap: () => openPlacePicker(context, controller),
  );
}

class _OpenStepsButton extends GetView<HomeController> {
  const _OpenStepsButton();

  @override
  Widget build(BuildContext context) => BigButton(
    label: l10n.stepScreen,
    hint: l10n.stepPanelHint,
    icon: Icons.directions_walk_rounded,
    onTap: controller.openStepPanel,
  );
}
