import 'dart:convert';

/// Corrige en pantalla textos UTF-8 que llegaron interpretados como Latin-1.
/// No modifica los datos originales de PostgreSQL ni MongoDB.
String textoLegible(dynamic valor) {
  var texto = (valor ?? '').toString();
  for (var i = 0; i < 2; i++) {
    if (!texto.contains('Ã') && !texto.contains('Â') &&
        !texto.contains('â€')) {
      break;
    }
    try {
      final corregido = utf8.decode(latin1.encode(texto));
      if (corregido == texto || corregido.contains('�')) break;
      texto = corregido;
    } catch (_) {
      // Dejar intacto cualquier texto que no admita conversión segura.
      break;
    }
  }
  return texto;
}
