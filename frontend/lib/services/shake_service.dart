import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../screens/ventas_screen.dart';

class ShakeService {
  static StreamSubscription<UserAccelerometerEvent>? _subscription;
  static DateTime _lastShakeTime = DateTime.now();
  static const double _shakeThreshold = 10.0; // Sensibilidad de fuerza g
  static const Duration _cooldown = Duration(milliseconds: 1000); // Debounce

  /// Inicia la escucha del acelerómetro
  static void startListening(BuildContext context) {
    _subscription?.cancel(); // Cancelar cualquier listener previo

    _subscription = userAccelerometerEventStream().listen((UserAccelerometerEvent event) {
      double gForce = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);

      if (gForce > _shakeThreshold) {
        final now = DateTime.now();
        if (now.difference(_lastShakeTime) > _cooldown) {
          _lastShakeTime = now;
          _onShakeDetected(context);
        }
      }
    });
  }

  /// Cancela la escucha para ahorrar batería (cuando entra a background o diálogos)
  static void stopListening() {
    _subscription?.cancel();
    _subscription = null;
  }

  /// Redirige a la pantalla de Ventas sin duplicar en el stack si ya estamos ahí
  static void _onShakeDetected(BuildContext context) {
    if (!context.mounted) return;

    // Verificamos si la ruta actual es un MaterialPageRoute construyendo VentasScreen
    bool isAlreadyOnVentas = false;
    Navigator.popUntil(context, (route) {
      if (route is MaterialPageRoute && route.builder(context) is VentasScreen) {
        isAlreadyOnVentas = true;
      }
      return true; // No elimina ninguna ruta del stack, solo inspecciona
    });

    // Solo navega si NO estamos actualmente en VentasScreen
    if (!isAlreadyOnVentas) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const VentasScreen()),
      );
    }
  }
}