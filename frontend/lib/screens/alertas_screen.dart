import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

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

  final String apiUrl = 'http://localhost:3000/api/products';

  List<Map<String, dynamic>> _productos = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  Future<void> _cargarProductos() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await http.get(Uri.parse(apiUrl));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _productos = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      } else {
        throw Exception('Error al obtener los productos');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No se pudo obtener la información del servidor.';
      });
    }
  }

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

  // Evaluación de stock bajo
  List<Map<String, dynamic>> get _productosBajoStock {
    return _productos.where((Map<String, dynamic> producto) {
      final double stock = double.tryParse(
            (producto['stock']?['\$numberDecimal'] ?? producto['stock'] ?? '0').toString(),
          ) ??
          0.0;

      final double minStock = double.tryParse(
            (producto['min_stock']?['\$numberDecimal'] ?? producto['min_stock'] ?? '5').toString(),
          ) ??
          5.0;

      return stock <= minStock;
    }).toList();
  }

  // Evaluación de productos vencidos o próximos a caducar (próximos 7 días)
  List<Map<String, dynamic>> get _productosCaducidad {
    final DateTime ahora = DateTime.now();
    final DateTime limiteAlerta = ahora.add(const Duration(days: 7));

    return _productos.where((Map<String, dynamic> producto) {
      final dynamic expData = producto['expiration_date'] ?? producto['fecha_caducidad'];
      if (expData == null) return false;

      final DateTime? fechaExp = DateTime.tryParse(expData.toString());
      if (fechaExp == null) return false;

      return fechaExp.isBefore(limiteAlerta);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> bajoStock = _productosBajoStock;
    final List<Map<String, dynamic>> caducidad = _productosCaducidad;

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
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Actualizar alertas',
              onPressed: _cargarProductos,
            ),
            const SizedBox(width: 8),
          ],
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
                    text: 'Bajo stock (${bajoStock.length})',
                  ),
                  Tab(
                    icon: const Icon(
                      Icons.event_busy_rounded,
                      color: Colors.redAccent,
                      size: 22,
                    ),
                    text: 'Próx. caducar (${caducidad.length})',
                  ),
                ],
              ),
            ),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.red),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: _cargarProductos,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    children: [
                      _buildListaBajoStock(bajoStock),
                      _buildListaCaducidad(caducidad),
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

        final String stock =
            (item['stock']?['\$numberDecimal'] ?? item['stock'] ?? '0').toString();

        final String unidad = item['unit']?.toString() ?? 'pza';

        // Extracción de datos del proveedor si viene populado como mapa u objeto
        String proveedor = 'Sin Proveedor';
        String telefonoProv = '';

        if (item['provider_id'] is Map) {
          proveedor = item['provider_id']['name']?.toString() ?? 'Sin Proveedor';
          telefonoProv = item['provider_id']['phone']?.toString() ?? '';
        } else {
          proveedor = (item['provider_name'] ?? item['proveedor'] ?? 'Sin Proveedor').toString();
          telefonoProv = (item['provider_phone'] ?? item['telefono_proveedor'] ?? '').toString();
        }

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
                            'Stock restante: $stock $unidad',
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

        final String stock =
            (item['stock']?['\$numberDecimal'] ?? item['stock'] ?? '0').toString();

        final String unidad = item['unit']?.toString() ?? 'pza';

        final dynamic expData = item['expiration_date'] ?? item['fecha_caducidad'];
        final DateTime? fechaExp =
            expData != null ? DateTime.tryParse(expData.toString()) : null;

        final String fechaTexto = fechaExp != null
            ? '${fechaExp.day.toString().padLeft(2, '0')}/'
                '${fechaExp.month.toString().padLeft(2, '0')}/'
                '${fechaExp.year}'
            : 'Desconocida';

        final bool yaVencido = fechaExp != null && fechaExp.isBefore(DateTime.now());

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
                child: Icon(
                  Icons.alarm_on_rounded,
                  color: yaVencido ? Colors.red : Colors.orange,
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
                          Icons.event_busy_outlined,
                          color: Colors.redAccent,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          yaVencido ? 'Venció el: $fechaTexto' : 'Caduca: $fechaTexto',
                          style: TextStyle(
                            color: yaVencido ? Colors.red : Colors.redAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.inventory_outlined,
                          color: subtitleColor,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'En existencia: $stock $unidad',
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
              Icon(
                Icons.warning_rounded,
                color: yaVencido ? Colors.red : Colors.redAccent,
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