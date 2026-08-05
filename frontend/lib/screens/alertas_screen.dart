import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/mock_db_service.dart';

class AlertasScreen extends StatefulWidget {
  const AlertasScreen({super.key});

  @override
  State<AlertasScreen> createState() {
    return _AlertasScreenState();
  }
}

class _AlertasScreenState extends State<AlertasScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color backgroundColor = Colors.white;

  // Abrir directamente el contacto registrado.
  void _abrirContactoProveedor(String telefono) async {
    final String telefonoLimpio = telefono.replaceAll(RegExp(r'[^0-9]'), '');

    if (telefonoLimpio.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            '❌ El proveedor no tiene un número válido.',
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
      return;
    }

    final Uri url = Uri.parse('tel:$telefonoLimpio');

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        await launchUrl(
          url,
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'No se pudo abrir la aplicación de contactos/teléfono.',
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Filtrar productos con stock bajo (<= 5).
    final List<Map<String, dynamic>> productosBajoStock =
        MockDbService.productos.where((Map<String, dynamic> producto) {
      final double stock = double.tryParse(
            (producto['stock'] ?? '0').toString(),
          ) ??
          0.0;

      return stock <= 5;
    }).toList();

    // Filtrar productos marcados como próximos a caducar.
    final List<Map<String, dynamic>> productosCaducidad =
        MockDbService.productos.where((Map<String, dynamic> producto) {
      return producto['proximoACaducar'] == true;
    }).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: backgroundColor,
        appBar: AppBar(
          backgroundColor: backgroundColor,
          foregroundColor: headingColor,
          surfaceTintColor: backgroundColor,
          elevation: 0,
          title: const Text(
            'Alertas',
            style: TextStyle(
              color: headingColor,
              fontWeight: FontWeight.w900,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(72),
            child: Container(
              margin: const EdgeInsets.fromLTRB(
                20,
                4,
                20,
                12,
              ),
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: containerColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: headingColor.withOpacity(0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                labelColor: headingColor,
                unselectedLabelColor: subtitleColor,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  Tab(
                    icon: const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange,
                      size: 22,
                    ),
                    text: 'Bajo stock (${productosBajoStock.length})',
                  ),
                  Tab(
                    icon: const Icon(
                      Icons.event_busy_rounded,
                      color: Colors.redAccent,
                      size: 22,
                    ),
                    text: 'Próx. caducar (${productosCaducidad.length})',
                  ),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildListaBajoStock(productosBajoStock),
            _buildListaCaducidad(productosCaducidad),
          ],
        ),
      ),
    );
  }

  Widget _buildListaBajoStock(
    List<Map<String, dynamic>> lista,
  ) {
    if (lista.isEmpty) {
      return _buildEstadoVacio(
        icon: Icons.inventory_2_outlined,
        title: 'Sin alertas de stock bajo',
        subtitle: 'Todos los productos tienen existencias suficientes.',
        color: Colors.orange,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        20,
        14,
        20,
        30,
      ),
      itemCount: lista.length,
      separatorBuilder: (
        BuildContext context,
        int index,
      ) {
        return const SizedBox(height: 12);
      },
      itemBuilder: (
        BuildContext context,
        int index,
      ) {
        final Map<String, dynamic> item = lista[index];

        final String nombre = item['name']?.toString() ?? 'Producto';

        final String stock = (item['stock'] ?? '0').toString();

        final String proveedor =
            (item['provider_name'] ?? item['proveedor'] ?? 'Sin Proveedor')
                .toString();

        final String telefonoProv =
            (item['provider_phone'] ?? item['telefono_proveedor'] ?? '')
                .toString();

        return Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: containerColor,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: headingColor.withOpacity(0.035),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: Colors.orange,
                  size: 27,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.redAccent,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Stock restante: $stock',
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.local_shipping_outlined,
                          color: subtitleColor,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Proveedor: $proveedor',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: subtitleColor,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (telefonoProv.isNotEmpty)
                Material(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      _abrirContactoProveedor(
                        telefonoProv,
                      );
                    },
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.call_outlined,
                        color: Colors.green,
                        size: 23,
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(
                  width: 62,
                  child: Text(
                    'Sin teléfono',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildListaCaducidad(
    List<Map<String, dynamic>> lista,
  ) {
    if (lista.isEmpty) {
      return _buildEstadoVacio(
        icon: Icons.event_available_outlined,
        title: 'Sin productos próximos a caducar',
        subtitle: 'No hay alertas de caducidad registradas.',
        color: Colors.redAccent,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        20,
        14,
        20,
        30,
      ),
      itemCount: lista.length,
      separatorBuilder: (
        BuildContext context,
        int index,
      ) {
        return const SizedBox(height: 12);
      },
      itemBuilder: (
        BuildContext context,
        int index,
      ) {
        final Map<String, dynamic> item = lista[index];

        final String nombre = item['name']?.toString() ?? 'Producto';

        final String stock = (item['stock'] ?? '0').toString();

        return Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0F1),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: const Color(0xFFFFD5D8),
            ),
            boxShadow: [
              BoxShadow(
                color: headingColor.withOpacity(0.03),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.alarm_on_rounded,
                  color: Colors.redAccent,
                  size: 27,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(
                          Icons.inventory_outlined,
                          color: subtitleColor,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'En existencia: $stock',
                          style: const TextStyle(
                            color: subtitleColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(
                Icons.warning_rounded,
                color: Colors.redAccent,
                size: 28,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEstadoVacio({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: color,
                size: 38,
              ),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: headingColor,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: subtitleColor,
                fontSize: 14,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
