import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'inspection_model.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('inspections.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
    CREATE TABLE tbl_inspections (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      property_name TEXT,
      description TEXT,
      rating TEXT,
      latitude REAL,
      longitude REAL,
      date_created TEXT,
      photos TEXT
    )
    ''');
  }

  Future<int> create(Inspection inspection) async {
    final db = await instance.database;
    return await db.insert('tbl_inspections', inspection.toMap());
  }

  Future<Inspection> read(int id) async {
    final db = await instance.database;
    final maps = await db.query(
      'tbl_inspections',
      columns: null,
      where: 'id = ?',
      whereArgs: [id],
    );

    if (maps.isNotEmpty) {
      return Inspection.fromMap(maps.first);
    } else {
      throw Exception('ID $id not found');
    }
  }

  Future<List<Inspection>> readAllInspections() async {
    final db = await instance.database;
    final result = await db.query(
      'tbl_inspections',
      orderBy: 'date_created DESC',
    );
    return result.map((json) => Inspection.fromMap(json)).toList();
  }

  Future<int> update(Inspection inspection) async {
    final db = await instance.database;
    return db.update(
      'tbl_inspections',
      inspection.toMap(),
      where: 'id = ?',
      whereArgs: [inspection.id],
    );
  }

  Future<int> delete(int id) async {
    final db = await instance.database;
    return await db.delete('tbl_inspections', where: 'id = ?', whereArgs: [id]);
  }
}
