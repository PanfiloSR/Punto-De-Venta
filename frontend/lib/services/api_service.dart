import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'local_db.dart';

class ApiService {
  final LocalDb _localDb = LocalDb();

  String get _baseUrl {
    if (kIsWeb) {
      return 'http://localhost:3000';
    } else {
      return 'http://192.168.0.21:3000';
    }
  }

  final Dio _dio = Dio();

  Future<Map<String, String>> _getHeaders() async {
    // getIdToken(false) = usa el token cacheado si sigue vigente, no fuerza red.
    final token = await FirebaseAuth.instance.currentUser?.getIdToken(false);
    return {
      "Content-Type": "application/json",
      "Accept": "application/json",
      if (token != null) "Authorization": "Bearer $token",
    };
  }

  // --- MÓDULO DE PRODUCTOS (CRUD + VENTA) con soporte Offline-First ---

  // 1. CONSULTA (Read): intenta remoto, si falla usa cache local
  Future<List<dynamic>> obtenerProductos() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/productos',
        options: Options(headers: headers, sendTimeout: const Duration(seconds: 5)),
      );
      if (response.statusCode == 200) {
        final productos = List<Map<String, dynamic>>.from(response.data);
        await _localDb.upsertProducts(productos);
        return productos;
      }
    } catch (e) {
      debugPrint("Sin conexión o error al obtener productos: $e");
    }
    // Fallback: catálogo local guardado en la última sincronización
    return _localDb.getLocalProducts();
  }

  // 2. ALTA (Create): si falla la red, se encola para sync posterior
  Future<bool> crearProducto(Map<String, dynamic> datosProducto) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/productos',
        data: jsonEncode(datosProducto),
        options: Options(headers: headers),
      );
      return response.statusCode == 201;
    } catch (e) {
      debugPrint("Sin conexión, encolando creación de producto: $e");
      await _localDb.enqueue('product', 'create', jsonEncode(datosProducto));
      return false;
    }
  }

  // 3. MODIFICACIÓN (Update)
  Future<bool> actualizarProducto(
    String id,
    Map<String, dynamic> datosProducto,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.put(
        '$_baseUrl/productos/$id',
        data: jsonEncode(datosProducto),
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Sin conexión, encolando actualización de producto: $e");
      await _localDb.enqueue('product', 'update', jsonEncode({'_id': id, ...datosProducto}));
      return false;
    }
  }

  // 4. VENDER (Disminuir inventario)
  Future<bool> venderProducto(String id, int cantidad) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.patch(
        '$_baseUrl/productos/$id/vender',
        data: jsonEncode({'cantidad': cantidad}),
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Error al vender: $e");
      return false;
    }
  }

  // 5. BAJA (Delete)
  Future<bool> eliminarProducto(String id) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.delete(
        '$_baseUrl/productos/$id',
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Error al eliminar: $e");
      return false;
    }
  }

  // Prueba de conexión con el backend (usada en el TestScreen)
  Future<Map<String, dynamic>?> verificarTest() async {
    try {
      final response = await _dio.get('$_baseUrl/');
      return response.data;
    } catch (e) {
      return null;
    }
  }
}