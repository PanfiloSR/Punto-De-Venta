import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../services/scanner_screen.dart';

class VentasScreen extends StatefulWidget {
  const VentasScreen({super.key});

  @override
  State<VentasScreen> createState() => _VentasScreenState();
}

class _VentasScreenState extends State<VentasScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color backgroundColor = Colors.white;

  final ApiService _apiService = ApiService();

  final TextEditingController _manualCodeController = TextEditingController();
  final TextEditingController _montoRecibidoController = TextEditingController();
  final TextEditingController _clienteFiadoController = TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();

  final List<Map<String, dynamic>> _itemsTicket = [];
  double _totalVenta = 0.0;

  List<Map<String, dynamic>> _productos = [];
  bool _cargandoProductos = true;
  bool _procesandoVenta = false;

  String _opcionPagoSeleccionada = 'Efectivo';

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  @override
  void dispose() {
    _manualCodeController.dispose();
    _montoRecibidoController.dispose();
    _clienteFiadoController.dispose();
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

  Future<void> _cargarProductos() async {
    setState(() {
      _cargandoProductos = true;
    });

    final List<dynamic> productos = await _apiService.obtenerProductos();

    if (!mounted) return;

    setState(() {
      _productos = List<Map<String, dynamic>>.from(productos);
      _cargandoProductos = false;
    });
  }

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

      if (cantidad is double) {
        tempTotal += precio * cantidad;
      } else if (cantidad is int) {
        tempTotal += precio * cantidad;
      }
    }

    setState(() {
      _totalVenta = tempTotal;
    });
  }

  void _agregarProductoPorCodigo(String codigo) {
    final String codigoLimpio = codigo.trim();

    if (codigoLimpio.isEmpty) {
      _mostrarSnackBar(
        '⚠️ Ingresa un código de barras para verificar.',
        color: Colors.orange,
      );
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
            '⚠️ Stock insuficiente (${stockDisponible.toInt()} disponibles)',
            color: Colors.orange,
          );
          return;
        }

        setState(() {
          _itemsTicket[indexExistente]['cantidad'] += 1;
        });
      } else {
        if (stockDisponible < 1) {
          _mostrarSnackBar(
            '⚠️ Producto agotado en inventario',
            color: Colors.orange,
          );
          return;
        }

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

      _mostrarSnackBar(
        '✅ "$nombre" agregado al ticket',
        color: Colors.green,
      );
    } else {
      _mostrarSnackBar(
        '❌ El producto con código "$codigoLimpio" NO existe.',
        color: Colors.red,
      );
    }
  }

  void _abrirCatalogoProductos() {
    if (_cargandoProductos) {
      _mostrarSnackBar(
        '⏳ Cargando productos, intenta de nuevo en un momento.',
        color: Colors.orange,
      );
      return;
    }

    if (_productos.isEmpty) {
      _mostrarSnackBar(
        '⚠️ No hay productos disponibles.',
        color: Colors.orange,
      );
      return;
    }

    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(28),
        ),
      ),
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.60,
          minChildSize: 0.40,
          maxChildSize: 0.85,
          builder: (
            BuildContext context,
            ScrollController scrollController,
          ) {
            final productosApi = _productos;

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
                    'Selecciona un producto',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Productos por unidad y productos a granel',
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: productosApi.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext context, int index) {
                        final prod = productosApi[index];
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
                              // En vez de mutar el estado aquí (mientras la
                              // hoja modal todavía se está cerrando), regresamos
                              // el producto seleccionado como resultado del
                              // pop. La lógica real se ejecuta en el .then()
                              // de showModalBottomSheet, una vez que la hoja
                              // terminó de cerrarse por completo (animación
                              // incluida). Esto evita el crash
                              // '_dependents.isEmpty'.
                              Navigator.pop(sheetContext, {
                                'producto': prod,
                                'esGranel': esGranel,
                              });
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
                                      color:
                                          esGranel ? Colors.green : buttonColor,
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
                                              : 'Código: ${prod['bar_code']} · \$${precio.toStringAsFixed(2)} c/u · Stock: ${stock.toInt()}',
                                          style: const TextStyle(
                                            color: subtitleColor,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    esGranel
                                        ? Icons.add_chart_rounded
                                        : Icons.add_circle_outline,
                                    color:
                                        esGranel ? Colors.green : buttonColor,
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
    ).then((Map<String, dynamic>? seleccion) {
      if (seleccion == null || !mounted) return;

      final Map<String, dynamic> prodSeleccionado =
          seleccion['producto'] as Map<String, dynamic>;
      final bool esGranelSeleccionado = seleccion['esGranel'] as bool;

      if (esGranelSeleccionado) {
        _mostrarDialogoIngresarPeso(prodSeleccionado);
      } else {
        _agregarProductoPorCodigo(prodSeleccionado['bar_code'].toString());
      }
    });
  }

  void _mostrarDialogoIngresarPeso(Map<String, dynamic> producto) {
    final double precioPorKilo = _parsearNumero(
      producto['sale_price'] ?? producto['precio'] ?? producto['price'],
    );

    showDialog<double>(
      context: context,
      builder: (BuildContext dialogContext) {
        return _DialogoPesoGranel(
          producto: producto,
          precioPorKilo: precioPorKilo,
          onPesoInvalido: () {
            _mostrarSnackBar(
              'Ingresa un peso válido mayor a 0.',
              color: Colors.orange,
            );
          },
        );
      },
    ).then((double? pesoResultado) {
      if (pesoResultado == null || pesoResultado <= 0 || !mounted) return;

      setState(() {
        _itemsTicket.add({
          'id': producto['_id'].toString(),
          'nombre': "${producto['name']} ($pesoResultado kg)",
          'precio': precioPorKilo,
          'cantidad': pesoResultado,
          'esGranel': true,
          'code': producto['bar_code'] ?? 'GRANEL',
        });
      });

      _recalcularTotal();

      _mostrarSnackBar(
        '✅ ${producto['name']} ($pesoResultado kg) agregado',
        color: Colors.green,
      );
    });
  }

  void _eliminarProductoTicket(int index) {
    setState(() {
      _itemsTicket.removeAt(index);
    });

    _recalcularTotal();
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

  void _mostrarSnackBar(
    String texto, {
    Color color = Colors.black87,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  void _mostrarOpcionesCobro() {
    _montoRecibidoController.clear();
    _clienteFiadoController.clear();
    _opcionPagoSeleccionada = 'Efectivo';

    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(28),
        ),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext builderContext, StateSetter setModalState) {
            return SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
                top: 12,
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
                  const SizedBox(height: 20),
                  const Text(
                    'Finalizar venta',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 17,
                    ),
                    decoration: BoxDecoration(
                      color: headingColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Total a cobrar',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '\$${_totalVenta.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // DROPDOWN DE TIPO DE VENTA / PAGO
                  _sectionTitle(
                    icon: Icons.payments_outlined,
                    title: 'Forma de Pago / Estado',
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _opcionPagoSeleccionada,
                    decoration: _inputDecoration(
                      label: 'Selecciona una opción',
                      icon: Icons.tune_rounded,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Efectivo',
                        child: Text('Pagar en Efectivo'),
                      ),
                      DropdownMenuItem(
                        value: 'Tarjeta',
                        child: Text('Pagar con Tarjeta'),
                      ),
                      DropdownMenuItem(
                        value: 'Fiado',
                        child: Text('Registrar como Fiado'),
                      ),
                      DropdownMenuItem(
                        value: 'Apartado',
                        child: Text('Registrar como Apartado'),
                      ),
                    ],
                    onChanged: (String? nuevoValor) {
                      if (nuevoValor != null) {
                        setModalState(() {
                          _opcionPagoSeleccionada = nuevoValor;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 18),

                  // OPCIÓN 1: EFECTIVO
                  if (_opcionPagoSeleccionada == 'Efectivo') ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _montoRecibidoController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: _inputDecoration(
                              label: 'Monto recibido',
                              prefixText: '\$',
                              icon: Icons.attach_money_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          height: 56,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: buttonColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: _procesandoVenta
                                ? null
                                : () {
                                    final double monto = double.tryParse(
                                          _montoRecibidoController.text,
                                        ) ??
                                        0.0;

                                    if (monto < _totalVenta) {
                                      _mostrarSnackBar(
                                        'El efectivo ingresado es insuficiente.',
                                        color: Colors.red,
                                      );
                                      return;
                                    }

                                    final double cambio = monto - _totalVenta;

                                    Navigator.pop(sheetContext, {
                                      'tipoPago': 'Efectivo',
                                      'estatus': 'Pagado',
                                      'cambio': cambio,
                                      'cliente': 'Público General',
                                    });
                                  },
                            child: const Text(
                              'Cobrar',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ]

                  // OPCIÓN 2: TARJETA
                  else if (_opcionPagoSeleccionada == 'Tarjeta') ...[
                    TextField(
                      controller: _clienteFiadoController,
                      decoration: _inputDecoration(
                        label: 'Nombre del titular o cliente',
                        hint: 'Ej. Juan Pérez',
                        icon: Icons.person_outline_rounded,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nota: En el ticket se agregará la indicación/concepto con el nombre del titular registrado.',
                              style: TextStyle(fontSize: 12, color: headingColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: buttonColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _procesandoVenta
                            ? null
                            : () {
                                final String cliente =
                                    _clienteFiadoController.text.trim();

                                Navigator.pop(sheetContext, {
                                  'tipoPago': 'Transferencia', // O Tarjeta
                                  'estatus': 'Pagado',
                                  'cambio': 0.0,
                                  'cliente': cliente.isEmpty
                                      ? 'Público General'
                                      : cliente,
                                });
                              },
                        icon: const Icon(Icons.credit_card),
                        label: const Text(
                          'Cobrar con Tarjeta',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ]

                  // OPCIÓN 3 Y 4: FIADO / APARTADO
                  else if (_opcionPagoSeleccionada == 'Fiado' ||
                      _opcionPagoSeleccionada == 'Apartado') ...[
                    TextField(
                      controller: _clienteFiadoController,
                      decoration: _inputDecoration(
                        label: 'Nombre del cliente',
                        hint: 'Ej. Don Carlos',
                        icon: Icons.person_outline_rounded,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _opcionPagoSeleccionada == 'Fiado'
                              ? Colors.orange
                              : Colors.deepPurple,
                          side: BorderSide(
                            color: _opcionPagoSeleccionada == 'Fiado'
                                ? Colors.orange
                                : Colors.deepPurple,
                            width: 1.3,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _procesandoVenta
                            ? null
                            : () {
                                final String nombreCliente =
                                    _clienteFiadoController.text.trim();

                                if (nombreCliente.isEmpty) {
                                  _mostrarSnackBar(
                                    'Indica el nombre del cliente para ${_opcionPagoSeleccionada.toLowerCase()}.',
                                    color: Colors.orange,
                                  );
                                  return;
                                }

                                Navigator.pop(sheetContext, {
                                  'tipoPago': 'Efectivo',
                                  'estatus': _opcionPagoSeleccionada,
                                  'cambio': 0.0,
                                  'cliente': nombreCliente,
                                });
                              },
                        icon: const Icon(Icons.bookmark_added_outlined),
                        label: Text(
                          'Confirmar $_opcionPagoSeleccionada',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    ).then((Map<String, dynamic>? resultado) {
      if (resultado == null || !mounted) return;

      _procesarVenta(
        tipoPago: resultado['tipoPago'] as String,
        estatus: resultado['estatus'] as String,
        cambio: resultado['cambio'] as double,
        cliente: resultado['cliente'] as String,
      );
    });
  }

  Future<void> _procesarVenta({
    required String tipoPago,
    required String estatus,
    required double cambio,
    required String cliente,
  }) async {
    final DateTime ahora = DateTime.now();

    if (!mounted) return;

    setState(() {
      _procesandoVenta = true;
    });

    final Map<String, dynamic> datosVenta = {
      'cliente': cliente,
      'tipoPago': tipoPago,
      'estatus': estatus,
      'total': _totalVenta,
      'fecha': ahora.toIso8601String(),
      'items': _itemsTicket.map((item) {
        return {
          'product_id': item['id'],
          'name': item['nombre'],
          'price': item['precio'],
          'quantity': item['cantidad'],
          'total': (item['precio'] as double) * (item['cantidad'] as num).toDouble(),
        };
      }).toList(),
    };

    final bool ventaRegistrada = await _apiService.crearVenta(datosVenta);

    if (!ventaRegistrada) {
      debugPrint('⚠️ No se pudo registrar la venta en MongoDB Atlas.');
    }

    for (final item in _itemsTicket) {
      final dynamic cantidadVendida = item['cantidad'];
      final num cantidad = cantidadVendida is num ? cantidadVendida : 1;

      final bool exito = await _apiService.venderProducto(
        item['id'].toString(),
        cantidad,
      );

      if (!exito) {
        debugPrint(
          '⚠️ No se pudo descontar el stock de "${item['nombre']}" en el servidor.',
        );
      }
    }

    await _cargarProductos();

    if (!mounted) return;

    setState(() {
      _procesandoVenta = false;
    });

    _mostrarTicketYFinalizar(
      tipoPago: tipoPago,
      estatus: estatus,
      cambio: cambio,
      cliente: cliente,
      fecha: ahora,
    );
  }

  void _mostrarTicketYFinalizar({
    required String tipoPago,
    required String estatus,
    required double cambio,
    required String cliente,
    required DateTime fecha,
  }) {
    final String ticketTexto = _generarTextoTicket(
      tipoPago: tipoPago,
      estatus: estatus,
      cambio: cambio,
      cliente: cliente,
      fecha: fecha,
    );

    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: backgroundColor,
          surfaceTintColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.receipt_long_rounded,
                color: buttonColor,
              ),
              SizedBox(width: 10),
              Text(
                'Ticket de venta',
                style: TextStyle(
                  color: headingColor,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: containerColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    ticketTexto,
                    style: const TextStyle(
                      color: headingColor,
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _whatsappController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: _inputDecoration(
                    label: 'Teléfono WhatsApp',
                    hint: '7711234567',
                    icon: Icons.send_to_mobile_outlined,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(
                Icons.share_rounded,
                color: Colors.green,
              ),
              tooltip: 'Enviar por WhatsApp',
              onPressed: () {
                _enviarTicketWhatsapp(ticketTexto);
              },
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: buttonColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Finalizar y salir'),
            ),
          ],
        );
      },
    ).then((bool? finalizar) {
      if (finalizar == true && mounted) {
        setState(() {
          _itemsTicket.clear();
          _totalVenta = 0.0;
        });
      }
    });
  }

  String _generarTextoTicket({
    required String tipoPago,
    required String estatus,
    required double cambio,
    required String cliente,
    required DateTime fecha,
  }) {
    final String fechaFormateada = '${fecha.day.toString().padLeft(2, '0')}/'
        '${fecha.month.toString().padLeft(2, '0')}/'
        '${fecha.year} '
        '${fecha.hour.toString().padLeft(2, '0')}:'
        '${fecha.minute.toString().padLeft(2, '0')}';

    final StringBuffer sb = StringBuffer();

    sb.writeln('=== TICKET DE VENTA ===');
    sb.writeln('Fecha: $fechaFormateada');
    sb.writeln('Cliente: $cliente');
    sb.writeln('Método: $tipoPago');
    sb.writeln('Estatus: $estatus');

    if (_opcionPagoSeleccionada == 'Tarjeta') {
      sb.writeln('CONCEPTO: Pago con tarjeta a nombre de $cliente');
    }

    sb.writeln('-----------------------');

    for (final item in _itemsTicket) {
      final double precio = item['precio'] as double;
      final dynamic cantidad = item['cantidad'];

      final double subtotal =
          cantidad is num ? precio * cantidad.toDouble() : 0.0;

      if (item['esGranel'] == true) {
        sb.writeln('${item['nombre']}');
        sb.writeln(
          '   \$${precio.toStringAsFixed(2)}/kg -> \$${subtotal.toStringAsFixed(2)}',
        );
      } else {
        sb.writeln('${cantidad}x ${item['nombre']}');
        sb.writeln(
          '   \$${precio.toStringAsFixed(2)} -> \$${subtotal.toStringAsFixed(2)}',
        );
      }
    }

    sb.writeln('-----------------------');
    sb.writeln('TOTAL: \$${_totalVenta.toStringAsFixed(2)}');

    if (tipoPago == 'Efectivo' && estatus == 'Pagado') {
      sb.writeln('Cambio: \$${cambio.toStringAsFixed(2)}');
    }

    sb.writeln('\n¡Gracias por su compra!');

    return sb.toString();
  }

  void _enviarTicketWhatsapp(String ticketTexto) async {
    final String telefono = _whatsappController.text.trim();

    if (telefono.length < 10) {
      _mostrarSnackBar(
        'Ingresa un número de 10 dígitos válido.',
        color: Colors.orange,
      );
      return;
    }

    final String mensaje = Uri.encodeComponent(ticketTexto);

    final Uri url = Uri.parse(
      'https://api.whatsapp.com/send?phone=52$telefono&text=$mensaje',
    );

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        final bool abierto =
            await launchUrl(url, mode: LaunchMode.externalApplication);

        if (!abierto) {
          _mostrarSnackBar(
            'No se pudo abrir WhatsApp.',
            color: Colors.red,
          );
        }
      }
    } catch (_) {
      _mostrarSnackBar(
        'Error al intentar abrir WhatsApp.',
        color: Colors.red,
      );
    }
  }

  static InputDecoration _inputDecoration({
    required String label,
    String? hint,
    String? prefixText,
    String? suffixText,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      suffixText: suffixText,
      prefixIcon: icon == null
          ? null
          : Icon(
              icon,
              color: const Color(0xFFA5A5A5),
            ),
      filled: true,
      fillColor: containerColor,
      labelStyle: const TextStyle(
        color: subtitleColor,
      ),
      hintStyle: const TextStyle(
        color: Color(0xFFA5A5A5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(17),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(17),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(17),
        borderSide: const BorderSide(
          color: buttonColor,
          width: 1.5,
        ),
      ),
    );
  }

  Widget _sectionTitle({
    required IconData icon,
    required String title,
    Color color = buttonColor,
  }) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: color,
            size: 21,
          ),
        ),
        const SizedBox(width: 11),
        Text(
          title,
          style: const TextStyle(
            color: headingColor,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        foregroundColor: headingColor,
        surfaceTintColor: backgroundColor,
        elevation: 0,
        title: const Text(
          'Iniciar venta',
          style: TextStyle(
            color: headingColor,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(
            icon: _cargandoProductos
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: buttonColor,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, color: headingColor),
            tooltip: 'Recargar productos',
            onPressed: _cargandoProductos ? null : _cargarProductos,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('ESCANEAR'),
                        style: FilledButton.styleFrom(
                          backgroundColor: buttonColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(17),
                          ),
                        ),
                        onPressed: _abrirEscaner,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.list_alt_rounded),
                        label: const Text(
                          'PRODUCTOS / GRANEL',
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: headingColor,
                          backgroundColor: containerColor,
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(17),
                          ),
                        ),
                        onPressed: _abrirCatalogoProductos,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              TextField(
                controller: _manualCodeController,
                decoration: _inputDecoration(
                  label: 'Código de barras',
                  hint: 'Teclear código...',
                  icon: Icons.qr_code_2_rounded,
                ).copyWith(
                  suffixIcon: IconButton(
                    icon: const Icon(
                      Icons.check_circle_rounded,
                      color: buttonColor,
                      size: 28,
                    ),
                    tooltip: 'Verificar y agregar',
                    onPressed: () {
                      _agregarProductoPorCodigo(
                        _manualCodeController.text,
                      );
                    },
                  ),
                ),
                onSubmitted: _agregarProductoPorCodigo,
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ticket de venta',
                      style: TextStyle(
                        color: headingColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: containerColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_itemsTicket.length} productos',
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAFD),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFFE5EDF5),
                    ),
                  ),
                  child: _itemsTicket.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  color: buttonColor,
                                  size: 55,
                                ),
                                SizedBox(height: 13),
                                Text(
                                  'Escanea o selecciona productos para agregarlos al ticket.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: subtitleColor,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _itemsTicket.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 9),
                          itemBuilder: (
                            BuildContext context,
                            int index,
                          ) {
                            final item = _itemsTicket[index];
                            final double precio = item['precio'] as double;
                            final dynamic cantidad = item['cantidad'];
                            final bool esGranel = item['esGranel'] == true;

                            final double subtotal = cantidad is num
                                ? precio * cantidad.toDouble()
                                : 0.0;

                            return Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: containerColor,
                                borderRadius: BorderRadius.circular(17),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Icon(
                                      esGranel
                                          ? Icons.scale_rounded
                                          : Icons.check_circle_outline,
                                      color:
                                          esGranel ? Colors.green : buttonColor,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          esGranel
                                              ? item['nombre']
                                              : '${cantidad}x ${item['nombre']}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: headingColor,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          esGranel
                                              ? '\$${precio.toStringAsFixed(2)} / kg'
                                              : '\$${precio.toStringAsFixed(2)} c/u',
                                          style: const TextStyle(
                                            color: subtitleColor,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '\$${subtotal.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: headingColor,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 34,
                                        height: 34,
                                        child: IconButton(
                                          padding: EdgeInsets.zero,
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Colors.redAccent,
                                            size: 21,
                                          ),
                                          onPressed: () {
                                            _eliminarProductoTicket(index);
                                          },
                                        ),
                                      ),
                                    ],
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
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  color: headingColor,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'TOTAL',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '\$${_totalVenta.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: buttonColor,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: buttonColor.withOpacity(0.35),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: (_itemsTicket.isEmpty || _procesandoVenta)
                      ? null
                      : _mostrarOpcionesCobro,
                  icon: _procesandoVenta
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.payments_rounded),
                  label: Text(
                    _procesandoVenta
                        ? 'PROCESANDO...'
                        : 'COBRAR / FINALIZAR VENTA',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Contenido del diálogo para capturar el peso de un producto a granel.
///
/// Se implementa como su propio StatefulWidget (en vez de un
/// TextEditingController manual + StatefulBuilder) para que Flutter
/// administre el ciclo de vida del controlador de forma segura: se crea y
/// se destruye exactamente una vez, en el momento correcto, sin importar
/// cómo se cierre el diálogo (botón, barrera, o botón atrás). Esto evita
/// el error "A TextEditingController was used after being disposed",
/// que ocurre cuando el controlador se dispone manualmente desde afuera
/// mientras el propio framework todavía está desmontando el TextField.
class _DialogoPesoGranel extends StatefulWidget {
  const _DialogoPesoGranel({
    required this.producto,
    required this.precioPorKilo,
    required this.onPesoInvalido,
  });

  final Map<String, dynamic> producto;
  final double precioPorKilo;
  final VoidCallback onPesoInvalido;

  @override
  State<_DialogoPesoGranel> createState() => _DialogoPesoGranelState();
}

class _DialogoPesoGranelState extends State<_DialogoPesoGranel> {
  final TextEditingController _pesoController = TextEditingController();
  double _calculoSubtotal = 0.0;

  @override
  void dispose() {
    // Flutter garantiza que este dispose() se ejecuta exactamente una vez,
    // en el momento correcto del ciclo de vida de este widget.
    _pesoController.dispose();
    super.dispose();
  }

  void _confirmar() {
    final double peso = double.tryParse(_pesoController.text.trim()) ?? 0.0;

    if (peso <= 0) {
      widget.onPesoInvalido();
      return;
    }

    Navigator.of(context).pop(peso);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _VentasScreenState.backgroundColor,
      surfaceTintColor: _VentasScreenState.backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE7F6EC),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.scale_rounded,
              color: Colors.green,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.producto['name'] ?? 'Producto a granel',
              style: const TextStyle(
                color: _VentasScreenState.headingColor,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Precio por kilo: \$${widget.precioPorKilo.toStringAsFixed(2)}',
              style: const TextStyle(
                color: _VentasScreenState.subtitleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pesoController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: _VentasScreenState._inputDecoration(
                label: 'Peso en kilos',
                hint: '0.00',
                suffixText: 'kg',
                icon: Icons.monitor_weight_outlined,
              ),
              onChanged: (String value) {
                final double peso = double.tryParse(value.trim()) ?? 0.0;

                setState(() {
                  _calculoSubtotal = peso * widget.precioPorKilo;
                });
              },
              onSubmitted: (_) => _confirmar(),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: _VentasScreenState.containerColor,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Column(
                children: [
                  const Text(
                    'Importe',
                    style: TextStyle(
                      color: _VentasScreenState.subtitleColor,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '\$${_calculoSubtotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: _VentasScreenState.headingColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _VentasScreenState.buttonColor,
            foregroundColor: Colors.white,
          ),
          onPressed: _confirmar,
          child: const Text('Agregar al ticket'),
        ),
      ],
    );
  }
}