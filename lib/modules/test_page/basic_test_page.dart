import 'package:flutter/material.dart';
import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/graph_map_page.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/step_calibration.dart';
import 'package:get/get.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

class BasicTestPage extends GetView<BasicTestController> {
  const BasicTestPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text("Testing The Packages"),
        backgroundColor: theme.colorScheme.primaryContainer,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: "Seslendirici metni yazın...",
                    ),
                    onChanged: (value) => controller.textToSpeak.value = value,
                  ),
                ),

                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: controller.speakText,
                  child: Text("Konuş"),
                ),
              ],
            ),

            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    child: Obx(
                      () => Text(
                        controller.textRecognized.value.isEmpty
                            ? 'Mikrofona basıp konuşun'
                            : controller.textRecognized.value,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                Obx(() {
                  final listening = controller.isListening.value;

                  return Semantics(
                    label: listening ? 'Dinlemeyi Durdur' : 'Dinlemeyi Başlat',
                    button: true,
                    child: ElevatedButton(
                      onPressed: controller.listenText,
                      child: Icon(
                        listening ? Icons.mic : Icons.mic_none,
                        semanticLabel: listening
                            ? 'Dinlemeyi durdur'
                            : 'Dinlemeyi Başlat',
                      ),
                    ),
                  );
                }),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    child: Obx(
                      () => Text(
                        controller.readedNfcId.value.isEmpty
                            ? 'Okunan Nfc Id'
                            : controller.readedNfcId.value,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                Obx(() {
                  final isScanning = controller.isScanning.value;

                  return Semantics(
                    label: isScanning
                        ? 'Nfc Okuma etkin'
                        : 'Nfc Okuma Devre Dışı',
                    button: true,
                    child: ElevatedButton(
                      onPressed: controller.scanNfc,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isScanning ? Colors.blue : Colors.red,
                      ),
                      child: Icon(Icons.nfc),
                    ),
                  );
                }),
              ],
            ),
            const Divider(),
            const _LayoutSection(),
            const _ScreenDescriptionSection(),
            const _LanguageSection(),
            const Divider(),
            const _VoiceCommandsSection(),
            const Divider(),
            const _StepDataSection(),
            const Divider(),
            const _CalibrationSection(),
            const Divider(),
            const _SimulationSection(),
            const Divider(),
            const _GraphSection(),
          ],
        ),
      ),
    );
  }
}

/// Ana ekran düzeni (A/B/C): sahada hangisinin uygun olduğunu karşılaştırmak
/// için. Seçim kaydedilir.
class _LayoutSection extends StatelessWidget {
  const _LayoutSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (!Get.isRegistered<HomeController>()) {
      return const Text('Ana ekran henüz açılmadı.');
    }
    final home = Get.find<HomeController>();
    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Ana ekran düzeni', style: text.titleMedium),
          ),
          RadioGroup<HomeLayout>(
            groupValue: home.layout.value,
            onChanged: (v) {
              if (v != null) home.setLayout(v);
            },
            child: Column(
              children: [
                for (final l in HomeLayout.values)
                  RadioListTile<HomeLayout>(
                    value: l,
                    title: Text(l.label),
                    subtitle: Text(l.description),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ekranların sesli tanıtımı: normal, kısa ya da hiç. Seçim kaydedilir.
class _ScreenDescriptionSection extends StatelessWidget {
  const _ScreenDescriptionSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (!Get.isRegistered<HomeController>()) return const SizedBox.shrink();
    final home = Get.find<HomeController>();
    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Ekran tanıtımı', style: text.titleMedium),
          ),
          RadioGroup<ScreenDescription>(
            groupValue: home.screenDescription.value,
            onChanged: (v) {
              if (v != null) home.setScreenDescription(v);
            },
            child: Column(
              children: [
                for (final d in ScreenDescription.values)
                  RadioListTile<ScreenDescription>(
                    value: d,
                    title: Text(d.label),
                    subtitle: Text(d.description),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Uygulama dili: telefonun dili (Türkçe değilse İngilizce) ya da sabit
/// Türkçe/İngilizce. Ekran, konuşma ve ses tanıma birlikte değişir; seçim
/// kaydedilir. Geliştirici ekranının kendisi Türkçe kalır.
class _LanguageSection extends StatelessWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (!Get.isRegistered<HomeController>()) {
      return const Text('Ana ekran henüz açılmadı.');
    }
    final home = Get.find<HomeController>();
    String title(LanguageSetting s) => switch (s) {
      LanguageSetting.system => 'Telefonun dili',
      LanguageSetting.tr => AppLanguage.tr.nativeName,
      LanguageSetting.en => AppLanguage.en.nativeName,
    };
    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Uygulama dili', style: text.titleMedium),
          ),
          Text('Etkin dil: ${L10n.language.nativeName}'),
          Text(
            'Konuşma sesi (${L10n.language.ttsLocale}): '
            '${switch (Get.find<TtsService>().voiceStatus.value) {
              TtsVoiceStatus.ready => 'hazır',
              TtsVoiceStatus.notInstalled => 'ses verisi indirilmemiş',
              TtsVoiceStatus.unavailable => 'bu dilde ses yok',
            }}',
          ),
          Text(
            'Ses tanıma: ${Get.find<SttService>().localeId}'
            '${Get.find<SttService>().languageListed.value ? '' : ' (cihaz listesinde yok)'}',
          ),
          RadioGroup<LanguageSetting>(
            groupValue: home.languageSetting.value,
            onChanged: (v) {
              if (v != null) home.setLanguage(v);
            },
            child: Column(
              children: [
                for (final s in LanguageSetting.values)
                  RadioListTile<LanguageSetting>(
                    value: s,
                    title: Text(title(s)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Adım bul" deneme kartları: gerçek kartlar yokken okumayı taklit eder,
/// mesafeyi seçer, son okunan kartı deneme kartı yapar. Kartlar gezinme
/// grafiğinde değildir (hedef ya da konum sayılmazlar).
class _CalibrationSection extends StatelessWidget {
  const _CalibrationSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (!Get.isRegistered<HomeController>()) {
      return const Text('Ana ekran henüz açılmadı.');
    }
    final home = Get.find<HomeController>();
    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Adım bul (deneme kartları)', style: text.titleMedium),
          ),
          Text(
            'Test-1: ${home.calibrationStartUid.value} → Test-2: '
            '${home.calibrationEndUid.value}, '
            '${formatMeters(home.calibrationMeters.value)} m. '
            'Durum: ${home.calibration.value.name}. Adım uzunluğu: '
            '${(home.stepLength * 100).round()} cm.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in StepCalibration.distanceChoices)
                ChoiceChip(
                  label: Text('${formatMeters(m)} m'),
                  selected: home.calibrationMeters.value == m,
                  onSelected: (_) => home.setCalibrationMeters(m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: home.startCalibration,
                child: const Text('"Adım bul" başlat'),
              ),
              OutlinedButton(
                onPressed: () => home.calibrationTag(start: true),
                child: const Text('Test-1 okundu say'),
              ),
              OutlinedButton(
                onPressed: () => home.calibrationTag(start: false),
                child: const Text('Test-2 okundu say'),
              ),
              OutlinedButton(
                onPressed: () => home.bindCalibrationCard(start: true),
                child: const Text('Son kartı Test-1 yap'),
              ),
              OutlinedButton(
                onPressed: () => home.bindCalibrationCard(start: false),
                child: const Text('Son kartı Test-2 yap'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sesli komutları konuşmadan denemek için düğmeler ve serbest metin.
class _VoiceCommandsSection extends GetView<BasicTestController> {
  const _VoiceCommandsSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text('Sesli komutlar (konuşmadan)', style: text.titleMedium),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, phrase) in BasicTestController.voiceCommands)
              Semantics(
                button: true,
                label: 'Komut gönder: $phrase',
                excludeSemantics: true,
                child: OutlinedButton(
                  onPressed: () => controller.sendCommand(phrase),
                  child: Text(label),
                ),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller.commandInput,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Komut veya hedef yazın (ör. P104)',
                ),
                onSubmitted: (_) => controller.sendTypedCommand(),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: controller.sendTypedCommand,
              child: const Text('Gönder'),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Adım verisi": konum, hedef, talimat sırası ve tüm talimatlar.
class _StepDataSection extends GetView<BasicTestController> {
  const _StepDataSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Adım verisi', style: text.titleMedium),
              ),
            ),
            IconButton(
              tooltip: 'Adım verisini yenile',
              icon: const Icon(Icons.refresh),
              onPressed: controller.refreshStepData,
            ),
          ],
        ),
        const _ShortStepLimitRow(),
        Obx(
          () => SelectableText(
            controller.stepData.join('\n'),
            style: text.bodyMedium?.copyWith(fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }
}

/// Kartsız rota denemesi: "Neredesiniz?" ve "Nereye?" seçilir, kart
/// okutulmuş gibi rota hesaplanır. Düğüm haritası da buradan açılır.
class _SimulationSection extends GetView<BasicTestController> {
  const _SimulationSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget picker(
      String label,
      Rxn<NavigationNode> selected,
      List<NavigationNode> places,
    ) => DropdownButtonFormField<int>(
      // Liste yenilenince seçili nokta yeni listede yoksa boş kalır.
      key: ValueKey('$label-${places.length}'),
      initialValue: places.any((p) => p.id == selected.value?.id)
          ? selected.value!.id
          : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final p in places)
          DropdownMenuItem(
            value: p.id,
            child: Text(
              '${p.key ?? '#${p.id}'} — ${p.name}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (id) =>
          selected.value = places.where((p) => p.id == id).firstOrNull,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text('Kartsız rota denemesi', style: text.titleMedium),
        ),
        const Text(
          'Kart okutmadan konum ve hedef seçin. Konum, kart okunmuş gibi '
          'doğrulanmış sayılır; kartı bağlanmamış noktalar da seçilebilir.',
        ),
        Obx(() {
          final places = controller.places;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              picker('Neredesiniz? (konum)', controller.simStart, places),
              picker(
                'Nereye gitmek istiyorsunuz? (hedef)',
                controller.simTarget,
                places,
              ),
            ],
          );
        }),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Obx(
              () => FilledButton.icon(
                icon: const Icon(Icons.alt_route),
                label: const Text('Rotayı hesapla'),
                onPressed:
                    controller.simStart.value == null ||
                        controller.simTarget.value == null
                    ? null
                    : controller.runSimulation,
              ),
            ),
            Obx(
              () => OutlinedButton.icon(
                icon: const Icon(Icons.my_location),
                label: const Text('Yalnızca konumu ayarla'),
                onPressed: controller.simStart.value == null
                    ? null
                    : () => controller.debugLocate(controller.simStart.value!),
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text('Düğüm haritasını aç'),
              onPressed: () async {
                await controller.loadGraph();
                controller.refreshStepData();
                if (!context.mounted) return;
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const GraphMapPage()),
                );
                controller.refreshStepData();
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Kısa talimat sınırı: bu kadar adım ya da daha kısa talimatlar "tamam"
/// beklenmeden sonrakiyle birlikte okunur. Pilot denemesi için; 0 kapalı.
class _ShortStepLimitRow extends GetView<BasicTestController> {
  const _ShortStepLimitRow();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final limit = controller.shortStepLimit.value;
      final label = limit == 0
          ? 'Kısa talimat birleştirme: kapalı'
          : 'Kısa talimat sınırı: $limit adım';
      return Row(
        children: [
          Expanded(child: Semantics(liveRegion: true, child: Text(label))),
          IconButton(
            tooltip: 'Kısa talimat sınırını azalt',
            icon: const Icon(Icons.remove),
            onPressed: limit > 0
                ? () => controller.changeShortStepLimit(-1)
                : null,
          ),
          IconButton(
            tooltip: 'Kısa talimat sınırını artır',
            icon: const Icon(Icons.add),
            onPressed: limit < HomeController.maxShortStepLimit
                ? () => controller.changeShortStepLimit(1)
                : null,
          ),
          TextButton(
            onPressed: limit == shortStepMaxSteps
                ? null
                : controller.resetShortStepLimit,
            child: Semantics(
              label: 'Kısa talimat sınırını varsayılana döndür',
              excludeSemantics: true,
              child: const Text('Varsayılan'),
            ),
          ),
        ],
      );
    });
  }
}

/// Veritabanındaki noktalar (kata göre) ve yönlü bağlantılar; JSON'a
/// bakmadan yüklenen grafiği görmek için.
class _GraphSection extends GetView<BasicTestController> {
  const _GraphSection();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mono = text.bodySmall?.copyWith(fontFamily: 'monospace');
    Widget lines(List<String> items) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: SelectableText(items.join('\n'), style: mono),
    );

    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Noktalar ve bağlantılar',
                    style: text.titleMedium,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Noktaları ve bağlantıları yeniden oku',
                icon: const Icon(Icons.refresh),
                onPressed: controller.loadGraph,
              ),
            ],
          ),
          Text(controller.graphSummary.value),
          for (final MapEntry(key: floor, value: items)
              in controller.nodeLinesByFloor.entries)
            ExpansionTile(
              title: Text('Noktalar · $floor (${items.length})'),
              children: [lines(items)],
            ),
          ExpansionTile(
            title: Text('Bağlantılar (${controller.connectionLines.length})'),
            children: [lines(controller.connectionLines)],
          ),
        ],
      ),
    );
  }
}
