import 'package:get/get.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

abstract class DBConstants {
  // Nodes table
  static const String nodeTable = 'nodes';
  static const String nodeId = 'node_id';
  static const String nodeName = 'node_name';
  static const String nodeNfcId = 'node_nfc_id';
  static const String nodeArrivalNote = 'arrival_note';
  static const String nodeFloor = 'floor';
  static const String nodeDoorNumber = 'door_number';

  // NodeConnections table
  static const String connectionTable = 'node_connections';
  static const String connectionId = 'connection_id';
  static const String startNodeId = 'start_node_id';
  static const String destinationNodeId = 'destination_node_id';
  static const String distanceMeters = 'distance_meters';
  static const String direction = 'direction';
}

class DatabaseService extends GetxService {
  /// Şema sürümü.
  ///
  /// - 1: `nodes` + `node_connections`. Sürüm 1'in ilk dağıtımında
  ///   `nodes.arrival_note` yoktu, sonradan `_onCreate`'e eklendi.
  /// - 2: `nodes` tablosuna `floor` (kat, zemin = 0) ve `door_number`
  ///   (kapı numarası, metin) eklendi; eksikse `arrival_note` eklenir.
  static const int schemaVersion = 2;

  static Database? _db;

  Database get db => _db!;

  Future<DatabaseService> init() async {
    if (_db != null) return this;
    _db = await getDatabase();
    return this;
  }

  Future<Database> getDatabase() async {
    final databaseDirectory = await getDatabasesPath();
    final path = join(databaseDirectory, "nodes_db.db");
    final options = openOptions();
    final database = await openDatabase(
      path,
      version: options.version,
      onConfigure: options.onConfigure,
      onCreate: options.onCreate,
      onUpgrade: options.onUpgrade,
    );

    return database;
  }

  /// Uygulamanın ve testlerin kullandığı açılış ayarları: sürüm, yabancı
  /// anahtarlar, oluşturma ve geçiş.
  static OpenDatabaseOptions openOptions() => OpenDatabaseOptions(
    version: schemaVersion,
    onConfigure: (db) async {
      await db.execute('PRAGMA foreign_keys = ON');
    },
    onCreate: _onCreate,
    onUpgrade: _onUpgrade,
  );

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''CREATE TABLE ${DBConstants.nodeTable} (
        ${DBConstants.nodeId} INTEGER PRIMARY KEY AUTOINCREMENT,
        ${DBConstants.nodeName} TEXT NOT NULL,
        ${DBConstants.nodeNfcId} TEXT UNIQUE NOT NULL,
        ${DBConstants.nodeArrivalNote} TEXT,
        ${DBConstants.nodeFloor} INTEGER,
        ${DBConstants.nodeDoorNumber} TEXT
      )''');

    await db.execute('''
      CREATE TABLE ${DBConstants.connectionTable} (
        ${DBConstants.connectionId} INTEGER PRIMARY KEY AUTOINCREMENT,
        ${DBConstants.startNodeId} INTEGER NOT NULL,
        ${DBConstants.destinationNodeId} INTEGER NOT NULL,
        ${DBConstants.distanceMeters} REAL NOT NULL CHECK (${DBConstants.distanceMeters} > 0),
        ${DBConstants.direction} TEXT NOT NULL CHECK (${DBConstants.direction} in (
          'left', 'right', 
          'forward', 'backward',
          'up_stairs', 'down_stairs',
          'up_elevator', 'down_elevator'
        )),

        FOREIGN KEY(${DBConstants.startNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE,
        FOREIGN KEY(${DBConstants.destinationNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE
      )
''');
    // For faster look-ups Index tables are created
    await db.execute(
      'CREATE INDEX idx_nodes_nfc ON ${DBConstants.nodeTable} (${DBConstants.nodeNfcId})',
    );

    await db.execute(
      'CREATE INDEX idx_conn_start ON ${DBConstants.connectionTable} (${DBConstants.startNodeId})',
    );
  }

  /// Var olan kurulumları veri silmeden taşır. sqflite bunu bir transaction
  /// içinde çalıştırır; bir adım başarısız olursa sürüm yükselmez.
  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) await _addMissingNodeColumns(db);
  }

  /// `nodes` tablosuna eksik sütunları ekler. Sürüm 1 iki farklı biçimde
  /// dağıtıldığı için her sütun ayrı ayrı kontrol edilir. Var olan sütun ve
  /// satırlara dokunulmaz; eski satırlarda yeni sütunlar `NULL` kalır.
  static Future<void> _addMissingNodeColumns(DatabaseExecutor db) async {
    final info = await db.rawQuery(
      'PRAGMA table_info(${DBConstants.nodeTable})',
    );
    final existing = {for (final row in info) row['name'] as String};
    const columns = {
      DBConstants.nodeArrivalNote: 'TEXT',
      DBConstants.nodeFloor: 'INTEGER',
      DBConstants.nodeDoorNumber: 'TEXT',
    };
    for (final MapEntry(key: column, value: type) in columns.entries) {
      if (existing.contains(column)) continue;
      await db.execute(
        'ALTER TABLE ${DBConstants.nodeTable} ADD COLUMN $column $type',
      );
    }
  }

  // TODO: QUERYYING Add Here or Make a special Repository
}
