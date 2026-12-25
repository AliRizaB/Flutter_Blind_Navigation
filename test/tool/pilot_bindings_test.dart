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

  // Yeni harita (batı/doğu): iki giriş, zemin katın 21 odası, 1. katın 5
  // odası kartlı; 4 merdiven ve 4 asansör kartsız (tasarım). 17 → 36.
  test('pilot dosyasında 36 konum var (8 kartsız merdiven/asansör), UID '
      'yok', () {
    expect(locations, hasLength(36));
    expect([
      for (final l in locations)
        if (!l.cardless) l.key,
    ], testUids.keys.toList());
    expect(
      [
        for (final l in locations)
          if (l.cardless) (l.key, l.cardlessKind),
      ],
      [
        ('Z_BATI_ASANSOR', 'asansör'),
        ('Z_DOGU_ASANSOR', 'asansör'),
        ('Z_BATI_MERDIVEN', 'merdiven'),
        ('Z_DOGU_MERDIVEN', 'merdiven'),
        ('K1_BATI_ASANSOR', 'asansör'),
        ('K1_DOGU_ASANSOR', 'asansör'),
        ('K1_BATI_MERDIVEN', 'merdiven'),
        ('K1_DOGU_MERDIVEN', 'merdiven'),
      ],
    );
    expect(pilotSeedSource(), isNot(contains('nfc_uid')));
    expect(locations[1].describe, 'Z_DOGU_GIRIS — Doğu giriş, zemin kat');
    expect(
      locations.singleWhere((l) => l.key == 'P104').describe,
      'P104 — P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan '
      'odası (MA-Z-4), zemin kat',
    );
  });

  test('merdivene ve asansöre UID bağlanamaz; eski kayıt kaldırılabilir, '
      'kalırsa birleştirme durur', () {
    for (final (key, kind) in [
      ('Z_BATI_MERDIVEN', 'merdiven'),
      ('K1_DOGU_ASANSOR', 'asansör'),
    ]) {
      expect(
        () => bind({}, locations, key, _uid1),
        _bindingError(
          '"$key" bir $kind. Merdivenlere ve asansörlere NFC kartı konmaz; '
          'UID bağlanamaz. Kullanıcı oraya mesafeyle yönlendirilir.',
        ),
      );
    }
    // Önceki sürümden kalan kayıt okunur (kaldırılabilsin diye) ...
    final old = parseBindings(
      '{"P104": "$_uid1", "K1_BATI_ASANSOR": "$_uid2"}',
      locations,
    );
    expect(unbind(old, locations, 'K1_BATI_ASANSOR'), {'P104': _uid1});
    // ... ama seed'e yazılmaz.
    expect(
      () => mergeBindings(pilotSeedSource(), old),
      _bindingError(
        '"K1_BATI_ASANSOR" bir asansör ama bağlama dosyasında UID kaydı '
        'var. Merdivenlere ve asansörlere kart konmaz; kaldırın: '
        'dart run tool/pilot_uid.dart kaldir K1_BATI_ASANSOR',
      ),
    );
  });

  test('bilinmeyen konum hatası yalnızca kart alan konumları sayar', () {
    expect(
      () => bind({}, locations, 'Z_SAG_GIRIS', _uid1),
      throwsA(
        isA<BindingException>().having(
          (e) => e.message,
          'mesaj',
          allOf(
            startsWith(
              'Bilinmeyen konum: "Z_SAG_GIRIS". Etiket konulacak '
              'konumlar: Z_BATI_GIRIS, Z_DOGU_GIRIS, P101,',
            ),
            endsWith('P220, P222.'),
            isNot(contains('MERDIVEN')),
            isNot(contains('ASANSOR')),
          ),
        ),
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
      () => bind({}, locations, 'Z_P105', _uid1),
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
      () => parseBindings('{"P104": "$_uid1", "P202": "$_uid1"}', locations),
      _bindingError('Aynı UID iki konuma bağlı: $_uid1 ("P104" ve "P202").'),
    );
    expect(parseBindings('{"P202": "${_uid2.toLowerCase()}"}', locations), {
      'P202': _uid2,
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
