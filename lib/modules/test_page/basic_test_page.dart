import 'package:flutter/material.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:get/get.dart';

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
            const _VoiceCommandsSection(),
            const Divider(),
            const _StepDataSection(),
            const Divider(),
            const _GraphSection(),
          ],
        ),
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
