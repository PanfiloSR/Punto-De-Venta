import 'package:flutter/material.dart';
import 'solicitudes_screen.dart';

/// Se usa el mismo flujo transaccional para apartados y solicitudes;
/// ya no se utiliza el almacenamiento local incompatible con Flutter Web.
class ApartadosScreen extends StatelessWidget {
  const ApartadosScreen({super.key});
  @override Widget build(BuildContext context)=>const SolicitudesScreen(tipoInicial:'Apartado');
}
