import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/mock_db_service.dart';
import '../services/scanner_screen.dart';

class VentasScreen extends StatefulWidget {
  const VentasScreen({super.key});

  @override
  State<VentasScreen> createState() => _VentasScreenState();
}

class _VentasScreenState extends State<VentasScreen> {
  final TextEditingController _manualCodeController = TextEditingController();
  final TextEditingController _montoRecibidoController = TextEditingController();
  final TextEditingController _clienteFiadoController = TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();

  final List<Map<String, dynamic>> _itemsTicket = [];
  double _totalVenta = 0.0;

  void _recalcularTotal() {
    double tempTotal = 0.0;
    for (var item in _itemsTicket) {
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

  // --- BÚSQUEDA Y CONFIRMACIÓN POR CÓDIGO DE BARRAS ---
  void _agregarProductoPorCodigo(String codigo) {
    final codigoLimpio = codigo.trim();
    if (codigoLimpio.isEmpty) {
      _mostrarSnackBar("⚠️ Ingresa un código de barras para verificar.", color: Colors.orange);
      return;
    }

    final productoEncontrado = MockDbService.obtenerProductoPorCodigo(codigoLimpio);

    if (productoEncontrado != null) {
      // Si el producto es a granel, redirigimos al diálogo de peso
      if (productoEncontrado['esGranel'] == true) {
        _mostrarDialogoIngresarPeso(productoEncontrado);
        _manualCodeController.clear();
        return;
      }

      final String idProducto = productoEncontrado['_id'].toString();
      final String nombre = productoEncontrado['name'] ?? 'Producto Sin Nombre';
      
      final double precio = double.tryParse(
            (productoEncontrado['sale_price'] ?? productoEncontrado['price'] ?? '0').toString(),
          ) ?? 0.0;

      final double stockDisponible = double.tryParse(
            (productoEncontrado['stock'] ?? '0').toString(),
          ) ?? 0.0;

      final indexExistente = _itemsTicket.indexWhere((item) => item['id'] == idProducto);

      if (indexExistente != -1) {
        final dynamic cantidadActual = _itemsTicket[indexExistente]['cantidad'];
        if (cantidadActual + 1 > stockDisponible) {
          _mostrarSnackBar("⚠️ Stock insuficiente (${stockDisponible.toInt()} disponibles)", color: Colors.orange);
          return;
        }
        setState(() {
          _itemsTicket[indexExistente]['cantidad'] += 1;
        });
      } else {
        if (stockDisponible < 1) {
          _mostrarSnackBar("⚠️ Producto agotado en inventario", color: Colors.orange);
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
      _mostrarSnackBar('✅ "$nombre" agregado al ticket', color: Colors.green);
    } else {
      _mostrarSnackBar('❌ El producto con código "$codigoLimpio" NO existe.', color: Colors.red);
    }
  }

  // --- MODAL DE PRODUCTOS / A GRANEL ---
  void _abrirCatalogoProductos() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.85,
          builder: (context, scrollController) {
            final productosMock = MockDbService.productos;

            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Selecciona un Producto / A Granel",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: productosMock.length,
                      itemBuilder: (context, index) {
                        final prod = productosMock[index];
                        final bool esGranel = prod['esGranel'] == true;
                        final double precio = double.tryParse((prod['sale_price'] ?? '0').toString()) ?? 0.0;

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: esGranel ? Colors.lightGreen.shade100 : Colors.blue.shade100,
                            child: Icon(
                              esGranel ? Icons.scale : Icons.shopping_bag,
                              color: esGranel ? Colors.green.shade800 : Colors.blue.shade800,
                            ),
                          ),
                          title: Text(
                            prod['name'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            esGranel 
                              ? "\$${precio.toStringAsFixed(2)} / Kilo"
                              : "Código: ${prod['bar_code']} | \$${precio.toStringAsFixed(2)} c/u",
                          ),
                          trailing: Icon(
                            esGranel ? Icons.add_chart : Icons.add_circle_outline,
                            color: Colors.green,
                          ),
                          onTap: () {
                            Navigator.pop(context); // Cierra la lista
                            if (esGranel) {
                              _mostrarDialogoIngresarPeso(prod);
                            } else {
                              _agregarProductoPorCodigo(prod['bar_code'].toString());
                            }
                          },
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

  // --- DIÁLOGO PARA INGRESAR PESO A GRANEL ---
  void _mostrarDialogoIngresarPeso(Map<String, dynamic> producto) {
    final TextEditingController pesoController = TextEditingController();
    final double precioPorKilo = double.tryParse((producto['sale_price'] ?? '0').toString()) ?? 0.0;
    double calculoSubtotal = 0.0;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.scale, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      producto['name'] ?? 'Producto A Granel',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Precio por Kilo: \$${precioPorKilo.toStringAsFixed(2)}",
                      style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.grey)),
                  const SizedBox(height: 15),
                  TextField(
                    controller: pesoController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Ingresa el peso en Kilos (ej. 0.5 o 1.25)',
                      hintText: '0.00',
                      suffixText: 'kg',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (val) {
                      final double peso = double.tryParse(val.trim()) ?? 0.0;
                      setDialogState(() {
                        calculoSubtotal = peso * precioPorKilo;
                      });
                    },
                  ),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(10),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      "Importe: \$${calculoSubtotal.toStringAsFixed(2)}",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                  onPressed: () {
                    final double peso = double.tryParse(pesoController.text.trim()) ?? 0.0;
                    if (peso <= 0) {
                      _mostrarSnackBar("Ingresa un peso válido mayor a 0.", color: Colors.orange);
                      return;
                    }

                    setState(() {
                      _itemsTicket.add({
                        'id': producto['_id'].toString(),
                        'nombre': "${producto['name']} ($peso kg)",
                        'precio': precioPorKilo,
                        'cantidad': peso, // Guardamos los kilos como cantidad
                        'esGranel': true,
                        'code': producto['bar_code'] ?? 'GRANEL',
                      });
                    });

                    _recalcularTotal();
                    Navigator.pop(dialogContext);
                    _mostrarSnackBar('✅ ${producto['name']} ($peso kg) agregado', color: Colors.green);
                  },
                  child: const Text('Agregar al Ticket'),
                ),
              ],
            );
          },
        );
      },
    );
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
      MaterialPageRoute(builder: (context) => const ScannerScreen()),
    );

    if (codigoEscaneado != null && codigoEscaneado.isNotEmpty) {
      _agregarProductoPorCodigo(codigoEscaneado);
    }
  }

  void _mostrarSnackBar(String texto, {Color color = Colors.black87}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // --- MODAL PARA ELECCIÓN DE PAGO ---
  void _mostrarOpcionesCobro() {
    _montoRecibidoController.clear();
    _clienteFiadoController.clear();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            top: 20,
            left: 20,
            right: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Total a cobrar: \$${_totalVenta.toStringAsFixed(2)}",
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
              ),
              const SizedBox(height: 16),

              // EFECTIVO
              const Text("1. Pago en Efectivo", style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _montoRecibidoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Recibido (\$)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      final double monto = double.tryParse(_montoRecibidoController.text) ?? 0.0;
                      if (monto < _totalVenta) {
                        _mostrarSnackBar("El efectivo ingresado es insuficiente.", color: Colors.red);
                        return;
                      }
                      final double cambio = monto - _totalVenta;
                      Navigator.pop(context);
                      _procesarVenta(tipoPago: "Efectivo", cambio: cambio, cliente: "Público General");
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                    child: const Text("Cobrar"),
                  ),
                ],
              ),
              const Divider(height: 32),

              // FIADO
              const Text("2. Registrar como Fiado (Crédito)", style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: _clienteFiadoController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del Cliente',
                  hintText: 'Ej. Don Carlos',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    final String nombreCliente = _clienteFiadoController.text.trim();
                    if (nombreCliente.isEmpty) {
                      _mostrarSnackBar("Indica el nombre del cliente que fiará.", color: Colors.orange);
                      return;
                    }
                    Navigator.pop(context);
                    _procesarVenta(tipoPago: "Fiado", cambio: 0.0, cliente: nombreCliente);
                  },
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.orange),
                  child: const Text("Confirmar Fiado"),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- REGISTRO DE VENTA Y DESCUENTO DE STOCK ---
  void _procesarVenta({required String tipoPago, required double cambio, required String cliente}) {
    final DateTime ahora = DateTime.now();

    final Map<String, dynamic> registroVenta = {
      'fecha': ahora,
      'fechaIso': ahora.toIso8601String(),
      'total': _totalVenta,
      'tipoPago': tipoPago,
      'cliente': cliente,
      'items': List<Map<String, dynamic>>.from(_itemsTicket),
    };

    MockDbService.registrarVenta(registroVenta);

    for (var item in _itemsTicket) {
      final index = MockDbService.productos.indexWhere((p) => p['_id'].toString() == item['id'].toString());
      if (index != -1) {
        final double stockActual = double.tryParse(MockDbService.productos[index]['stock']?.toString() ?? '0') ?? 0.0;
        final dynamic cantidadVendida = item['cantidad'];
        final double desc = (cantidadVendida is num) ? cantidadVendida.toDouble() : 1.0;
        MockDbService.productos[index]['stock'] = (stockActual - desc).clamp(0.0, 999999.0);
      }
    }

    _mostrarTicketYFinalizar(tipoPago: tipoPago, cambio: cambio, cliente: cliente, fecha: ahora);
  }

  void _mostrarTicketYFinalizar({
    required String tipoPago,
    required double cambio,
    required String cliente,
    required DateTime fecha,
  }) {
    final String ticketTexto = _generarTextoTicket(
      tipoPago: tipoPago,
      cambio: cambio,
      cliente: cliente,
      fecha: fecha,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.receipt_long, color: Colors.green),
            SizedBox(width: 8),
            Text("Ticket de Venta"),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Text(
                  ticketTexto,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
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
                decoration: const InputDecoration(
                  labelText: 'Teléfono WhatsApp (10 dígitos)',
                  hintText: '7711234567',
                  prefixIcon: Icon(Icons.send_to_mobile),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.green),
            tooltip: 'Enviar por WhatsApp',
            onPressed: () => _enviarTicketWhatsapp(ticketTexto),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.pop(context);
            },
            child: const Text("Finalizar y Salir"),
          ),
        ],
      ),
    );
  }

  String _generarTextoTicket({
    required String tipoPago,
    required double cambio,
    required String cliente,
    required DateTime fecha,
  }) {
    final fechaFormateada =
        "${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}";

    StringBuffer sb = StringBuffer();
    sb.writeln("=== TICKET DE VENTA ===");
    sb.writeln("Fecha: $fechaFormateada");
    sb.writeln("Cliente: $cliente");
    sb.writeln("Método: $tipoPago");
    sb.writeln("-----------------------");
    for (var item in _itemsTicket) {
      final double precio = item['precio'] as double;
      final dynamic cantidad = item['cantidad'];
      final double subtotal = (cantidad is num) ? precio * cantidad.toDouble() : 0.0;
      
      if (item['esGranel'] == true) {
        sb.writeln("${item['nombre']}");
        sb.writeln("   \$${precio.toStringAsFixed(2)}/kg -> \$${subtotal.toStringAsFixed(2)}");
      } else {
        sb.writeln("${cantidad}x ${item['nombre']}");
        sb.writeln("   \$${precio.toStringAsFixed(2)} -> \$${subtotal.toStringAsFixed(2)}");
      }
    }
    sb.writeln("-----------------------");
    sb.writeln("TOTAL: \$${_totalVenta.toStringAsFixed(2)}");
    if (tipoPago == "Efectivo") {
      sb.writeln("Cambio: \$${cambio.toStringAsFixed(2)}");
    }
    sb.writeln("\n¡Gracias por su compra!");
    return sb.toString();
  }

  void _enviarTicketWhatsapp(String ticketTexto) async {
    final telefono = _whatsappController.text.trim();
    if (telefono.length < 10) {
      _mostrarSnackBar("Ingresa un número de 10 dígitos válido.", color: Colors.orange);
      return;
    }

    final mensaje = Uri.encodeComponent(ticketTexto);
    final url = Uri.parse("https://api.whatsapp.com/send?phone=52$telefono&text=$mensaje");

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        final lizo = await launchUrl(url, mode: LaunchMode.externalApplication);
        if (!lizo) {
          _mostrarSnackBar("No se pudo abrir WhatsApp.", color: Colors.red);
        }
      }
    } catch (e) {
      _mostrarSnackBar("Error al intentar abrir WhatsApp.", color: Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar Venta')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('ESCANEAR'),
                    onPressed: _abrirEscaner,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.list_alt),
                    label: const Text('PRODUCTOS / GRANEL'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade50,
                    ),
                    onPressed: _abrirCatalogoProductos,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // CAMPO CON BOTÓN CONFIRMAR CÓDIGO
            TextField(
              controller: _manualCodeController,
              decoration: InputDecoration(
                labelText: 'Teclear código de barras...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.check_circle, color: Colors.green, size: 28),
                  tooltip: 'Verificar y Agregar',
                  onPressed: () => _agregarProductoPorCodigo(_manualCodeController.text),
                ),
              ),
              onSubmitted: _agregarProductoPorCodigo,
            ),
            const SizedBox(height: 15),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Ticket de Venta:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const SizedBox(height: 5),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _itemsTicket.isEmpty
                    ? const Center(child: Text('Escanea o selecciona productos para el ticket...'))
                    : ListView.builder(
                        itemCount: _itemsTicket.length,
                        itemBuilder: (context, index) {
                          final item = _itemsTicket[index];
                          final double precio = item['precio'] as double;
                          final dynamic cantidad = item['cantidad'];
                          final bool esGranel = item['esGranel'] == true;
                          final double subtotal = (cantidad is num) ? precio * cantidad.toDouble() : 0.0;

                          return ListTile(
                            dense: true,
                            leading: Icon(
                              esGranel ? Icons.scale : Icons.check_circle_outline,
                              color: Colors.green,
                            ),
                            title: Text(
                              esGranel ? item['nombre'] : "${cantidad}x ${item['nombre']}",
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              esGranel 
                                ? "\$${precio.toStringAsFixed(2)} / kg" 
                                : "\$${precio.toStringAsFixed(2)} c/u",
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "\$${subtotal.toStringAsFixed(2)}",
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                  onPressed: () => _eliminarProductoTicket(index),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'TOTAL: \$${_totalVenta.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.green),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              onPressed: _itemsTicket.isEmpty ? null : _mostrarOpcionesCobro,
              child: const Text('COBRAR / FINALIZAR VENTA'),
            ),
          ],
        ),
      ),
    );
  }
}