import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'local_db.dart';

class ApiService {
  final LocalDb _localDb = LocalDb();

  // ⚠️ REVISAR CON 'ipconfig' EN CMD Y COLOCAR LA IP REAL DE TU PC
  String get _baseUrl {
    if (kIsWeb) {
      return 'http://localhost:3000';
    } else {
      return 'http://192.168.0.15:3000'; // <- Actualiza esta IP si cambió
    }
  }

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );

  Future<Map<String, String>> _getHeaders() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken(false);

    if (token == null) {
      debugPrint(
          "⚠️ [ApiService] Alerta: No se encontró token JWT en el usuario de Firebase.");
    }

    return {
      "Content-Type": "application/json",
      "Accept": "application/json",
      if (token != null) "Authorization": "Bearer $token",
    };
  }

  void _logDioError(String contexto, Object e) {
    if (e is DioException) {
      debugPrint("❌ [$contexto] status: ${e.response?.statusCode}");
      debugPrint("❌ [$contexto] body backend: ${e.response?.data}");
      debugPrint("❌ [$contexto] tipo: ${e.type}");
    } else {
      debugPrint("❌ [$contexto] error inesperado: $e");
    }
  }

  // ============================================================
  // MÓDULO DE PRODUCTOS (CRUD + VENTA) con soporte Offline-First
  // ============================================================

  Future<List<dynamic>> obtenerProductos() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/productos',
        options: Options(headers: headers),
      );

      if (response.statusCode == 200) {
        final productos = List<Map<String, dynamic>>.from(response.data);
        await _localDb.upsertProducts(productos);
        debugPrint("✅ Productos cargados exitosamente desde MongoDB Atlas");
        return productos;
      }
    } catch (e) {
      _logDioError('obtenerProductos', e);
    }

    debugPrint("📦 Cargando productos desde LocalDb (modo offline)...");
    return await _localDb.getLocalProducts();
  }

  Future<bool> crearProducto(Map<String, dynamic> datosProducto) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/productos',
        data: datosProducto,
        options: Options(headers: headers),
      );
      return response.statusCode == 201;
    } catch (e) {
      _logDioError('crearProducto', e);
      if (e is DioException && e.response == null) {
        await _localDb.enqueue('product', 'create', datosProducto.toString());
      }
      return false;
    }
  }

  Future<bool> actualizarProducto(
    String id,
    Map<String, dynamic> datosProducto,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.put(
        '$_baseUrl/productos/$id',
        data: datosProducto,
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('actualizarProducto', e);
      if (e is DioException && e.response == null) {
        await _localDb.enqueue(
            'product', 'update', {'_id': id, ...datosProducto}.toString());
      }
      return false;
    }
  }

  Future<bool> venderProducto(String id, num cantidad) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.patch(
        '$_baseUrl/productos/$id/vender',
        data: {'cantidad': cantidad},
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('venderProducto', e);
      return false;
    }
  }

  Future<bool> eliminarProducto(String id) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.delete(
        '$_baseUrl/productos/$id',
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('eliminarProducto', e);
      return false;
    }
  }

  // ============================================================
  // MÓDULO DE PROVEEDORES (CRUD COMPLETO) con soporte Offline-First
  // ============================================================

  Future<List<dynamic>> obtenerProveedores() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/proveedores',
        options: Options(headers: headers),
      );
      if (response.statusCode == 200) {
        final proveedores = List<dynamic>.from(response.data);
        await _localDb.upsertProviders(proveedores);
        debugPrint("✅ Proveedores cargados exitosamente desde MongoDB Atlas");
        return proveedores;
      }
    } catch (e) {
      _logDioError('obtenerProveedores', e);
    }

    debugPrint("📦 Cargando proveedores desde LocalDb (modo offline)...");
    return await _localDb.getLocalProviders();
  }

  Future<bool> crearProveedor(Map<String, dynamic> datosProveedor) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/proveedores',
        data: datosProveedor,
        options: Options(headers: headers),
      );
      return response.statusCode == 201 || response.statusCode == 200;
    } catch (e) {
      _logDioError('crearProveedor', e);
      if (e is DioException && e.response == null) {
        await _localDb.enqueue('provider', 'create', datosProveedor.toString());
      }
      return false;
    }
  }

  Future<bool> actualizarProveedor(
    String id,
    Map<String, dynamic> datosProveedor,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.put(
        '$_baseUrl/proveedores/$id',
        data: datosProveedor,
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('actualizarProveedor', e);
      if (e is DioException && e.response == null) {
        await _localDb.enqueue(
            'provider', 'update', {'_id': id, ...datosProveedor}.toString());
      }
      return false;
    }
  }

  Future<bool> eliminarProveedor(String id) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.delete(
        '$_baseUrl/proveedores/$id',
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('eliminarProveedor', e);
      return false;
    }
  }

  // ============================================================
  // MÓDULO DE USUARIOS
  // ============================================================

  Future<List<dynamic>> obtenerUsuarios() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/usuarios',
        options: Options(headers: headers),
      );
      if (response.statusCode == 200) {
        return response.data;
      }
    } catch (e) {
      _logDioError('obtenerUsuarios', e);
    }
    return [];
  }

  Future<bool> actualizarUsuario(
      String id, Map<String, dynamic> datosUsuario) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.put(
        '$_baseUrl/usuarios/$id',
        data: datosUsuario,
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('actualizarUsuario', e);
      return false;
    }
  }

  Future<Map<String, dynamic>?> verificarTest() async {
    try {
      final response = await _dio.get('$_baseUrl/');
      return response.data;
    } catch (e) {
      _logDioError('verificarTest', e);
      return null;
    }
  }

  // ============================================================
  // MÓDULO DE VENTAS (HISTORIAL Y CREACIÓN)
  // ============================================================

  /// Obtiene el historial de ventas desde la API
  Future<List<dynamic>> obtenerVentas() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/ventas', // O '$_baseUrl/api/ventas' según tu server.js
        options: Options(headers: headers),
      );

      if (response.statusCode == 200) {
        debugPrint("✅ Ventas cargadas exitosamente desde MongoDB Atlas");
        return List<dynamic>.from(response.data);
      }
    } catch (e) {
      _logDioError('obtenerVentas', e);
    }
    return [];
  }

  /// Guarda una nueva venta completa con sus items en MongoDB Atlas
  Future<bool> crearVenta(Map<String, dynamic> datosVenta) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/ventas', // O '$_baseUrl/api/ventas' según tu server.js
        data: datosVenta,
        options: Options(headers: headers),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        debugPrint("✅ Venta guardada correctamente en MongoDB Atlas");
        return true;
      }
    } catch (e) {
      _logDioError('crearVenta', e);
      if (e is DioException && e.response == null) {
        // Encolar para sincronización offline si aplica
        await _localDb.enqueue('sale', 'create', datosVenta.toString());
      }
    }
    return false;
  }
}