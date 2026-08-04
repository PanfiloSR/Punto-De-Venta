import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/mock_db_service.dart';

class AlertasScreen extends StatefulWidget {
  const AlertasScreen({super.key});

  @override
  State<AlertasScreen> createState() => _AlertasScreenState();
}

class _AlertasScreenState extends State<AlertasScreen> {
  // Abrir directamente el contacto registrado
  void _abrirContactoProveedor(String telefono) async {
    final telefonoLimpio = telefono.replaceAll(RegExp(r'[^0-9]'), '');
    if (telefonoLimpio.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ El proveedor no tiene un número válido.')),
      );
      return;
    }

    final Uri url = Uri.parse("tel:$telefonoLimpio");

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la aplicación de contactos/teléfono.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Filtrar productos con stock bajo (<= 5)
    final productosBajoStock = MockDbService.productos.where((p) {
      final double stock = double.tryParse((p['stock'] ?? '0').toString()) ?? 0.0;
      return stock <= 5;
    }).toList();

    // Filtrar productos marcados como próximos a caducar
    final productosCaducidad = MockDbService.productos.where((p) {
      return p['proximoACaducar'] == true;
    }).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Alertas'),
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                text: 'Bajo Stock (${productosBajoStock.length})',
              ),
              Tab(
                icon: const Icon(Icons.event_busy, color: Colors.red),
                text: 'Próx. Caducar (${productosCaducidad.length})',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: BAJO STOCK
            _buildListaBajoStock(productosBajoStock),

            // TAB 2: PRÓXIMOS A CADUCAR
            _buildListaCaducidad(productosCaducidad),
          ],
        ),
      ),
    );
  }

  Widget _buildListaBajoStock(List<Map<String, dynamic>> lista) {
    if (lista.isEmpty) {
      return const Center(
        child: Text('Sin alertas de stock bajo.'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: lista.length,
      itemBuilder: (context, index) {
        final item = lista[index];
        final String nombre = item['name'] ?? 'Producto';
        final String stock = (item['stock'] ?? '0').toString();
        final String proveedor = item['provider_name'] ?? item['proveedor'] ?? 'Sin Proveedor';
        final String telefonoProv = (item['provider_phone'] ?? item['telefono_proveedor'] ?? '').toString();

        return Card(
          elevation: 2,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.orangeAccent,
              child: Icon(Icons.inventory_2, color: Colors.white),
            ),
            title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Stock restante: $stock', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
                Text('Proveedor: $proveedor', style: const TextStyle(fontSize: 12)),
              ],
            ),
            trailing: telefonoProv.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.call, color: Colors.green),
                    tooltip: 'Llamar / Contactar Proveedor',
                    onPressed: () => _abrirContactoProveedor(telefonoProv),
                  )
                : const Text('Sin Teléfono', style: TextStyle(fontSize: 10, color: Colors.grey)),
          ),
        );
      },
    );
  }

  Widget _buildListaCaducidad(List<Map<String, dynamic>> lista) {
    if (lista.isEmpty) {
      return const Center(
        child: Text('Sin alertas de alimentos por caducar.'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: lista.length,
      itemBuilder: (context, index) {
        final item = lista[index];
        final String nombre = item['name'] ?? 'Producto';
        final String stock = (item['stock'] ?? '0').toString();

        return Card(
          elevation: 2,
          color: Colors.red.shade50,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.red,
              child: Icon(Icons.alarm_on, color: Colors.white),
            ),
            title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('En existencia: $stock'),
            trailing: const Icon(Icons.warning, color: Colors.red),
          ),
        );
      },
    );
  }
}