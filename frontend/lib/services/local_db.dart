import 'dart:async';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../utils/producto_identidad.dart';

/// Maneja la base de datos local SQLite (soporte Offline-First).
/// Guarda espejo de productos y proveedores, más una cola de
/// operaciones pendientes de sincronizar.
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
      version: 5, // Se agregó la tabla de proveedores
      onCreate: (db, version) async {
        await _crearTablas(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Es solo caché local (Mongo es la fuente de verdad), así que en vez
        // de migrar columna por columna entre versiones intermedias,
        // recreamos limpio y la próxima sincronización repuebla todo.
        await db.execute('DROP TABLE IF EXISTS products');
        await db.execute('DROP TABLE IF EXISTS providers');
        await db.execute('DROP TABLE IF EXISTS sync_queue');
        await _crearTablas(db);
      },
    );
  }

  Future<void> _crearTablas(Database db) async {
    await db.execute('''
      CREATE TABLE products (
        remote_id TEXT,
        name TEXT NOT NULL,
        brand TEXT,
        description TEXT,
        bar_code TEXT,
        sale_price REAL DEFAULT 0,
        purchase_price REAL DEFAULT 0,
        stock REAL DEFAULT 0,
        min_stock REAL DEFAULT 0,
        unit TEXT DEFAULT 'pza',
        is_waste_susceptible INTEGER DEFAULT 0,
        is_fractional INTEGER DEFAULT 0,
        provider_id TEXT,
        synced INTEGER DEFAULT 1,
        PRIMARY KEY (remote_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE providers (
        remote_id TEXT,
        name TEXT NOT NULL,
        contact_name TEXT,
        email TEXT,
        phone TEXT,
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
  }

  // --- Productos: lectura/escritura local ---

  // Extrae el _id del proveedor sin importar si Mongo lo devolvió
  // poblado (objeto {_id, name, ...}) o crudo (string)
  String? _extraerProviderId(dynamic providerId) {
    if (providerId == null) return null;
    if (providerId is Map) return providerId['_id']?.toString();
    return providerId.toString();
  }

  // Mongo devuelve Decimal128 como {"$numberDecimal": "18.5"} en JSON puro,
  // o como número directo si Dio ya lo parseó. Este helper cubre ambos casos.
  double _extraerNumero(dynamic valor) {
    if (valor == null) return 0.0;
    if (valor is num) return valor.toDouble();
    if (valor is Map && valor.containsKey('\$numberDecimal')) {
      return double.tryParse(valor['\$numberDecimal'].toString()) ?? 0.0;
    }
    return double.tryParse(valor.toString()) ?? 0.0;
  }

  Future<void> upsertProducts(List<Map<String, dynamic>> products) async {
    final db = await database;
    final batch = db.batch();
    for (final p in products) {
      final id = productoId(p);
      if (id == null) continue;
      batch.insert(
        'products',
        {
          'remote_id': id,
          'name': p['name'],
          'brand': p['brand'],
          'description': p['description'],
          'bar_code': p['bar_code'],
          'sale_price': _extraerNumero(p['sale_price']),
          'purchase_price': _extraerNumero(p['purchase_price']),
          'stock': _extraerNumero(p['stock']),
          'min_stock': _extraerNumero(p['min_stock']),
          'unit': p['unit'] ?? 'pza',
          'is_waste_susceptible': (p['is_waste_susceptible'] == true) ? 1 : 0,
          'is_fractional': (p['is_fractional'] == true) ? 1 : 0,
          'provider_id': _extraerProviderId(p['provider_id']),
          'synced': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getLocalProducts() async {
    final db = await database;
    final filas = await db.query('products');
    return filas.map(normalizarProducto).whereType<Map<String, dynamic>>().toList();
  }

  // --- Proveedores: lectura/escritura local ---

  Future<void> upsertProviders(List<dynamic> providers) async {
    final db = await database;
    final batch = db.batch();
    for (final p in providers) {
      batch.insert(
        'providers',
        {
          'remote_id': p['_id'] ?? p['remote_id'],
          'name': p['name'],
          'contact_name': p['contact_name'],
          'email': p['email'],
          'phone': p['phone'],
          'synced': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getLocalProviders() async {
    final db = await database;
    final filas = await db.query('providers');
    return filas.map((p) => <String, dynamic>{...p, '_id': p['remote_id']}).toList();
  }

  // --- Cola de sincronización (compartida entre productos y proveedores) ---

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