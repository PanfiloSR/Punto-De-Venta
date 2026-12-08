import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationResult {
  final bool isInside;
  final double distanceInMeters;
  final double accuracy;
  final String message;
  final Map<String, dynamic>? evidence;
  const LocationResult({required this.isInside, required this.distanceInMeters,
    required this.accuracy, required this.message, this.evidence});
}

class LocationService {
  static const double maxToleratedDistanceMeters = 100;
  static const double maxAccuracyMeters = 50;
  static final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25)));
  static String get _baseUrl {
    const definida = String.fromEnvironment('API_BASE_URL');
    if (definida.isNotEmpty) return definida.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }
  static Future<Options> _options() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Inicia sesión nuevamente.');
    return Options(headers: {'Authorization': 'Bearer $token'});
  }
  static LocationResult _error(String message) => LocationResult(
    isInside: false, distanceInMeters: -1, accuracy: -1, message: message);
  static String mensajeError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] != null) return data['error'].toString();
      return 'No se pudo conectar al servidor para consultar o guardar la ubicación.';
    }
    if (e is StateError) return e.message.toString();
    return 'No se pudo obtener el GPS. Comprueba permisos y señal e intenta nuevamente.';
  }
  static Future<bool> checkPermissions() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always || permission == LocationPermission.whileInUse;
  }
  static Future<Map<String, dynamic>> capturarUbicacion() async {
    if (!await checkPermissions()) {
      throw StateError('Activa el GPS y concede permiso de ubicación precisa a la aplicación.');
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25)));
    if (p.isMocked) throw StateError('No se permite una ubicación simulada.');
    if (!p.accuracy.isFinite || p.accuracy <= 0 || p.accuracy > maxAccuracyMeters) {
      throw StateError('GPS poco preciso (${p.accuracy.toStringAsFixed(0)} m). Acércate a una zona abierta e inténtalo nuevamente.');
    }
    if (DateTime.now().difference(p.timestamp).abs() > const Duration(seconds: 60)) {
      throw StateError('La ubicación no es reciente. Intenta nuevamente.');
    }
    return {'latitude': p.latitude, 'longitude': p.longitude, 'accuracy': p.accuracy,
      'timestamp': p.timestamp.toUtc().toIso8601String(), 'mocked': p.isMocked};
  }
  static Future<void> guardarUbicacion(Map<String, dynamic> evidencia) async {
    await _dio.put('$_baseUrl/usuarios/geocerca', data: evidencia, options: await _options());
  }
  static Future<bool> geocercaHabilitada() async {
    final response = await _dio.get<Map<String,dynamic>>('$_baseUrl/usuarios/geocerca/estado', options: await _options());
    final value = response.data?['habilitada'];
    if (value is! bool) throw StateError('Estado de geocerca inválido.');
    return value;
  }
  static Future<void> cambiarEstadoGeocerca(bool habilitada) async {
    await _dio.put('$_baseUrl/usuarios/geocerca/estado', data: {'habilitada': habilitada}, options: await _options());
  }
  static Future<LocationResult> verifyStoreLocation() async {
    try {
      final response = await _dio.get<Map<String,dynamic>>('$_baseUrl/usuarios/geocerca', options: await _options());
      final config = response.data;
      if (config?['habilitada'] == false) return const LocationResult(isInside: true, distanceInMeters: 0, accuracy: 0, message: 'Comprobación GPS desactivada por el administrador.');
      final lat = config?['latitude'];
      final lon = config?['longitude'];
      if (lat is! num || lon is! num) return _error('El administrador debe configurar la ubicación de ventas.');
      final evidence = await capturarUbicacion();
      final distance = Geolocator.distanceBetween((evidence['latitude'] as num).toDouble(),
        (evidence['longitude'] as num).toDouble(), lat.toDouble(), lon.toDouble());
      final inside = distance.isFinite && distance <= maxToleratedDistanceMeters;
      return LocationResult(isInside: inside, distanceInMeters: distance,
        accuracy: (evidence['accuracy'] as num).toDouble(),
        message: inside ? 'Ubicación confirmada (${distance.toStringAsFixed(1)} m).'
          : 'Fuera de la geocerca: ${distance.toStringAsFixed(1)} m de la tienda (máximo 100 m).',
        evidence: inside ? evidence : null);
    } catch (e) { return _error(mensajeError(e)); }
  }
}
