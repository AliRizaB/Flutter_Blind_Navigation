import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

/// Bellekte tablo tutan, yalnızca `query` çağrısını taklit eden veritabanı.
///
/// `where: 'kolon = ?'`, `orderBy: 'kolon'` ve `limit` desteklenir. Gerçek
/// SQLite davranışını değil, repository'nin sorguyu nasıl kurduğunu ve
/// satırların modele nasıl aktarıldığını doğrular.
class FakeDatabase implements Database {
  final Map<String, List<Map<String, Object?>>> tables;

  /// Sorgulanan tablo adları, çağrı sırasıyla.
  final List<String> queriedTables = [];

  /// Tabloya göre fırlatılacak hata (ör. SQLite hatası).
  final Map<String, Object> failOn = {};

  /// Her sorgudan önce beklenir; geç biten işlemleri taklit etmek için.
  Future<void> Function(String table)? beforeQuery;

  FakeDatabase(this.tables);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    queriedTables.add(table);
    final hook = beforeQuery;
    if (hook != null) await hook(table);
    final error = failOn[table];
    if (error != null) throw error;

    var rows = [...?tables[table]];
    if (where != null) {
      final column = where.split(' = ').first;
      rows = rows.where((r) => r[column] == whereArgs!.single).toList();
    }
    if (orderBy != null) {
      rows.sort((a, b) => (a[orderBy] as int).compareTo(b[orderBy] as int));
    }
    if (limit != null) rows = rows.take(limit).toList();
    return [for (final r in rows) Map.of(r)];
  }

  static const _idColumns = {
    DBConstants.nodeTable: DBConstants.nodeId,
    DBConstants.connectionTable: DBConstants.connectionId,
  };

  /// AUTOINCREMENT kimlik atar; `nodes.node_nfc_id` için UNIQUE kısıtını
  /// taklit eder.
  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final rows = tables.putIfAbsent(table, () => []);
    if (table == DBConstants.settingsTable) {
      // Anahtar birincil anahtardır; ConflictAlgorithm.replace taklidi.
      rows.removeWhere(
        (r) => r[DBConstants.settingKey] == values[DBConstants.settingKey],
      );
      rows.add({...values});
      return rows.length;
    }
    final idColumn = _idColumns[table]!;
    if (table == DBConstants.nodeTable &&
        rows.any(
          (r) => r[DBConstants.nodeNfcId] == values[DBConstants.nodeNfcId],
        )) {
      throw FakeDatabaseException('UNIQUE constraint failed: node_nfc_id');
    }
    final id =
        rows.fold<int>(
          0,
          (m, r) => (r[idColumn] as int) > m ? r[idColumn] as int : m,
        ) +
        1;
    rows.add({...values, idColumn: id});
    return id;
  }

  /// `where: 'kolon = ?'` ile eşleşen satırları günceller.
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final column = where!.split(' = ').first;
    var count = 0;
    for (final row in tables[table] ?? <Map<String, Object?>>[]) {
      if (row[column] == whereArgs!.single) {
        row.addAll(values);
        count++;
      }
    }
    return count;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

/// `init()` çağrılmadan sahte veritabanını döndüren servis.
class FakeDatabaseService extends DatabaseService {
  final Database _fake;

  FakeDatabaseService(this._fake);

  @override
  Database get db => _fake;
}

/// sqflite'ın fırlattığı hatayı taklit eder.
class FakeDatabaseException extends DatabaseException {
  FakeDatabaseException(super.message);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Mikrofonu açmayan STT. Sonuç işleme ([handleResult]) gerçek servisinkidir.
class FakeStt extends SttService {
  final List<String> log;

  FakeStt(this.log) {
    isAvaliable.value = true;
    noSpeechGrace = Duration.zero;
  }

  @override
  Future<void> toggleListening() async {
    log.add('stt.listen');
    beginSession();
    isListening.value = true;
  }

  @override
  Future<void> stopListening() async {
    log.add('stt.stop');
    isListening.value = false;
  }

  @override
  Future<void> setLanguage(AppLanguage language) async =>
      log.add('stt.language.${language.code}');

  /// Tam bir dinleme oturumu: kısmi sonuçlar, ardından nihai sonuç.
  void say(
    String text, {
    List<String> partials = const [],
    List<String> alternatives = const [],
  }) {
    beginSession();
    isListening.value = true;
    for (final p in partials) {
      handleResult(p, isFinal: false);
    }
    handleResult(text, isFinal: true, alternatives: alternatives);
  }
}

/// NFC donanımına dokunmayan servis; tarama yalnızca durum olarak açılır.
/// Etiket okuma [NfcService.reportTag] ile taklit edilir.
class FakeNfc extends NfcService {
  int startCalls = 0;
  int stopCalls = 0;

  /// Sonraki [refreshAvailability] çağrısında dönecek durum (ör. kullanıcı
  /// Ayarlar'dan NFC'yi açtı). `null` ise durum değişmez.
  NfcState? nextState;

  FakeNfc({bool available = true, NfcState? state}) {
    applyState(state ?? (available ? NfcState.enabled : NfcState.disabled));
  }

  @override
  Future<NfcState> refreshAvailability() async {
    if (nextState != null) applyState(nextState!);
    return state.value;
  }

  @override
  Future<void> startSession() async {
    if (!isAvaliable.value || isScanning.value) return;
    startCalls++;
    isScanning.value = true;
  }

  @override
  Future<void> stopSession() async {
    if (!isScanning.value) return;
    stopCalls++;
    isScanning.value = false;
  }
}

/// Ses çıkarmayan TTS; okunan metinleri kaydeder.
class FakeTts extends TtsService {
  final List<String> log;
  final List<String> spoken = [];

  FakeTts(this.log);

  double fakeRate = TtsService.defaultRate;

  @override
  double get rate => fakeRate;

  @override
  Future<void> setRate(double rate) async {
    fakeRate = rate.clamp(TtsService.minRate, TtsService.maxRate).toDouble();
    log.add('tts.rate');
  }

  /// Dile göre cihazda ses olup olmadığı (varsayılan: her dilde hazır).
  TtsVoiceStatus Function(AppLanguage language)? voiceFor;

  @override
  Future<void> setLanguage(AppLanguage language) async {
    log.add('tts.language.${language.code}');
    voiceStatus.value = voiceFor?.call(language) ?? TtsVoiceStatus.ready;
  }

  @override
  Future<void> speak(String text) async {
    log.add('tts.speak');
    spoken.add(text);
  }

  /// Gerçek servis konuşmanın bitmesini ve yankı payını bekler; testte
  /// bekleme yoktur.
  @override
  Future<void> speakAndWait(String text) => speak(text);

  @override
  Future<void> stop() async {
    log.add('tts.stop');
  }
}

/// Bekleyen mikro görevlerin ve sıfır gecikmeli zamanlayıcıların bitmesini
/// bekler.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
