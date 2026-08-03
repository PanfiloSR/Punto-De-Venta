import 'dart:async';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Maneja la base de datos local SQLite (soporte Offline-First).
/// Guarda espejo de productos y una cola de operaciones pendientes de sync.
class LocalDb {
  static final LocalDb _instance = LocalDb._internal();
  factory LocalDb() => _instance;
  LocalDb._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final directory = await getApplicationDocumentsDirectory();
    final path = join(directory.path, 'inventario_local.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            remote_id TEXT,
            name TEXT NOT NULL,
            brand TEXT,
            description TEXT,
            sale_price REAL DEFAULT 0,
            purchase_price REAL DEFAULT 0,
            stock INTEGER DEFAULT 0,
            image_url TEXT,
            synced INTEGER DEFAULT 1,
            PRIMARY KEY (remote_id)
          )
        ''');

        await db.execute('''
          CREATE TABLE sync_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entity TEXT NOT NULL,
            action TEXT NOT NULL,
            payload TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
  }

  // --- Productos: lectura/escritura local ---

  Future<void> upsertProducts(List<Map<String, dynamic>> products) async {
    final db = await database;
    final batch = db.batch();
    for (final p in products) {
      batch.insert(
        'products',
        {
          'remote_id': p['_id'] ?? p['remote_id'],
          'name': p['name'],
          'brand': p['brand'],
          'description': p['description'],
          'sale_price': p['sale_price'],
          'purchase_price': p['purchase_price'],
          'stock': p['stock'],
          'image_url': p['image_url'],
          'synced': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getLocalProducts() async {
    final db = await database;
    return db.query('products');
  }

  // --- Cola de sincronización ---

  Future<void> enqueue(String entity, String action, String jsonPayload) async {
    final db = await database;
    await db.insert('sync_queue', {
      'entity': entity,
      'action': action,
      'payload': jsonPayload,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getPendingSync() async {
    final db = await database;
    return db.query('sync_queue', orderBy: 'created_at ASC');
  }

  Future<void> removeFromQueue(int id) async {
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }
}