import 'package:flutter/material.dart';

/// Sustituye el aviso anterior y lo cierra tras 3 segundos incluso cuando
/// tiene SnackBarAction (por accesibilidad Flutter puede dejarlo indefinido).
void mostrarAvisoTemporal(BuildContext context, SnackBar aviso) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  final controller = messenger.showSnackBar(aviso);
  var cerrado = false;
  controller.closed.then((_) => cerrado = true);
  Future<void>.delayed(const Duration(seconds: 3), () {
    if (!cerrado && messenger.mounted) {
      controller.close();
    }
  });
}
