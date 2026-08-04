import 'dart:math';
import 'package:geolocator/geolocator.dart';

class LocationResult {
  final bool isInside;
  final double distanceInMeters;
  final double accuracy;
  final String message;

  LocationResult({
    required this.isInside,
    required this.distanceInMeters,
    required this.accuracy,
    required this.message,
  });
}

class LocationService {
  // Coordenadas fijas de la tienda (Modificar con las reales)
  static const double storeLatitude = 20.1167; 
  static const double storeLongitude = -98.7333;
  static const double maxToleratedDistanceMeters = 100.0; // Radio de 100m

  /// Verifica si el GPS está encendido y si los permisos están concedidos
  static Future<bool> checkPermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }

    if (permission == LocationPermission.deniedForever) return false;

    return true;
  }

  /// Obtiene la ubicación satelital pura (forzada) y calcula si está dentro del radio
  static Future<LocationResult> verifyStoreLocation() async {
    bool hasPermission = await checkPermissions();
    if (!hasPermission) {
      return LocationResult(
        isInside: false,
        distanceInMeters: -1,
        accuracy: -1,
        message: 'Permiso o servicio de ubicación desactivado.',
      );
    }

    try {
      // desiredAccuracy high fuerza el uso del chip GPS nativo (funciona offline)
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      // Si la precisión devuelta por el GPS es peor que nuestro radio de tolerancia, no es confiable
      if (position.accuracy > maxToleratedDistanceMeters) {
        return LocationResult(
          isInside: false,
          distanceInMeters: -1,
          accuracy: position.accuracy,
          message: 'Lectura no confiable (Error de GPS: ±${position.accuracy.toStringAsFixed(1)}m)',
        );
      }

      // Distancia Haversine contra las coordenadas de la tienda
      double distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        storeLatitude,
        storeLongitude,
      );

      bool isInside = distance <= maxToleratedDistanceMeters;

      return LocationResult(
        isInside: isInside,
        distanceInMeters: distance,
        accuracy: position.accuracy,
        message: isInside
            ? 'Ubicación confirmada (${distance.toStringAsFixed(1)}m de la tienda)'
            : 'Fuera del rango permitido (${distance.toStringAsFixed(1)}m de la tienda)',
      );
    } catch (e) {
      return LocationResult(
        isInside: false,
        distanceInMeters: -1,
        accuracy: -1,
        message: 'Error al obtener GPS: $e',
      );
    }
  }
}