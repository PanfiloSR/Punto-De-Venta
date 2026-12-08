import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'local_db.dart';
import '../utils/parsers.dart';
import '../utils/producto_identidad.dart';

class ApiService {
  final LocalDb _localDb = LocalDb();

  /// Guarda el mensaje de error legible (extraído del backend) de la
  /// última operación que falló, para que la UI pueda mostrarlo tal
  /// cual sin tener que repetir el parseo del error en cada pantalla.
  String? ultimoError;

  // En Chrome local se utiliza el backend local; Android conserva Render.
  // Para otros despliegues se puede indicar --dart-define=API_BASE_URL=...
  String get _baseUrl {
    const configurada = String.fromEnvironment('API_BASE_URL');
    if (configurada.isNotEmpty) return configurada.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }

  Future<Map<int, String>> obtenerCategoriasPg() async {
    final r = await _dio.get('$_baseUrl/api/products/categorias',
        options: Options(headers: await _getHeaders()));
    final categorias = <int, String>{};
    for (final c in r.data as List) {
      final id = int.tryParse('${c['id']}');
      if (id != null) categorias[id] = '${c['nombre']}';
    }
    return categorias;
  }

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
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

  /// Convierte el error crudo de Dio/backend en un mensaje entendible
  /// para el usuario. Detecta casos comunes como llaves duplicadas de
  /// Mongo (E11000) y devuelve algo accionable en vez del JSON crudo.
  String _mensajeAmigable(Object e) {
    if (e is DioException) {
      final dynamic data = e.response?.data;
      final String crudo = data is Map
          ? (data['detalle'] ?? data['error'] ?? data['mensaje'] ?? data.toString())
              .toString()
          : data?.toString() ?? e.message ?? '';

      // Índice único duplicado en MongoDB, ej: bar_code, sku, etc.
      final RegExp dupKeyPattern =
          RegExp(r'index:\s*([a-zA-Z_]+)_\d+.*?dup key.*?"([^"]*)"');
      final match = dupKeyPattern.firstMatch(crudo);
      if (crudo.contains('E11000') && match != null) {
        final String campo = match.group(1) ?? 'valor';
        final String valor = match.group(2) ?? '';
        final String campoLegible = {
              'bar_code': 'código de barras',
            }[campo] ??
            campo;
        return 'Ya existe un producto con ese $campoLegible ($valor). Usa uno distinto o edita el producto existente.';
      }

      if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
        return 'No tienes permisos o tu sesión expiró. Vuelve a iniciar sesión.';
      }

      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.response == null) {
        return 'No se pudo conectar con el servidor. Revisa tu conexión.';
      }

      return crudo.isNotEmpty ? crudo : 'Ocurrió un error al guardar.';
    }
    return e.toString();
  }

  // El perfil y los permisos se consultan siempre al servidor.
  // No se confía en roles guardados en Flutter.
  Future<Map<String, dynamic>> obtenerMiPerfil() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('No se encontró una sesión de Firebase activa.');
    }
    final response = await _dio.get(
      '$_baseUrl/usuarios/me',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    if (response.data is! Map) {
      throw StateError('El backend devolvió un perfil inválido.');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }

  // ============================================================
  // MÓDULO DE PRODUCTOS (CRUD + VENTA) con soporte Offline-First
  // ============================================================

  /// Reporta al agente de seguridad un login correcto. Nunca debe afectar el login.
  Future<void> reportarLoginExitoso() async {
    try {
      await _dio.post(
        '$_baseUrl/api/seguridad/login-exitoso',
        options: Options(
          headers: await _getHeaders(),
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
    } catch (_) {}
  }

  /// Reporta un intento fallido (credenciales rechazadas por Firebase).
  Future<void> reportarLoginFallido(String email) async {
    try {
      await _dio.post(
        '$_baseUrl/api/seguridad/login-fallido',
        data: {'email': email},
        options: Options(
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
    } catch (_) {}
  }

  Future<List<dynamic>> obtenerProductos({bool soloEnLinea = false}) async {
    ultimoError = null;
    try {
      final headers = await _getHeaders();
      if (!headers.containsKey('Authorization')) {
        ultimoError = 'Inicia sesión para consultar el inventario.';
        return [];
      }
      final response = await _dio.get(
        '$_baseUrl/api/products',
        options: Options(headers: headers),
      );
      if (response.statusCode == 200) {
        final productos = (response.data as List)
            .whereType<Map>()
            .map(normalizarProducto)
            .whereType<Map<String, dynamic>>()
            .toList();
        if (!kIsWeb) {
          // Una falla de SQLite no debe descartar datos válidos de Node.
          try {
            await _localDb.upsertProducts(productos);
          } catch (e) {
            _logDioError('cacheProductos', e);
          }
        }
        return productos;
      }
    } catch (e) {
      _logDioError('obtenerProductos', e);
      ultimoError = _mensajeAmigable(e);
      // Nunca mostrar una caché como si fuera una respuesta autorizada.
      if (e is! DioException || e.response != null) return [];
    }
    if (kIsWeb || soloEnLinea || FirebaseAuth.instance.currentUser == null) return [];
    try {
      return await _localDb.getLocalProducts();
    } catch (e) {
      _logDioError('leerCacheProductos', e);
      return [];
    }
  }

    /// Consulta Open Food Facts a través de NUESTRO backend (no directo).
  /// Devuelve:
  ///  - un mapa con 'encontrado': true/false cuando la consulta funcionó,
  ///  - null si hubo un error (el mensaje queda en [ultimoError]).
  Future<Map<String, dynamic>?> consultarOpenFoodFacts(String codigo) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        '$_baseUrl/api/openfoodfacts/${Uri.encodeComponent(codigo)}',
        options: Options(
          headers: headers,
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      ultimoError = null;
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (e) {
      _logDioError('consultarOpenFoodFacts', e);
      ultimoError = _mensajeAmigable(e);
    }
    return null;
  }

  Future<bool> crearProducto(Map<String, dynamic> datosProducto) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/api/products',
        data: datosProducto,
        options: Options(headers: headers),
      );
      ultimoError = null;
      return response.statusCode == 201 || response.statusCode == 200;
    } catch (e) {
      _logDioError('crearProducto', e);
      ultimoError = _mensajeAmigable(e);
      if (!kIsWeb && e is DioException && e.response == null) {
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
        '$_baseUrl/api/products/$id',
        data: datosProducto,
        options: Options(headers: headers),
      );
      ultimoError = null;
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('actualizarProducto', e);
      ultimoError = _mensajeAmigable(e);
      if (!kIsWeb && e is DioException && e.response == null) {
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
        '$_baseUrl/api/products/$id/vender',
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
        '$_baseUrl/api/products/$id',
        options: Options(headers: headers),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logDioError('eliminarProducto', e);
      return false;
    }
  }

  // ============================================================
  // MÓDULO DE ALERTAS (BAJO STOCK Y PRÓXIMOS A CADUCAR)
  // ============================================================

  /// Obtiene y filtra localmente las alertas utilizando la base de datos
  /// local o remota. Garantiza soporte Offline-First.
  Future<Map<String, List<dynamic>>> obtenerAlertas({int diasUmbralCaducidad = 7}) async {
    final productos = await obtenerProductos();

    final List<dynamic> bajoStock = [];
    final List<dynamic> proximosCaducar = [];

    final DateTime ahora = DateTime.now();
    final DateTime fechaLimite = ahora.add(Duration(days: diasUmbralCaducidad));

    for (final prod in productos) {
      if (prod is! Map) continue;

      // 1. Filtro de Bajo Stock
      final num stock = parseNumeroSeguro(prod['stock']);
      final num minStock = parseNumeroSeguro(prod['min_stock'], valorPorDefecto: 5.0);

      if (stock <= minStock) {
        bajoStock.add(prod);
      }

      // 2. Filtro de Caducidad
      final rawFecha = prod['expiration_date'] ?? prod['fecha_caducidad'];
      if (rawFecha != null && rawFecha.toString().isNotEmpty) {
        final fechaCad = DateTime.tryParse(rawFecha.toString());
        if (fechaCad != null && fechaCad.isBefore(fechaLimite)) {
          proximosCaducar.add(prod);
        }
      }
    }

    return {
      'bajo_stock': bajoStock,
      'proximos_caducar': proximosCaducar,
    };
  }

  // ============================================================
  // MÓDULO DE VENTAS (HISTORIAL Y CREACIÓN DE VENTAS)
  // ============================================================

  /// Obtiene el historial de ventas desde MongoDB Atlas
  Future<List<dynamic>> obtenerVentas() async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.get(
        (const bool.fromEnvironment('PG_HISTORIAL_UNIFICADO', defaultValue: false)
            ? '$_baseUrl/api/postgres/compat/historial'
            : '$_baseUrl/api/ventas'),
        options: Options(headers: headers),
      );

      if (response.statusCode == 200) {
        debugPrint("✅ Ventas cargadas exitosamente desde MongoDB Atlas");
        return List<dynamic>.from(response.data);
      }
      throw Exception('Error al obtener ventas: Status ${response.statusCode}');
    } catch (e) {
      _logDioError('obtenerVentas', e);
      rethrow;
    }
  }

  /// Registra venta + descuento de stock en una única transacción backend.
  /// Ante un fallo de red no se confirma la venta ni se encola: el usuario
  /// puede reintentar con el mismo request_id para prevenir duplicados.
  Future<bool> crearVenta(Map<String, dynamic> datosVenta) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.post(
        '$_baseUrl/api/ventas',
        data: datosVenta,
        options: Options(headers: headers, receiveTimeout: const Duration(seconds: 30)),
      );
      ultimoError = null;
      return response.statusCode == 201 || response.statusCode == 200;
    } catch (e) {
      _logDioError('crearVenta', e);
      ultimoError = _mensajeAmigable(e);
      return false;
    }
  }

  /// Actualiza el estatus de una venta existente (ej. de 'Fiado' o 'Apartado' a 'Pagado')
  /// ⚠️ El backend solo expone PATCH /api/ventas/:id/pagar (ver sales.routes.js),
  /// NO existe PATCH /api/ventas/:id a secas — llamar a esa ruta genérica
  /// devuelve 404 "Cannot PATCH" y la venta nunca se actualiza.
  Future<bool> actualizarEstatusVenta(
    String id,
    String nuevoEstatus, {
    String tipoPago = 'Efectivo',
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await _dio.patch(
        '$_baseUrl/api/ventas/$id/pagar',
        data: {'tipoPago': tipoPago},
        options: Options(headers: headers),
      );

      if (response.statusCode == 200) {
        debugPrint("✅ Estatus de la venta $id actualizado a: $nuevoEstatus");
        return true;
      }
    } catch (e) {
      _logDioError('actualizarEstatusVenta', e);
    }
    return false;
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
        if (!kIsWeb) {
          try { await _localDb.upsertProviders(proveedores); }
          catch (e) { _logDioError('cacheProveedores', e); }
        }
        debugPrint("✅ Proveedores cargados exitosamente desde MongoDB Atlas");
        return proveedores;
      }
    } catch (e) {
      _logDioError('obtenerProveedores', e);
      if (e is! DioException || e.response != null) return [];
    }

    if (kIsWeb) {
      debugPrint("⚠️ No se pudieron cargar proveedores desde la API en Chrome.");
      return [];
    }
    debugPrint("📦 Cargando proveedores desde LocalDb (modo offline)...");
    if (FirebaseAuth.instance.currentUser == null) return [];
    try { return await _localDb.getLocalProviders(); }
    catch (e) { _logDioError('leerCacheProveedores', e); return []; }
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
      if (!kIsWeb && e is DioException && e.response == null) {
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
      if (!kIsWeb && e is DioException && e.response == null) {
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
}
