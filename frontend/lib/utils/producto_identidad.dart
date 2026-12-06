/// Identidad canónica para productos de PostgreSQL, MongoDB y la caché SQLite.
String? productoId(Map<dynamic, dynamic> producto) {
  for (final valor in [producto['_id'], producto['id'], producto['remote_id']]) {
    final id = valor?.toString().trim() ?? '';
    if (id.isNotEmpty && id.toLowerCase() != 'null' && id.toLowerCase() != 'undefined') {
      return id;
    }
  }
  return null;
}

Map<String, dynamic>? normalizarProducto(Map<dynamic, dynamic> producto) {
  final id = productoId(producto);
  if (id == null) return null;
  final resultado = Map<String, dynamic>.from(producto);
  resultado['_id'] = id;
  resultado['id'] = id;
  for (final campo in ['is_fractional', 'is_waste_susceptible']) {
    final valor = resultado[campo];
    if (valor is int) resultado[campo] = valor == 1;
  }
  return resultado;
}
