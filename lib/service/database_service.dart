import 'package:get/get.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

abstract class DBConstants {
  // Nodes table
  static const String nodeTable = 'nodes';
  static const String nodeId = 'node_id';
  static const String nodeName = 'node_name';
  static const String nodeNfcId = 'node_nfc_id';
  static const String nodeNote = 'node_note';

  // NodeConnections table
  static const String connectionTable = 'node_connections';
  static const String connectionId = 'connection_id';
  static const String startNodeId = 'start_node_id';
  static const String destinationNodeId = 'destination_node_id';
  static const String distanceMeters = 'distance_meters';
  static const String direction = 'direction';
  static const String doorSide = 'door_side';
  static const String connectionNote = 'connection_note';

  // Settings table (anahtar-değer: konuşma hızı, adım uzunluğu)
  static const String settingsTable = 'settings';
  static const String settingKey = 'key';
  static const String settingValue = 'value';
}

class DatabaseService extends GetxService {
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
    final database = await openDatabase(
      path,
      version: 3,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );

    return database;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''CREATE TABLE ${DBConstants.nodeTable} (
        ${DBConstants.nodeId} INTEGER PRIMARY KEY AUTOINCREMENT,
        ${DBConstants.nodeName} TEXT NOT NULL,
        ${DBConstants.nodeNfcId} TEXT UNIQUE NOT NULL,
        ${DBConstants.nodeNote} TEXT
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
        $_doorSideColumn,
        ${DBConstants.connectionNote} TEXT,

        FOREIGN KEY(${DBConstants.startNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE,
        FOREIGN KEY(${DBConstants.destinationNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE
      )
''');
    await _createSettingsTable(db);

    // For faster look-ups Index tables are created
    db.execute(
      'CREATE INDEX idx_nodes_nfc ON ${DBConstants.nodeTable} (${DBConstants.nodeNfcId})',
    );

    db.execute(
      'CREATE INDEX idx_conn_start ON ${DBConstants.connectionTable} (${DBConstants.startNodeId})',
    );
  }

  /// Sürüm 2: hedefe varınca kapının tarafı (`left`, `right`, `front`,
  /// boş = söylenmez).
  static const _doorSideColumn =
      '${DBConstants.doorSide} TEXT CHECK '
      "(${DBConstants.doorSide} IN ('left', 'right', 'front'))";

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE ${DBConstants.connectionTable} '
        'ADD COLUMN $_doorSideColumn',
      );
    }
    if (oldVersion < 3) {
      // Sürüm 3: noktaya ve yola uyarı notu ("Dikkat: merdiven başı"),
      // kullanıcı ayarları tablosu.
      await db.execute(
        'ALTER TABLE ${DBConstants.nodeTable} '
        'ADD COLUMN ${DBConstants.nodeNote} TEXT',
      );
      await db.execute(
        'ALTER TABLE ${DBConstants.connectionTable} '
        'ADD COLUMN ${DBConstants.connectionNote} TEXT',
      );
      await _createSettingsTable(db);
    }
  }

  static Future<void> _createSettingsTable(Database db) => db.execute(
    'CREATE TABLE ${DBConstants.settingsTable} ('
    '${DBConstants.settingKey} TEXT PRIMARY KEY, '
    '${DBConstants.settingValue} TEXT NOT NULL)',
  );
}
