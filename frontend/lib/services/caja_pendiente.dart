import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Borrador de caja local, no es una venta. Persistencia por usuario Firebase.
/// La venta solo se guarda en backend al confirmar el cobro.
class CajaPendiente {
  static final ValueNotifier<int> cambios = ValueNotifier<int>(0);
  static final Map<String, double> _cantidades = {};
  static String? _uidCargado;
  static Future<void> _colaGuardado = Future<void>.value();
  static String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'sin_sesion';
  static String _clave(String uid) => 'punto_venta_borrador_v1_$uid';

  static Future<void> restaurar() async {
    final uid = _uid;
    if (_uidCargado == uid) return;
    await _colaGuardado;
    final prefs = await SharedPreferences.getInstance();
    // No mezclar el carrito de dos empleados en el mismo dispositivo.
    final raw = prefs.getString(_clave(uid));
    _cantidades.clear();
    if (raw != null) {
      try {
        final datos = jsonDecode(raw);
        if (datos is Map) {
          for (final e in datos.entries) {
            final n = (e.value is num) ? (e.value as num).toDouble() : double.tryParse('${e.value}');
            final id = '${e.key}'.trim();
            if (id.isNotEmpty && id != 'null' && id != 'undefined' && n != null && n.isFinite && n > 0) _cantidades[id] = n;
          }
        }
      } catch (_) { /* Si el borrador fue dañado, iniciar vacío. */ }
    }
    _uidCargado = uid;
    cambios.value++;
  }

  static void _guardar() {
    final uid = _uid;
    _uidCargado = uid;
    final copia = jsonEncode(_cantidades);
    _colaGuardado = _colaGuardado.catchError((Object _) {}).then((_) => _guardarArchivo(uid, copia));
    unawaited(_colaGuardado);
    cambios.value++;
  }
  static Future<void> _guardarArchivo(String uid, String copia) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave(uid), copia);
  }

  static Map<String, double> snapshot() => Map<String, double>.from(_cantidades);
  static int get cantidadTipos => _cantidades.length;

  static void agregar(String id, {double cantidad = 1}) {
    if (id.isEmpty || id == 'null' || id == 'undefined' || !cantidad.isFinite || cantidad <= 0) return;
    _cantidades[id] = (_cantidades[id] ?? 0) + cantidad;
    _guardar();
  }

  static void reemplazarDesdeTicket(List<Map<String, dynamic>> ticket) {
    _cantidades.clear();
    for (final producto in ticket) {
      final id = '${producto['id'] ?? ''}';
      final cantidad = producto['cantidad'];
      final n = cantidad is num ? cantidad.toDouble() : double.tryParse('$cantidad');
      if (id.isNotEmpty && id != 'null' && id != 'undefined' && n != null && n.isFinite && n > 0) {
        _cantidades[id] = (_cantidades[id] ?? 0) + n;
      }
    }
    _guardar();
  }

  static void limpiar() {
    _cantidades.clear();
    _guardar();
  }
}
