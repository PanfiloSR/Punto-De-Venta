import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../services/scanner_screen.dart';

class ApartadosScreen extends StatefulWidget {
  const ApartadosScreen({super.key});

  @override
  State<ApartadosScreen> createState() => _ApartadosScreenState();
}

class _ApartadosScreenState extends State<ApartadosScreen>
    with SingleTickerProviderStateMixin {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color backgroundColor = Colors.white;

  final ApiService _apiService = ApiService();
  late TabController _tabController;

  // Controladores de Texto
  final TextEditingController _manualCodeController = TextEditingController();
  final TextEditingController _clienteApartadoController =
      TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();

  // Estado del Nuevo Apartado
  final List<Map<String, dynamic>> _itemsTicket = [];
  double _totalApartado = 0.0;

  // Estado del Catálogo y Apartados Registrados
  List<Map<String, dynamic>> _productos = [];
  List<Map<String, dynamic>> _apartadosPendientes = [];
  bool _cargandoProductos = true;
  bool _cargandoApartados = false;
  bool _procesandoAction = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _cargarProductos();
    _cargarApartados();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _manualCodeController.dispose();
    _clienteApartadoController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  double _parsearNumero(dynamic valor) {
    if (valor == null) return 0.0;
    if (valor is num) return valor.toDouble();
    if (valor is Map && valor.containsKey(r'$numberDecimal')) {
      return double.tryParse(valor[r'$numberDecimal'].toString()) ?? 0.0;
    }
    return double.tryParse(valor.toString()) ?? 0.0;
  }

  // ============================================================
  // CARGA DE DATOS DE API
  // ============================================================

  Future<void> _cargarProductos() async {
    setState(() => _cargandoProductos = true);
    final List<dynamic> productos = await _apiService.obtenerProductos();

    if (!mounted) return;
    setState(() {
      _productos = List<Map<String, dynamic>>.from(productos);
      _cargandoProductos = false;
    });
  }

  Future<void> _cargarApartados() async {
    setState(() => _cargandoApartados = true);
    final List<dynamic> ventas = await _apiService.obtenerVentas();

    if (!mounted) return;

    // Filtramos únicamente las ventas registradas con estado o tipo 'Apartado' / 'Fiado'
    final apartados = ventas.where((v) {
      final tipo = v['tipoPago'] ?? v['payment_type'] ?? '';
      return tipo == 'Apartado' || tipo == 'Fiado';
    }).toList();

    setState(() {
      _apartadosPendientes = List<Map<String, dynamic>>.from(apartados);
      _cargandoApartados = false;
    });
  }

  // ============================================================
  // LÓGICA DE AGREGAR PRODUCTOS Y ESCÁNER
  // ============================================================

  Map<String, dynamic>? _obtenerProductoPorCodigo(String codigo) {
    for (final producto in _productos) {
      if (producto['bar_code']?.toString() == codigo) {
        return producto;
      }
    }
    return null;
  }

  void _recalcularTotal() {
    double tempTotal = 0.0;
    for (final item in _itemsTicket) {
      final double precio = item['precio'] as double;
      final dynamic cantidad = item['cantidad'];
      tempTotal += (cantidad is num) ? precio * cantidad.toDouble() : 0.0;
    }
    setState(() {
      _totalApartado = tempTotal;
    });
  }

  void _agregarProductoPorCodigo(String codigo) {
    final String codigoLimpio = codigo.trim();
    if (codigoLimpio.isEmpty) {
      _mostrarSnackBar('⚠️ Ingresa un código de barras.', color: Colors.orange);
      return;
    }

    final productoEncontrado = _obtenerProductoPorCodigo(codigoLimpio);

    if (productoEncontrado != null) {
      if (productoEncontrado['is_fractional'] == true ||
          productoEncontrado['esGranel'] == true) {
        _mostrarDialogoIngresarPeso(productoEncontrado);
        _manualCodeController.clear();
        return;
      }

      final String idProducto = productoEncontrado['_id'].toString();
      final String nombre = productoEncontrado['name'] ?? 'Producto Sin Nombre';
      final double precio = _parsearNumero(
        productoEncontrado['sale_price'] ??
            productoEncontrado['precio'] ??
            productoEncontrado['price'],
      );
      final double stockDisponible = _parsearNumero(productoEncontrado['stock']);

      final int indexExistente = _itemsTicket.indexWhere(
        (item) => item['id'] == idProducto,
      );

      if (indexExistente != -1) {
        final dynamic cantidadActual = _itemsTicket[indexExistente]['cantidad'];
        if (cantidadActual + 1 > stockDisponible) {
          _mostrarSnackBar(
            '⚠️ Stock insuficiente (${stockDisponible.toInt()} dispon.), pero se puede apartar.',
            color: Colors.orange,
          );
        }
        setState(() {
          _itemsTicket[indexExistente]['cantidad'] += 1;
        });
      } else {
        setState(() {
          _itemsTicket.add({
            'id': idProducto,
            'nombre': nombre,
            'precio': precio,
            'cantidad': 1,
            'esGranel': false,
            'code': productoEncontrado['bar_code'] ?? codigoLimpio,
          });
        });
      }

      _recalcularTotal();
      _manualCodeController.clear();
      _mostrarSnackBar('✅ "$nombre" agregado al apartado', color: Colors.green);
    } else {
      _mostrarSnackBar('❌ Producto no encontrado.', color: Colors.red);
    }
  }

  void _abrirEscaner() async {
    final String? codigoEscaneado = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (BuildContext context) => const ScannerScreen(),
      ),
    );

    if (codigoEscaneado != null && codigoEscaneado.isNotEmpty) {
      _agregarProductoPorCodigo(codigoEscaneado);
    }
  }

  void _abrirCatalogoProductos() {
    if (_cargandoProductos) {
      _mostrarSnackBar('⏳ Cargando productos...', color: Colors.orange);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.40,
          maxChildSize: 0.85,
          builder: (BuildContext context, ScrollController scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D8E3),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Selecciona producto a apartar',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: _productos.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext context, int index) {
                        final prod = _productos[index];
                        final bool esGranel = prod['is_fractional'] == true ||
                            prod['esGranel'] == true;
                        final double precio = _parsearNumero(
                          prod['sale_price'] ?? prod['precio'] ?? prod['price'],
                        );
                        final double stock = _parsearNumero(prod['stock']);

                        return Material(
                          color: containerColor,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () {
                              Navigator.pop(context);
                              if (esGranel) {
                                _mostrarDialogoIngresarPeso(prod);
                              } else {
                                _agregarProductoPorCodigo(
                                  prod['bar_code'].toString(),
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      esGranel
                                          ? Icons.scale_rounded
                                          : Icons.shopping_bag_outlined,
                                      color: esGranel
                                          ? Colors.green
                                          : buttonColor,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          prod['name'] ?? '',
                                          style: const TextStyle(
                                            color: headingColor,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          esGranel
                                              ? '\$${precio.toStringAsFixed(2)} / Kilo · Stock: $stock kg'
                                              : '\$${precio.toStringAsFixed(2)} c/u · Stock: ${stock.toInt()}',
                                          style: const TextStyle(
                                            color: subtitleColor,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.add_circle_outline,
                                    color: esGranel
                                        ? Colors.green
                                        : buttonColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _mostrarDialogoIngresarPeso(Map<String, dynamic> producto) {
    final TextEditingController pesoController = TextEditingController();
    final double precioPorKilo = _parsearNumero(
      producto['sale_price'] ?? producto['precio'] ?? producto['price'],
    );
    double calculoSubtotal = 0.0;

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: backgroundColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Row(
                children: [
                  const Icon(Icons.scale_rounded, color: Colors.green),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      producto['name'] ?? 'A granel',
                      style: const TextStyle(
                        color: headingColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Precio/kg: \$${precioPorKilo.toStringAsFixed(2)}',
                    style: const TextStyle(color: subtitleColor),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: pesoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autofocus: true,
                    decoration: _inputDecoration(
                      label: 'Peso (kg)',
                      hint: '0.00',
                      suffixText: 'kg',
                    ),
                    onChanged: (val) {
                      final double peso = double.tryParse(val.trim()) ?? 0.0;
                      setDialogState(() {
                        calculoSubtotal = peso * precioPorKilo;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Subtotal: \$${calculoSubtotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: headingColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: buttonColor),
                  onPressed: () {
                    final double peso =
                        double.tryParse(pesoController.text.trim()) ?? 0.0;
                    if (peso <= 0) return;

                    setState(() {
                      _itemsTicket.add({
                        'id': producto['_id'].toString(),
                        'nombre': "${producto['name']} ($peso kg)",
                        'precio': precioPorKilo,
                        'cantidad': peso,
                        'esGranel': true,
                        'code': producto['bar_code'] ?? 'GRANEL',
                      });
                    });
                    _recalcularTotal();
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Agregar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // MODAL GUARDAR APARTADO Y ENVIAR AL USUARIO
  // ============================================================

  void _mostrarDialogoGuardarApartado() {
    _clienteApartadoController.clear();
    _whatsappController.clear();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) {
        return SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            top: 16,
            left: 20,
            right: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0D8E3),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Registrar Nuevo Apartado',
                style: TextStyle(
                  color: headingColor,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _clienteApartadoController,
                decoration: _inputDecoration(
                  label: 'Nombre del Cliente',
                  hint: 'Ej. María Pérez',
                  icon: Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _whatsappController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: _inputDecoration(
                  label: 'WhatsApp (Opcional)',
                  hint: '10 dígitos',
                  icon: Icons.send_to_mobile_outlined,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: buttonColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _procesandoAction
                      ? null
                      : () async {
                          final String cliente =
                              _clienteApartadoController.text.trim();
                          if (cliente.isEmpty) {
                            _mostrarSnackBar(
                              'Ingresa el nombre del cliente.',
                              color: Colors.orange,
                            );
                            return;
                          }
                          Navigator.pop(context);
                          await _confirmarGuardarApartado(cliente);
                        },
                  icon: const Icon(Icons.bookmark_add_rounded),
                  label: const Text(
                    'GUARDAR APARTADO',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmarGuardarApartado(String cliente) async {
    final DateTime ahora = DateTime.now();
    setState(() => _procesandoAction = true);

    final Map<String, dynamic> datosApartado = {
      'cliente': cliente,
      'tipoPago': 'Apartado',
      'total': _totalApartado,
      'fecha': ahora.toIso8601String(),
      'items': _itemsTicket.map((item) {
        return {
          'id': item['id'],
          'nombre': item['nombre'],
          'precio': item['precio'],
          'cantidad': item['cantidad'],
          'esGranel': item['esGranel'],
        };
      }).toList(),
    };

    final bool exito = await _apiService.crearVenta(datosApartado);

    setState(() => _procesandoAction = false);

    if (exito) {
      final String ticketTexto = _generarTextoApartado(
        cliente: cliente,
        fecha: ahora,
      );

      if (_whatsappController.text.trim().length == 10) {
        _enviarWhatsapp(ticketTexto, _whatsappController.text.trim());
      }

      _mostrarSnackBar('✅ Apartado guardado con éxito', color: Colors.green);

      setState(() {
        _itemsTicket.clear();
        _totalApartado = 0.0;
      });

      _cargarApartados();
      _tabController.animateTo(1); // Cambia automáticamente a la lista
    } else {
      _mostrarSnackBar('❌ Falló al guardar el apartado', color: Colors.red);
    }
  }

  // ============================================================
  // COBRAR/PROCESAR UN APARTADO GUARDADO
  // ============================================================

  void _mostrarDetalleYCobrarApartado(Map<String, dynamic> apartado) {
    final List<dynamic> items = apartado['items'] ?? [];
    final double total = _parsearNumero(apartado['total']);
    final String cliente = apartado['cliente'] ?? 'Cliente';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0D8E3),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Apartado: $cliente',
                style: const TextStyle(
                  color: headingColor,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (context, idx) {
                    final it = items[idx];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        it['nombre'] ?? 'Producto',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text('Cant: ${it['cantidad']}'),
                      trailing: Text(
                        '\$${_parsearNumero(it['precio']).toStringAsFixed(2)}',
                      ),
                    );
                  },
                ),
              ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TOTAL',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '\$${total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: buttonColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF43A047),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    await _liquidarApartado(apartado);
                  },
                  icon: const Icon(Icons.shopping_cart_checkout_rounded),
                  label: const Text(
                    'PROCESAR Y COBRAR VENTA',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _liquidarApartado(Map<String, dynamic> apartado) async {
    setState(() => _procesandoAction = true);

    final List<dynamic> items = apartado['items'] ?? [];

    // 1. Descontar el stock de cada producto en el servidor
    for (final item in items) {
      final dynamic cantidadVendida = item['cantidad'];
      final num cantidad = cantidadVendida is num ? cantidadVendida : 1;
      final String prodId = item['id']?.toString() ?? '';

      if (prodId.isNotEmpty) {
        await _apiService.venderProducto(prodId, cantidad);
      }
    }

    _mostrarSnackBar('✅ Venta procesada y stock reducido.', color: Colors.green);
    setState(() => _procesandoAction = false);

    _cargarApartados();
    _cargarProductos();
  }

  // ============================================================
  // AUXILIARES DE UI Y TEXTO
  // ============================================================

  String _generarTextoApartado({
    required String cliente,
    required DateTime fecha,
  }) {
    final StringBuffer sb = StringBuffer();
    sb.writeln('=== TICKET DE APARTADO ===');
    sb.writeln('Cliente: $cliente');
    sb.writeln('-----------------------');

    for (final item in _itemsTicket) {
      final double precio = item['precio'] as double;
      final dynamic cantidad = item['cantidad'];
      final double subtotal =
          (cantidad is num) ? precio * cantidad.toDouble() : 0.0;
      sb.writeln('${cantidad}x ${item['nombre']} -> \$${subtotal.toStringAsFixed(2)}');
    }

    sb.writeln('-----------------------');
    sb.writeln('TOTAL APARTADO: \$${_totalApartado.toStringAsFixed(2)}');
    return sb.toString();
  }

  void _enviarWhatsapp(String texto, String telefono) async {
    final String mensaje = Uri.encodeComponent(texto);
    final Uri url = Uri.parse('https://api.whatsapp.com/send?phone=52$telefono&text=$mensaje');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _mostrarSnackBar(String texto, {Color color = Colors.black87}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    String? suffixText,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffixText,
      prefixIcon: icon == null ? null : Icon(icon, color: subtitleColor),
      filled: true,
      fillColor: containerColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
  }

  // ============================================================
  // CONSTRUCCIÓN DE LA PANTALLA
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        foregroundColor: headingColor,
        elevation: 0,
        title: const Text(
          'Módulo de Apartados',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: buttonColor,
          unselectedLabelColor: subtitleColor,
          indicatorColor: buttonColor,
          tabs: const [
            Tab(icon: Icon(Icons.add_shopping_cart), text: 'Nuevo Apartado'),
            Tab(icon: Icon(Icons.bookmark_border), text: 'Lista de Apartados'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCrearApartadoTab(),
          _buildListaApartadosTab(),
        ],
      ),
    );
  }

  // PESTAÑA 1: CREAR APARTADO (IGUAL A VENTAS SCREEN SIN COBRAR)
  // PESTAÑA 1: CREAR APARTADO (IGUAL A VENTAS SCREEN SIN COBRAR)
  Widget _buildCrearApartadoTab() {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight,
              ),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: FilledButton.icon(
                                icon: const Icon(Icons.qr_code_scanner_rounded),
                                label: const Text('ESCANEAR'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: buttonColor,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: _abrirEscaner,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.list_alt_rounded),
                                label: const Text('PRODUCTOS'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: headingColor,
                                  backgroundColor: containerColor,
                                  side: BorderSide.none,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: _abrirCatalogoProductos,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _manualCodeController,
                        decoration: _inputDecoration(
                          label: 'Código de barras',
                          icon: Icons.qr_code_2_rounded,
                        ).copyWith(
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.check_circle, color: buttonColor),
                            onPressed: () =>
                                _agregarProductoPorCodigo(_manualCodeController.text),
                          ),
                        ),
                        onSubmitted: _agregarProductoPorCodigo,
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7FAFD),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFE5EDF5)),
                          ),
                          child: _itemsTicket.isEmpty
                              ? const Center(
                                  child: Text(
                                    'Agrega productos para crear un apartado.',
                                    style: TextStyle(color: subtitleColor),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: _itemsTicket.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (context, index) {
                                    final item = _itemsTicket[index];
                                    final double precio = item['precio'] as double;
                                    final dynamic cantidad = item['cantidad'];
                                    final double subtotal = (cantidad is num)
                                        ? precio * cantidad.toDouble()
                                        : 0.0;

                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: containerColor,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${cantidad}x ${item['nombre']}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: headingColor,
                                                  ),
                                                ),
                                                Text(
                                                  '\$${precio.toStringAsFixed(2)} c/u',
                                                  style: const TextStyle(
                                                    color: subtitleColor,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            '\$${subtotal.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              color: headingColor,
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: Colors.redAccent,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _itemsTicket.removeAt(index);
                                                _recalcularTotal();
                                              });
                                            },
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: headingColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'TOTAL APARTADO',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '\$${_totalApartado.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: buttonColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _itemsTicket.isEmpty
                              ? null
                              : _mostrarDialogoGuardarApartado,
                          icon: const Icon(Icons.bookmark_add_rounded),
                          label: const Text(
                            'GUARDAR / ENVIAR APARTADO',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // PESTAÑA 2: LISTA DE APARTADOS DISPONIBLES PARA VENDER
  Widget _buildListaApartadosTab() {
    if (_cargandoApartados) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_apartadosPendientes.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.bookmark_border_rounded,
              size: 60,
              color: subtitleColor,
            ),
            const SizedBox(height: 12),
            const Text(
              'No hay apartados pendientes.',
              style: TextStyle(
                color: headingColor,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _cargarApartados,
              child: const Text('Actualizar'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _cargarApartados,
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: _apartadosPendientes.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = _apartadosPendientes[index];
          final String cliente = item['cliente'] ?? 'Cliente';
          final double total = _parsearNumero(item['total']);

          return Material(
            color: containerColor,
            borderRadius: BorderRadius.circular(18),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              title: Text(
                cliente,
                style: const TextStyle(
                  color: headingColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              subtitle: Text(
                'Total: \$${total.toStringAsFixed(2)}',
                style: const TextStyle(color: subtitleColor),
              ),
              trailing: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _mostrarDetalleYCobrarApartado(item),
                icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('VENDER'),
              ),
            ),
          );
        },
      ),
    );
  }
}