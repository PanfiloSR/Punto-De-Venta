import 'package:flutter/material.dart';
import '../services/mock_db_service.dart';

class HistorialVentasScreen extends StatefulWidget {
  const HistorialVentasScreen({super.key});

  @override
  State<HistorialVentasScreen> createState() => _HistorialVentasScreenState();
}

class _HistorialVentasScreenState extends State<HistorialVentasScreen> {
  List<Map<String, dynamic>> _ventas = [];
  String _filtroTipo = 'Todos'; // 'Todos', 'Efectivo', 'Fiado'

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  void _cargarHistorial() {
    setState(() {
      _ventas = MockDbService.obtenerHistorial();
    });
  }

  List<Map<String, dynamic>> get _ventasFiltradas {
    if (_filtroTipo == 'Todos') {
      return _ventas;
    }
    return _ventas.where((v) => v['tipoPago'] == _filtroTipo).toList();
  }

  void _mostrarDetalleVenta(Map<String, dynamic> venta) {
    final DateTime fecha = venta['fecha'] is DateTime 
        ? venta['fecha'] 
        : (DateTime.tryParse(venta['fecha']?.toString() ?? '') ?? DateTime.now());
        
    final fechaFormateada =
        "${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}";
    final List items = venta['items'] ?? [];
    final double totalVenta = double.tryParse(venta['total']?.toString() ?? '0') ?? 0.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Detalle de Venta",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Chip(
                    label: Text(
                      venta['tipoPago'] ?? 'Efectivo',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    backgroundColor: venta['tipoPago'] == 'Fiado' ? Colors.orange : Colors.green,
                  ),
                ],
              ),
              const Divider(),
              Text("📅 Fecha: $fechaFormateada"),
              Text("👤 Cliente: ${venta['cliente'] ?? 'Público General'}"),
              const SizedBox(height: 12),
              const Text("Productos:", style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final double precio = double.tryParse(item['precio']?.toString() ?? '0') ?? 0.0;
                    final int cantidad = int.tryParse(item['cantidad']?.toString() ?? '1') ?? 1;
                    final double subtotal = precio * cantidad;

                    return ListTile(
                      dense: true,
                      title: Text("${cantidad}x ${item['nombre'] ?? 'Producto'}"),
                      subtitle: Text("\$${precio.toStringAsFixed(2)} c/u"),
                      trailing: Text(
                        "\$${subtotal.toStringAsFixed(2)}",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("TOTAL:", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text(
                    "\$${totalVenta.toStringAsFixed(2)}",
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial de Ventas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _cargarHistorial,
          ),
        ],
      ),
      body: Column(
        children: [
          // FILTROS (Todos, Efectivo, Fiado)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                const Text("Filtrar: ", style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 10),
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Todos', label: Text('Todos')),
                      ButtonSegment(value: 'Efectivo', label: Text('Efectivo')),
                      ButtonSegment(value: 'Fiado', label: Text('Fiado')),
                    ],
                    selected: {_filtroTipo},
                    onSelectionChanged: (Set<String> newSelection) {
                      setState(() {
                        _filtroTipo = newSelection.first;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(),

          // LISTA DE VENTAS
          Expanded(
            child: _ventasFiltradas.isEmpty
                ? const Center(
                    child: Text(
                      'No hay ventas registradas.',
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: _ventasFiltradas.length,
                    itemBuilder: (context, index) {
                      final venta = _ventasFiltradas[index];
                      final DateTime fecha = venta['fecha'] is DateTime 
                          ? venta['fecha'] 
                          : (DateTime.tryParse(venta['fecha']?.toString() ?? '') ?? DateTime.now());
                      final esFiado = venta['tipoPago'] == 'Fiado';
                      final double total = double.tryParse(venta['total']?.toString() ?? '0') ?? 0.0;

                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: esFiado ? Colors.orange.shade100 : Colors.green.shade100,
                            child: Icon(
                              esFiado ? Icons.assignment_late : Icons.attach_money,
                              color: esFiado ? Colors.orange.shade800 : Colors.green.shade800,
                            ),
                          ),
                          title: Text(
                            "\$${total.toStringAsFixed(2)} - ${venta['cliente'] ?? 'Cliente'}",
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            "${fecha.day}/${fecha.month}/${fecha.year} ${fecha.hour}:${fecha.minute.toString().padLeft(2, '0')} • ${venta['tipoPago']}",
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _mostrarDetalleVenta(venta),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}