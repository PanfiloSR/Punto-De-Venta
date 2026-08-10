/// Convierte valores de MongoDB (incluidos BSON Decimal128 / $numberDecimal) 
/// a un tipo double de Flutter de manera segura.
double parseNumeroSeguro(dynamic valor, {double valorPorDefecto = 0.0}) {
  if (valor == null) return valorPorDefecto;

  // Si viene como Map de BSON: {"$numberDecimal": "30"}
  if (valor is Map) {
    if (valor.containsKey('\$numberDecimal')) {
      return double.tryParse(valor['\$numberDecimal'].toString()) ?? valorPorDefecto;
    }
  }

  // Si ya es un num (int o double)
  if (valor is num) {
    return valor.toDouble();
  }

  // Si es un String común "30" o "12.5"
  if (valor is String) {
    return double.tryParse(valor) ?? valorPorDefecto;
  }

  return valorPorDefecto;
}

/// Helper adicional para mostrar enteros formateados sin decimales (ej. stock: "30" en vez de "30.0")
String parseStockTexto(dynamic valor) {
  final double numero = parseNumeroSeguro(valor);
  // Si no tiene decimales significativos, mostrar como entero
  if (numero == numero.roundToDouble()) {
    return numero.toInt().toString();
  }
  return numero.toString();
}