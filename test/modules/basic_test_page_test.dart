import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_page.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/route_fixture.dart';

/// Geliştirici ekranındaki sesli komut düğmeleri ve "Adım verisi".
void main() {
  late FakeTts tts;
  late FakeNfc nfc;

  setUp(() {
    final log = <String>[];
    tts = FakeTts(log);
    nfc = FakeNfc();
    Get.put<DatabaseService>(
      FakeDatabaseService(FakeDatabase(routeFixtureTables())),
    );
    Get.put<TtsService>(tts);
    Get.put<SttService>(FakeStt(log));
    Get.put<NfcService>(nfc);
    Get.put(HomeController()).screenReaderOn = () => false;
    Get.put(BasicTestController());
  });
  tearDown(Get.reset);

  Future<void> tapCommand(WidgetTester tester, String label) async {
    final button = find.widgetWithText(OutlinedButton, label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('komut düğmesi konuşulmuş gibi işlenir; adım verisi '
      'yenilenir', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: BasicTestPage()));
    expect(find.textContaining('Talimat: -'), findsOneWidget);

    await tapCommand(tester, 'Neredeyim');
    expect(tts.spoken.last, RouteMessages.whereUnknown);

    nfc.reportTag(girisUid);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'kütüphane');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Gönder'));
    await tester.pumpAndSettle();

    // Sesle gelen hedef gibi önce onay sorulur.
    expect(
      find.textContaining('Onay bekleyen hedef: Kütüphane'),
      findsOneWidget,
    );
    await tapCommand(tester, 'Evet');

    expect(find.textContaining('Hedef: Kütüphane'), findsOneWidget);
    expect(find.textContaining('Talimat: 1 / 2'), findsOneWidget);

    await tapCommand(tester, 'Tamam (sonraki)');
    expect(tts.spoken.last, startsWith('2. adım: '));
    expect(find.textContaining('Talimat: 2 / 2'), findsOneWidget);
  });

  testWidgets('noktalar kata göre, bağlantılar adlarıyla listelenir', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: BasicTestPage()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Noktalar: '), findsOneWidget);
    final connections = find.textContaining('Bağlantılar (');
    await tester.ensureVisible(connections);
    await tester.tap(connections);
    await tester.pumpAndSettle();
    expect(find.textContaining('Giriş → Koridor A'), findsOneWidget);
  });
}
