import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class ClienteService {
  static String get _baseUrl {
    const configurada = String.fromEnvironment('API_BASE_URL');
    if (configurada.isNotEmpty) return configurada.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }
  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 65)));

  Future<Options> _auth() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if(token == null) throw StateError('Inicia sesión para usar el catálogo.');
    return Options(headers: {'Authorization':'Bearer $token'});
  }
  Future<void> registrar(String nombre) async {
    await _dio.post('$_baseUrl/cliente/registrar',data:{'nombre':nombre},options:await _auth());
  }
  Future<List<Map<String,dynamic>>> categorias() async {
    final r=await _dio.get('$_baseUrl/cliente/categorias',options:await _auth());
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x)).toList();
  }
  Future<List<Map<String,dynamic>>> catalogo({int? categoria,String buscar=''}) async {
    final r=await _dio.get('$_baseUrl/tienda/catalogo',
      queryParameters:{if(categoria!=null)'categoria':categoria,if(buscar.trim().isNotEmpty)'q':buscar.trim()},
      options:await _auth());
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x)).toList();
  }
  Future<Map<String,dynamic>> chat(String pregunta) async {
    final r=await _dio.post('$_baseUrl/cliente/chat',data:{'pregunta':pregunta},options:await _auth());
    return Map<String,dynamic>.from(r.data as Map);
  }

  Future<List<Map<String,dynamic>>> catalogoPublico({int? categoria, String buscar=''}) async {
    final r=await _dio.get('$_baseUrl/tienda/catalogo',queryParameters:{
      if(categoria!=null)'categoria':categoria,
      if(buscar.trim().isNotEmpty)'q':buscar.trim(),
    });
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<List<Map<String,dynamic>>> categoriasPublicas() async {
    final r=await _dio.get('$_baseUrl/tienda/categorias');
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<List<Map<String,dynamic>>> destacados() async {
    final r=await _dio.get('$_baseUrl/tienda/destacados');
    return (r.data['productos'] as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<Map<String,dynamic>> solicitar(String tipo,List<Map<String,dynamic>> items,{String nota=''}) async {
    final r=await _dio.post('$_baseUrl/api/solicitudes',options:await _auth(),
      data:{'tipo':tipo,'items':items,'nota':nota});
    return Map<String,dynamic>.from(r.data as Map);
  }
  Future<List<Map<String,dynamic>>> misSolicitudes() async {
    final r=await _dio.get('$_baseUrl/api/solicitudes/mias',options:await _auth());
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }

  Future<List<Map<String,dynamic>>> misCompras() async {
    final r=await _dio.get('$_baseUrl/api/solicitudes/mis-compras',options:await _auth());
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
    /// Inicia el pago en línea de un apartado. Devuelve {session_id, client_secret, estado, monto}.
  Future<Map<String,dynamic>> crearPagoApartado(String reservaId) async {
    try {
      final r=await _dio.post('$_baseUrl/api/pagos/apartado/$reservaId/crear-sesion',options:await _auth());
      return Map<String,dynamic>.from(r.data as Map);
    } on DioException catch(e){
      final d=e.response?.data;
      throw Exception(d is Map?(d['error']??'No se pudo iniciar el pago.'):'No se pudo iniciar el pago.');
    }
  }
  /// Estado del pago: pendiente | pagado | expirado
  Future<String> estadoPago(String sessionId) async {
    final r=await _dio.get('$_baseUrl/api/pagos/estado/$sessionId',options:await _auth());
    return ((r.data as Map)['estado']??'pendiente').toString();
  }
  /// Página de nuestro backend que monta el formulario de Stripe (el secreto va codificado en el # de la URL).
  String urlPagoEmbebido(String secreto)=>'$_baseUrl/api/pagos/embebido#${Uri.encodeComponent(secreto)}';
  Future<List<Map<String,dynamic>>> solicitudesPersonal({String buscar='',String tipo='Todos'}) async {
    final r=await _dio.get('$_baseUrl/api/solicitudes',options:await _auth(),queryParameters:{
      if(buscar.trim().isNotEmpty)'q':buscar.trim(),
      if(tipo=='Apartado'||tipo=='Fiado')'tipo':tipo,
    });
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<void> accionSolicitud(String id,String accion,{String metodo='Efectivo',bool cobrarAhora=false}) async {
    try {
      await _dio.patch('$_baseUrl/api/solicitudes/$id/$accion',data:{'tipoPago':metodo,'cobrarAhora':cobrarAhora},options:await _auth());
    } on DioException catch(e) {
      final data=e.response?.data;
      final detalle=data is Map?(data['error']??data['mensaje']??'Error del servidor'):'Error del servidor';
      throw Exception('HTTP ${e.response?.statusCode??'-'}: $detalle');
    }
  }
  Future<Map<String,dynamic>> registrarEntrega(String id,{required String metodo,double? montoRecibido}) async {
    try {
      final r=await _dio.patch('$_baseUrl/api/solicitudes/$id/entregar',options:await _auth(),
        data:{'tipoPago':metodo,if(montoRecibido!=null)'montoRecibido':montoRecibido});
      return Map<String,dynamic>.from(r.data as Map);
    } on DioException catch(e){throw Exception('HTTP ${e.response?.statusCode}: ${e.response?.data}');}
  }
  Future<void> liquidarSolicitud(String id,{required String metodo,required double montoRecibido}) async {
    try{await _dio.patch('$_baseUrl/api/solicitudes/$id/liquidar',options:await _auth(),data:{'tipoPago':metodo,'montoRecibido':montoRecibido});}
    on DioException catch(e){throw Exception('HTTP ${e.response?.statusCode}: ${e.response?.data}');}
  }
  Future<void> crearSolicitudPersonalItems({required String email,required String nombre,required String tipo,required List<Map<String,dynamic>> items}) async {
    try{await _dio.post('$_baseUrl/api/solicitudes/personal',options:await _auth(),data:{'email':email,'nombre':nombre,'tipo':tipo,'items':items});}
    on DioException catch(e){throw Exception('HTTP ${e.response?.statusCode}: ${e.response?.data}');}
  }
  Future<Map<String,dynamic>> busquedaPersonal(String pregunta) async {
    final r=await _dio.post('$_baseUrl/api/solicitudes/busqueda-personal',
      options:await _auth(),data:{'pregunta':pregunta});
    return Map<String,dynamic>.from(r.data as Map);
  }
  Future<List<Map<String,dynamic>>> historialChat() async {
    final r=await _dio.get('$_baseUrl/api/solicitudes/chat-historial',options:await _auth());
    return (r.data['mensajes'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<void> guardarChat(String pregunta,String respuesta,String modo,List<Map<String,dynamic>> productos) async {
    await _dio.post('$_baseUrl/api/solicitudes/chat-historial',options:await _auth(),data:{
      'pregunta':pregunta,'respuesta':respuesta,'modo':modo,
      'producto_ids':productos.map((p)=>p['id']).whereType<String>().toList(),
    });
  }
  Future<void> limpiarChat() async {
    await _dio.delete('$_baseUrl/api/solicitudes/chat-historial',options:await _auth());
  }
  Future<List<Map<String,dynamic>>> clientesPersonal() async {
    final r=await _dio.get('$_baseUrl/api/solicitudes/clientes',options:await _auth());
    return (r.data as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
  }
  Future<void> crearSolicitudPersonal(String email,String tipo,String productId,double cantidad,{String nombre=''}) async {
    await _dio.post('$_baseUrl/api/solicitudes/personal',options:await _auth(),
      data:{'email':email,'nombre':nombre,'tipo':tipo,'items':[{'product_id':productId,'quantity':cantidad}]});
  }
}
