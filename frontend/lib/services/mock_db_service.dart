class MockDbService {
  // Listas simuladas en memoria reflejando el Schema de MongoDB
  static final List<Map<String, dynamic>> productos = [
    {
      '_id': '650c1f2e8f1b2c001a9d8f01',
      'name': 'Coca Cola 600ml',
      'brand': 'Coca Cola',
      'description': 'Refresco de cola de 600ml pet',
      'is_waste_susceptible': false,
      'category_id': 1,
      'bar_code': '7501001163983',
      'sale_price': 18.50,
      'purchase_price': 14.00,
      'stock': 24.0,
      'min_stock': 5.0,
      'unit': 'pza',
      'is_fractional': false,
      'provider_id': '650c1f2e8f1b2c001a9d8f00',
      'createdAt': DateTime.now().toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
    },
    {
      '_id': '1',
      'name': 'Pepsi 600ml',
      'bar_code': '750100000001',
      'stock': 3, // <--- Menor a 5 para que active la alerta
      'proximoACaducar': true, // <--- Activa la alerta de caducidad
      'provider_name': 'Pepsi FEMSA',
      'provider_phone': '7717953109', // <--- Teléfono del proveedor para la prueba
    },
    // --- PRODUCTOS A GRANEL / POR KILO ---
    {
      '_id': 'g1',
      'name': 'Limón Agrio',
      'bar_code': 'GRANEL_LIMON',
      'sale_price': 35.00, // Precio por kilo
      'stock': 50,
      'esGranel': true,
      'unidad': 'kg',
    },
    {
      '_id': 'g2',
      'name': 'Manzana Red',
      'bar_code': 'GRANEL_MANZANA',
      'sale_price': 48.00, // Precio por kilo
      'stock': 30,
      'esGranel': true,
      'unidad': 'kg',
    },
    {
      '_id': 'g3',
      'name': 'Aguacate Hass',
      'bar_code': 'GRANEL_AGUACATE',
      'sale_price': 75.00, // Precio por kilo
      'stock': 20,
      'esGranel': true,
      'unidad': 'kg',
    },
    {
      '_id': 'g4',
      'name': 'Jitomate Saladette',
      'bar_code': 'GRANEL_JITOMATE',
      'sale_price': 28.00, // Precio por kilo
      'stock': 40,
      'esGranel': true,
      'unidad': 'kg',
    },
  ];

  static final List<Map<String, dynamic>> proveedores = [
    {
      '_id': '650c1f2e8f1b2c001a9d8f00',
      'name': 'Embotelladora Mexicana',
      'company': 'Coca-Cola',
      'phone': '7711234567',
      'createdAt': DateTime.now().toIso8601String(),
    }
  ];

  static final List<Map<String, dynamic>> historialVentas = [];

  // --- MÉTODOS DE PRODUCTOS ---
  static List<Map<String, dynamic>> obtenerProductos() => productos;

  static void agregarProducto(Map<String, dynamic> nuevoProducto) {
    // Simular campos que agregaría MongoDB
    nuevoProducto['_id'] = DateTime.now().millisecondsSinceEpoch.toString();
    nuevoProducto['createdAt'] = DateTime.now().toIso8601String();
    nuevoProducto['updatedAt'] = DateTime.now().toIso8601String();
    productos.add(nuevoProducto);
  }

  static Map<String, dynamic>? buscarProductoPorCodigo(String codigo) {
    try {
      return productos.firstWhere(
        (p) => p['bar_code'] != null && p['bar_code'].toString().trim() == codigo.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? obtenerProductoPorCodigo(String codigo) {
  try {
    return productos.firstWhere(
      (p) => (p['bar_code'] ?? p['code'] ?? '').toString() == codigo,
    );
  } catch (e) {
    return null; // Si no encuentra ningún producto
  }
}

// Lista para almacenar ventas en memoria (si no existía)
static final List<Map<String, dynamic>> ventas = [];

// Método para agregar la venta
static void agregarVenta(Map<String, dynamic> venta) {
  ventas.add(venta);
}

  // --- MÉTODOS DE PROVEEDORES ---
  static List<Map<String, dynamic>> obtenerProveedores() => proveedores;

  static void agregarProveedor(Map<String, dynamic> nuevoProveedor) {
    nuevoProveedor['_id'] = DateTime.now().millisecondsSinceEpoch.toString();
    nuevoProveedor['createdAt'] = DateTime.now().toIso8601String();
    proveedores.add(nuevoProveedor);
  }

  // --- MÉTODOS DE HISTORIAL ---
  static List<Map<String, dynamic>> obtenerHistorial() => historialVentas;

  static void registrarVenta(Map<String, dynamic> venta) {
    venta['_id'] = DateTime.now().millisecondsSinceEpoch.toString();
    historialVentas.insert(0, venta);
  }
}