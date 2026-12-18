import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';

import '../../tool/src/pilot_bindings.dart';
import '../support/pilot_fixture.dart';

// Test UID'leri; gerçek etiket değildir.
const _uid1 = '04:00:00:00:00:B0:01';
const _uid2 = '04:00:00:00:00:B0:02';

Matcher _bindingError(String text) =>
    throwsA(isA<BindingException>().having((e) => e.message, 'mesaj', text));

void main() {
  final locations = taggableLocations(pilotSeedSource());

  // Sarı odalar (Z_P101 ...) artık oda, sol merdiven eklendi: 10 → 17.
  // Dört merdiven kartsızdır (tasarım).
  test('pilot dosyasında 17 konum var (4 kartsız merdiven), UID yok', () {
    expect(locations.map((l) => l.key), [
      'Z_SAG_GIRIS',
      'Z_SOL_GIRIS',
      'P104',
      'P114',
      'Z_SAG_ASANSOR',
      'Z_SAG_ORTA_MERDIVEN',
      'Z_SOL_GIRIS_MERDIVEN',
      'Z_P101',
      'Z_P110',
      'Z_P111',
      'Z_P118',
      'Z_P122',
      'P204',
      'P214',
      'K1_SAG_ASANSOR',
      'K1_SAG_ORTA_MERDIVEN',
      'K1_SOL_GIRIS_MERDIVEN',
    ]);
    expect(
      [
        for (final l in locations)
          if (l.cardless) l.key,
      ],
      [
        'Z_SAG_ORTA_MERDIVEN',
        'Z_SOL_GIRIS_MERDIVEN',
        'K1_SAG_ORTA_MERDIVEN',
        'K1_SOL_GIRIS_MERDIVEN',
      ],
    );
    expect(pilotSeedSource(), isNot(contains('nfc_uid')));
    expect(locations[1].describe, 'Z_SOL_GIRIS — Sol giriş, zemin kat');
    expect(
      locations[2].describe,
      'P104 — P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan '
      'odası (MA-Z-4), zemin kat',
    );
  });

  test('merdivene UID bağlanamaz; eski kayıt kaldırılabilir, kalırsa '
      'birleştirme durur', () {
    expect(
      () => bind({}, locations, 'Z_SAG_ORTA_MERDIVEN', _uid1),
      _bindingError(
        '"Z_SAG_ORTA_MERDIVEN" bir merdiven. Merdivenlere NFC kartı konmaz; '
        'UID bağlanamaz. Kullanıcı merdivene mesafeyle yönlendirilir ve '
        'merdiven talimatı okunur.',
      ),
    );
    // Önceki sürümden kalan kayıt okunur (kaldırılabilsin diye) ...
    final old = parseBindings(
      '{"P104": "$_uid1", "K1_SAG_ORTA_MERDIVEN": "$_uid2"}',
      locations,
    );
    expect(unbind(old, locations, 'K1_SAG_ORTA_MERDIVEN'), {'P104': _uid1});
    // ... ama seed'e yazılmaz.
    expect(
      () => mergeBindings(pilotSeedSource(), old),
      _bindingError(
        '"K1_SAG_ORTA_MERDIVEN" bir merdiven ama bağlama dosyasında UID kaydı '
        'var. Merdivenlere kart konmaz; kaldırın: '
        'dart run tool/pilot_uid.dart kaldir K1_SAG_ORTA_MERDIVEN',
      ),
    );
  });

  test('UID günlükteki biçime getirilir; hatalı biçim reddedilir', () {
    expect(normalizeUid(' 04:a1:2b:9c '), '04:A1:2B:9C');
    for (final bad in ['04-A1-2B-9C', '04:A1', 'SENTETIK-UID-A', '']) {
      expect(() => normalizeUid(bad), throwsA(isA<BindingException>()));
    }
  });

  test('bağlama seed sırasıyla yazılır, aynı bağ tekrarlanınca değişmez', () {
    var b = bind({}, locations, 'P114', _uid2);
    b = bind(b, locations, 'P104', _uid1.toLowerCase());

    expect(b, {'P104': _uid1, 'P114': _uid2});
    expect(bind(b, locations, 'P104', _uid1), b);
    expect(
      encodeBindings(b),
      '{\n  "P104": "$_uid1",\n  "P114": "$_uid2"\n}\n',
    );
  });

  test('aynı UID ikinci bir konuma bağlanamaz', () {
    final b = bind({}, locations, 'P104', _uid1);

    expect(
      () => bind(b, locations, 'P114', _uid1),
      _bindingError(
        'Bu UID zaten "P104" konumuna bağlı: $_uid1. Aynı etiket iki konuma '
        'bağlanamaz. Etiket yanlış yere bağlandıysa önce: '
        'dart run tool/pilot_uid.dart kaldir P104',
      ),
    );
    expect(
      () => bind(b, locations, 'P114', _uid1, replace: true),
      throwsA(isA<BindingException>()),
    );
  });

  test('bağlı konumun UID\'si yalnızca "degistir" ile değişir', () {
    final b = bind({}, locations, 'P104', _uid1);

    expect(
      () => bind(b, locations, 'P104', _uid2),
      throwsA(isA<BindingException>()),
    );
    expect(bind(b, locations, 'P104', _uid2, replace: true), {'P104': _uid2});
  });

  test('ara nokta ve bilinmeyen konum reddedilir; kaldırma çalışır', () {
    expect(
      () => bind({}, locations, 'Z_P104_HIZASI', _uid1),
      throwsA(isA<BindingException>()),
    );
    final b = bind({}, locations, 'P104', _uid1);
    expect(unbind(b, locations, 'P104'), isEmpty);
    expect(
      () => unbind({}, locations, 'P104'),
      throwsA(isA<BindingException>()),
    );
  });

  test('elle düzenlenmiş dosyada aynı UID iki kez varsa okunmaz', () {
    expect(
      () => parseBindings('{"P104": "$_uid1", "P204": "$_uid1"}', locations),
      _bindingError('Aynı UID iki konuma bağlı: $_uid1 ("P104" ve "P204").'),
    );
    expect(parseBindings('{"P204": "${_uid2.toLowerCase()}"}', locations), {
      'P204': _uid2,
    });
  });

  test('birleştirilen seed uygulama doğrulamasından geçer; bağsız konumlar '
      'UID\'siz kalır', () {
    final merged = mergeBindings(pilotSeedSource(), {'P104': _uid1});
    final seed = FieldSeed.fromJson(merged);

    expect(seed.nodes.firstWhere((n) => n.key == 'P104').nfcUid, _uid1);
    expect(seed.nodes.where((n) => n.nfcUid != null), hasLength(1));
    expect(jsonDecode(merged), isA<Map<String, dynamic>>());
  });
}
