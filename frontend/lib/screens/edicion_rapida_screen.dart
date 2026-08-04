import 'package:flutter/material.dart';
import '../services/mock_db_service.dart';
import '../services/scanner_screen.dart';

class EdicionRapidaScreen extends StatefulWidget {
  const EdicionRapidaScreen({super.key});

  @override
  State<EdicionRapidaScreen> createState() => _EdicionRapidaScreenState();
}

class _EdicionRapidaScreenState extends State<EdicionRapidaScreen> {
  final TextEditingController _codigoController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();

  Map<String, dynamic>? _productoActual;
  String _nombreProducto = '';
  bool _proximoACaducar = false;
  bool _productoEncontrado = false;

  // Búsqueda en los datos mock de MockDbService
  void _buscarYCargarProducto(String codigo) {
    final codigoLimpio = codigo.trim();
    if (codigoLimpio.isEmpty) return;

    _codigoController.text = codigoLimpio;

    final producto = MockDbService.obtenerProductoPorCodigo(codigoLimpio);

    if (producto != null) {
      setState(() {
        _productoActual = producto;
        _productoEncontrado = true;
        _nombreProducto = producto['name'] ?? 'Producto Sin Nombre';
        _stockController.text = (producto['stock'] ?? '0').toString();
        _proximoACaducar = producto['proximoACaducar'] == true;
      });
    } else {
      setState(() {
        _productoActual = null;
        _productoEncontrado = false;
        _nombreProducto = '';
        _stockController.clear();
        _proximoACaducar = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ El producto con código "$codigoLimpio" no existe.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Guardar únicamente Stock y Alerta de Caducidad
  void _guardarCambios() {
    if (_productoActual == null) return;

    final double? nuevoStock = double.tryParse(_stockController.text.trim());

    if (nuevoStock == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Ingresa una cantidad de stock válida.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final index = MockDbService.productos.indexWhere(
      (p) => p['_id'].toString() == _productoActual!['_id'].toString(),
    );

    if (index != -1) {
      MockDbService.productos[index]['stock'] = nuevoStock;
      MockDbService.productos[index]['proximoACaducar'] = _proximoACaducar;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Cambios guardados correctamente'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _abrirEscaner() async {
    final String? codigoEscaneado = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const ScannerScreen()),
    );

    if (codigoEscaneado != null && codigoEscaneado.isNotEmpty) {
      _buscarYCargarProducto(codigoEscaneado);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edición Rápida')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('ESCANEAR CÓDIGO DE BARRAS'),
              onPressed: _abrirEscaner,
            ),
            const SizedBox(height: 15),

            TextField(
              controller: _codigoController,
              decoration: const InputDecoration(
                labelText: 'Código de Barras',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.search),
              ),
              onSubmitted: _buscarYCargarProducto,
            ),
            const SizedBox(height: 10),

            // Chips rápidos de ayuda para probar datos
            Wrap(
              spacing: 8.0,
              children: [
                const Text('Probar códigos mock:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                ActionChip(
                  label: const Text('750100000001', style: TextStyle(fontSize: 11)),
                  onPressed: () => _buscarYCargarProducto('750100000001'),
                ),
                ActionChip(
                  label: const Text('750100000002', style: TextStyle(fontSize: 11)),
                  onPressed: () => _buscarYCargarProducto('750100000002'),
                ),
                ActionChip(
                  label: const Text('123456', style: TextStyle(fontSize: 11)),
                  onPressed: () => _buscarYCargarProducto('123456'),
                ),
              ],
            ),
            const SizedBox(height: 20),

            if (_productoEncontrado) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Producto Encontrado:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    Text(
                      _nombreProducto,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 15),

              TextField(
                controller: _stockController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Stock Actual',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
              ),
              const SizedBox(height: 15),

              CheckboxListTile(
                title: const Text('¿Está cerca de caducar? (Marcar Alerta)'),
                subtitle: const Text('Mostrará una advertencia visual al cajero'),
                value: _proximoACaducar,
                onChanged: (val) {
                  setState(() => _proximoACaducar = val ?? false);
                },
              ),
              const SizedBox(height: 20),

              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
                onPressed: _guardarCambios,
                child: const Text('GUARDAR CAMBIOS', style: TextStyle(fontSize: 16)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}