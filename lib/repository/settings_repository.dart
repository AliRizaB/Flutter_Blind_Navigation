import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/service/database_service.dart';

/// Kullanıcı ayarlarının anahtarları.
abstract class SettingKeys {
  /// TTS konuşma hızı (flutter_tts: 0.0–1.0, varsayılan 0.5).
  static const speechRate = 'speech_rate';

  /// Adım uzunluğu (metre); metreyi yaklaşık adıma çevirmek için.
  static const stepLength = 'step_length_m';
}

/// `settings` tablosu: kalıcı kullanıcı ayarları (anahtar-değer).
class SettingsRepository {
  final DatabaseExecutor _db;

  SettingsRepository(this._db);

  Future<double?> getDouble(String key) async {
    final rows = await _db.query(
      DBConstants.settingsTable,
      where: '${DBConstants.settingKey} = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return double.tryParse(rows.first[DBConstants.settingValue] as String);
  }

  Future<void> setDouble(String key, double value) async {
    await _db.insert(DBConstants.settingsTable, {
      DBConstants.settingKey: key,
      DBConstants.settingValue: '$value',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
