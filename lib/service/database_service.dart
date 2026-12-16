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
  static const String nodeKey = 'node_key';
  static const String nodePlanCode = 'plan_code';
  static const String nodeKind = 'node_kind';
  static const String nodeFacingHeading = 'facing_heading';
  static const String nodeTransitionGroup = 'transition_group';

  // NodeConnections table
  static const String connectionTable = 'node_connections';
  static const String connectionId = 'connection_id';
  static const String startNodeId = 'start_node_id';
  static const String destinationNodeId = 'destination_node_id';
  static const String distanceMeters = 'distance_meters';
  static const String direction = 'direction';
  static const String heading = 'heading';
}

class DatabaseService extends GetxService {
  /// Şema sürümü.
  ///
  /// - 1: `nodes` + `node_connections`. Sürüm 1'in ilk dağıtımında
  ///   `nodes.arrival_note` yoktu, sonradan `_onCreate`'e eklendi.
  /// - 2: `nodes` tablosuna `floor` (kat, zemin = 0) ve `door_number`
  ///   (kapı numarası, metin) eklendi; eksikse `arrival_note` eklenir.
  /// - 3: `node_nfc_id` boş olabilir (etiketi henüz bağlanmamış nokta veya
  ///   etiketsiz ara nokta). `nodes` tablosuna `node_key`, `plan_code`,
  ///   `node_kind`, `facing_heading`, `transition_group`;
  ///   `node_connections` tablosuna `heading` eklendi.
  static const int schemaVersion = 3;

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
      onOpen: options.onOpen,
    );

    return database;
  }

  /// Uygulamanın ve testlerin kullandığı açılış ayarları: sürüm, yabancı
  /// anahtarlar, oluşturma ve geçiş.
  ///
  /// Yabancı anahtarlar `onOpen`'da açılır: sürüm 3 geçişi `nodes` tablosunu
  /// yeniden kurar ve bu sırada açık olurlarsa eski tabloyu silmek bağlı
  /// tüm bağlantıları da silerdi. `PRAGMA foreign_keys` transaction içinde
  /// değiştirilemediği için geçişten önce kapalı tutulur.
  static OpenDatabaseOptions openOptions() => OpenDatabaseOptions(
    version: schemaVersion,
    onConfigure: (db) async {
      await db.execute('PRAGMA foreign_keys = OFF');
    },
    onCreate: _onCreate,
    onUpgrade: _onUpgrade,
    onOpen: (db) async {
      await db.execute('PRAGMA foreign_keys = ON');
    },
  );

  /// `nodes` tablosunun güncel tanımı. [table] yeniden kurulumda geçici adı
  /// vermek için kullanılır.
  static String _nodesTableSql(String table) =>
      '''CREATE TABLE $table (
        ${DBConstants.nodeId} INTEGER PRIMARY KEY AUTOINCREMENT,
        ${DBConstants.nodeName} TEXT NOT NULL,
        ${DBConstants.nodeNfcId} TEXT UNIQUE,
        ${DBConstants.nodeArrivalNote} TEXT,
        ${DBConstants.nodeFloor} INTEGER,
        ${DBConstants.nodeDoorNumber} TEXT,
        ${DBConstants.nodeKey} TEXT UNIQUE,
        ${DBConstants.nodePlanCode} TEXT,
        ${DBConstants.nodeKind} TEXT CHECK (${DBConstants.nodeKind} in (
          'room', 'entrance', 'elevator', 'stairs', 'waypoint'
        )),
        ${DBConstants.nodeFacingHeading} INTEGER CHECK (
          ${DBConstants.nodeFacingHeading} BETWEEN 0 AND 359
        ),
        ${DBConstants.nodeTransitionGroup} TEXT,
        CHECK (${DBConstants.nodeKind} IS NOT 'waypoint'
          OR ${DBConstants.nodeNfcId} IS NULL)
      )''';

  static const _headingColumnSql =
      '${DBConstants.heading} INTEGER CHECK '
      '(${DBConstants.heading} BETWEEN 0 AND 359)';

  static const _nodesNfcIndexSql =
      'CREATE INDEX idx_nodes_nfc ON ${DBConstants.nodeTable} '
      '(${DBConstants.nodeNfcId})';

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute(_nodesTableSql(DBConstants.nodeTable));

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
        $_headingColumnSql,

        FOREIGN KEY(${DBConstants.startNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE,
        FOREIGN KEY(${DBConstants.destinationNodeId}) REFERENCES ${DBConstants.nodeTable} (${DBConstants.nodeId}) ON DELETE CASCADE
      )
''');
    // For faster look-ups Index tables are created
    await db.execute(_nodesNfcIndexSql);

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
    if (oldVersion < 3) await _upgradeToV3(db);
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

  /// `node_nfc_id`'nin `NOT NULL` kısıtı SQLite'ta `ALTER TABLE` ile
  /// kaldırılamaz; tablo SQLite'ın önerdiği yolla yeniden kurulur: yeni
  /// tablo, satırları aynı `node_id` ile kopyalama, eskisini silme, yeniden
  /// adlandırma. Yabancı anahtarlar bu sırada kapalıdır ([openOptions]);
  /// `node_connections` satırları aynı kimliklere bağlı kalır ve sonunda
  /// `foreign_key_check` ile doğrulanır.
  static Future<void> _upgradeToV3(DatabaseExecutor db) async {
    const temp = 'nodes_v3';
    const copied = [
      DBConstants.nodeId,
      DBConstants.nodeName,
      DBConstants.nodeNfcId,
      DBConstants.nodeArrivalNote,
      DBConstants.nodeFloor,
      DBConstants.nodeDoorNumber,
    ];
    final columns = copied.join(', ');
    await db.execute(_nodesTableSql(temp));
    await db.execute(
      'INSERT INTO $temp ($columns) '
      'SELECT $columns FROM ${DBConstants.nodeTable}',
    );
    await db.execute('DROP TABLE ${DBConstants.nodeTable}');
    await db.execute('ALTER TABLE $temp RENAME TO ${DBConstants.nodeTable}');
    await db.execute(_nodesNfcIndexSql);

    await db.execute(
      'ALTER TABLE ${DBConstants.connectionTable} ADD COLUMN $_headingColumnSql',
    );

    final broken = await db.rawQuery('PRAGMA foreign_key_check');
    if (broken.isNotEmpty) {
      throw StateError(
        'Sürüm 3 geçişi sonrası yabancı anahtar hatası: $broken',
      );
    }
  }
}
