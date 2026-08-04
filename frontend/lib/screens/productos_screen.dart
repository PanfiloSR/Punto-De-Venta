import 'dart:math';
import 'package:flutter/material.dart';
import '../services/mock_db_service.dart';
import '../services/scanner_screen.dart';

class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key});

  @override
  State<ProductosScreen> createState() => _ProductosScreenState();
}

class _ProductosScreenState extends State<ProductosScreen> {
  List<dynamic> _productos = [];
  List<dynamic> _proveedores = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
    _cargarProveedores();
  }

  void _cargarProductos() {
    setState(() => _isLoading = true);
    try {
      final datos = MockDbService.obtenerProductos();
      setState(() => _productos = List.from(datos));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error al cargar inventario: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _cargarProveedores() {
    final datos = MockDbService.obtenerProveedores();
    if (mounted) setState(() => _proveedores = List.from(datos));
  }

  String? _extraerProviderId(dynamic producto) {
    final p = producto?['provider_id'];
    if (p == null) return null;
    if (p is Map) return p['_id']?.toString();
    return p.toString();
  }

  String _generarCodigoInterno13() {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString(); 
    final randomDigits = (Random().nextInt(900) + 100).toString();
    final base13 = "20${timestamp.substring(timestamp.length - 8)}$randomDigits";
    return base13.substring(0, 13);
  }

  void _mostrarFormulario({Map<String, dynamic>? producto}) {
    final bool esEditar = producto != null;

    final nameController = TextEditingController(text: esEditar ? producto['name'] : '');
    final brandController = TextEditingController(text: esEditar ? (producto['brand'] ?? '') : '');
    final descriptionController = TextEditingController(text: esEditar ? (producto['description'] ?? '') : '');
    final purchasePriceController = TextEditingController(text: esEditar ? producto['purchase_price'].toString() : '');
    final salePriceController = TextEditingController(text: esEditar ? producto['sale_price'].toString() : '');
    final stockController = TextEditingController(text: esEditar ? producto['stock'].toString() : '');
    final minStockController = TextEditingController(text: esEditar ? (producto['min_stock']?.toString() ?? '5') : '5');
    final unitController = TextEditingController(text: esEditar ? (producto['unit'] ?? 'pza') : 'pza');
    final barCodeController = TextEditingController(text: esEditar ? (producto['bar_code'] ?? '') : '');

    bool isWasteSusceptible = esEditar ? (producto['is_waste_susceptible'] ?? false) : false;
    bool isFractional = esEditar ? (producto['is_fractional'] ?? false) : false;
    String? proveedorSeleccionado = esEditar ? _extraerProviderId(producto) : null;

    void recalcularPrecioVenta(String costoText, bool esMerma, Function setDialogState) {
      final double costo = double.tryParse(costoText) ?? 0.0;
      if (costo > 0) {
        final double porcentaje = esMerma ? 1.20 : 1.15;
        final double precioSugerido = costo * porcentaje;
        setDialogState(() {
          salePriceController.text = precioSugerido.toStringAsFixed(2);
        });
      }
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(esEditar ? "Editar Producto" : "Agregar Nuevo Producto"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('¿Susceptible a Merma/Caducidad?', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Aplica un margen del 20% sugerido'),
                  value: isWasteSusceptible,
                  onChanged: (val) {
                    setDialogState(() => isWasteSusceptible = val ?? false);
                    recalcularPrecioVenta(purchasePriceController.text, isWasteSusceptible, setDialogState);
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('¿Venta fraccionada/a granel?'),
                  subtitle: const Text('Permite decimales en venta (Kg/Lt)'),
                  value: isFractional,
                  onChanged: (val) => setDialogState(() => isFractional = val ?? false),
                ),
                const Divider(),

                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Nombre Comercial (name)*'),
                ),
                TextField(
                  controller: brandController,
                  decoration: const InputDecoration(labelText: 'Marca (brand) - opcional'),
                ),
                TextField(
                  controller: descriptionController,
                  decoration: const InputDecoration(labelText: 'Descripción'),
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: purchasePriceController,
                        decoration: const InputDecoration(labelText: 'Precio Compra (\$)*'),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (val) {
                          recalcularPrecioVenta(val, isWasteSusceptible, setDialogState);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: salePriceController,
                        decoration: InputDecoration(
                          labelText: 'Precio Venta (\$)*',
                          helperText: isWasteSusceptible ? '+20% sugerido' : '+15% sugerido',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockController,
                        decoration: const InputDecoration(labelText: 'Stock Inicial*'),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: minStockController,
                        decoration: const InputDecoration(labelText: 'Stock Mínimo'),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: unitController,
                  decoration: const InputDecoration(labelText: 'Unidad de Medida (pza, kg, lt, gr)'),
                ),
                const SizedBox(height: 10),

                DropdownButtonFormField<String>(
                  initialValue: proveedorSeleccionado,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Proveedor'),
                  hint: const Text('Sin proveedor (compra directa)'),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('Sin proveedor (compra directa)'),
                    ),
                    ..._proveedores.map(
                      (prov) => DropdownMenuItem<String>(
                        value: prov['_id'].toString(),
                        child: Text(prov['name'] ?? prov['nombre'] ?? 'Sin nombre'),
                      ),
                    ),
                  ],
                  onChanged: (valor) {
                    setDialogState(() => proveedorSeleccionado = valor);
                  },
                ),
                const Divider(),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: barCodeController,
                        decoration: const InputDecoration(
                          labelText: 'Código de Barras (13 dígitos)',
                          hintText: 'Escanea o genera uno',
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner, color: Colors.blue),
                      tooltip: 'Escanear con Cámara',
                      onPressed: () async {
                        final String? scannedCode = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(builder: (context) => const ScannerScreen()),
                        );
                        if (scannedCode != null) {
                          setDialogState(() {
                            barCodeController.text = scannedCode;
                          });
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.autorenew, color: Colors.green),
                      tooltip: 'Generar Código (13 dígitos)',
                      onPressed: () {
                        setDialogState(() {
                          barCodeController.text = _generarCodigoInterno13();
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancelar"),
            ),
            ElevatedButton(
              onPressed: () {
                if (nameController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('El nombre es obligatorio')),
                  );
                  return;
                }

                String codigoFinal = barCodeController.text.trim();
                if (codigoFinal.isEmpty) {
                  codigoFinal = _generarCodigoInterno13();
                }

                final Map<String, dynamic> datosProducto = {
                  "name": nameController.text.trim(),
                  "brand": brandController.text.trim(),
                  "bar_code": codigoFinal,
                  "description": descriptionController.text.trim(),
                  "sale_price": double.tryParse(salePriceController.text) ?? 0.0,
                  "purchase_price": double.tryParse(purchasePriceController.text) ?? 0.0,
                  "stock": double.tryParse(stockController.text) ?? 0.0,
                  "min_stock": double.tryParse(minStockController.text) ?? 0.0,
                  "unit": unitController.text.trim().isEmpty ? 'pza' : unitController.text.trim(),
                  "is_waste_susceptible": isWasteSusceptible,
                  "is_fractional": isFractional,
                };

                if (proveedorSeleccionado != null && proveedorSeleccionado!.isNotEmpty) {
                  datosProducto["provider_id"] = proveedorSeleccionado;
                }

                if (esEditar) {
                  // Actualizar en el MockDb
                  final index = MockDbService.productos.indexWhere((p) => p['_id'].toString() == producto['_id'].toString());
                  if (index != -1) {
                    datosProducto['_id'] = producto['_id'];
                    datosProducto['createdAt'] = producto['createdAt'];
                    datosProducto['updatedAt'] = DateTime.now().toIso8601String();
                    MockDbService.productos[index] = datosProducto;
                  }
                } else {
                  // Guardar nuevo en MockDb
                  MockDbService.agregarProducto(datosProducto);
                }

                if (mounted) {
                  Navigator.pop(context);
                  _cargarProductos();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        esEditar ? '¡Producto actualizado!' : '¡Producto guardado exitosamente!',
                      ),
                    ),
                  );
                }
              },
              child: const Text("Guardar"),
            ),
          ],
        ),
      ),
    );
  }

  void _eliminarProducto(String id) {
    MockDbService.productos.removeWhere((p) => p['_id'].toString() == id);
    _cargarProductos();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto eliminado del inventario')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Inventario'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _cargarProductos),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _productos.isEmpty
              ? const Center(child: Text('No hay productos registrados.'))
              : ListView.builder(
                  itemCount: _productos.length,
                  itemBuilder: (context, index) {
                    final prod = _productos[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.inventory_2_outlined),
                        ),
                        title: Text(
                          "${prod['name']} ${prod['brand'] != null && prod['brand'].toString().isNotEmpty ? '(${prod['brand']})' : ''}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Código: ${prod['bar_code'] ?? 'Sin código'}"),
                            Text("Stock: ${prod['stock']} ${prod['unit'] ?? 'pza'} | Venta: \$${prod['sale_price']}"),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              onPressed: () => _mostrarFormulario(producto: prod),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _eliminarProducto(prod['_id'].toString()),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _mostrarFormulario(),
        child: const Icon(Icons.add),
      ),
    );
  }
}