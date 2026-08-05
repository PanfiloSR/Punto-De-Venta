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
      return 'http://10.0.108.117:3000'; // <- Actualiza esta IP si cambió
    }
  }

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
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

  // Helper centralizado para loguear el motivo REAL de un fallo de Dio.
  // Imprime status code + body que regresó el backend (no solo el mensaje genérico de Dio).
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
        debugPrint("✅ Productos cargados exitosamente desde MongoDB");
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
      // Solo se encola offline si es un problema de conexión, no si el backend rechazó los datos (4xx).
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
  // MÓDULO DE PROVEEDORES (CRUD COMPLETO)
  // ============================================================

  Future<List<dynamic>> obtenerProveedores() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/providers',
        options: Options(headers: headers),
      );
      if (response.statusCode == 200) {
        return response.data;
      }
    } catch (e) {
      _logDioError('obtenerProveedores', e);
    }
    return [];
  }

  Future<bool> crearProveedor(Map<String, dynamic> datosProveedor) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/providers',
        data: datosProveedor,
        options: Options(headers: headers),
      );
      return response.statusCode == 201 || response.statusCode == 200;
    } catch (e) {
      _logDioError('crearProveedor', e);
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
        '$_baseUrl/providers/$id',
        data: datosProveedor,
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('actualizarProveedor', e);
      return false;
    }
  }

  Future<bool> eliminarProveedor(String id) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.delete(
        '$_baseUrl/providers/$id',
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

  // Prueba de conexión con el backend (usada en el TestScreen)
  Future<Map<String, dynamic>?> verificarTest() async {
    try {
      final response = await _dio.get('$_baseUrl/');
      return response.data;
    } catch (e) {
      _logDioError('verificarTest', e);
      return null;
    }
  }
}
