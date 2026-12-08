import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../utils/producto_identidad.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/cliente_service.dart';
import '../services/caja_pendiente.dart';
import '../services/scanner_screen.dart';

class VentasScreen extends StatefulWidget {
  const VentasScreen({super.key, this.codigoInicial});
  final String? codigoInicial;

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
  final ClienteService _clienteService = ClienteService();
  final TextEditingController _busquedaProductos = TextEditingController();
  final TextEditingController _busquedaEnCaja = TextEditingController();

  final TextEditingController _manualCodeController = TextEditingController();
  final TextEditingController _montoRecibidoController = TextEditingController();
  final TextEditingController _clienteFiadoController = TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();

  final List<Map<String, dynamic>> _itemsTicket = [];
  double _totalVenta = 0.0;

  List<Map<String, dynamic>> _productos = [];
  bool _cargandoProductos = true;
  bool _procesandoVenta = false;
  bool _cajaRestaurada = false;
  bool get _androidNativo => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  String? _idVentaPendiente;
  String? _firmaVentaPendiente;

  String _opcionPagoSeleccionada = 'Efectivo';

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  @override
  void dispose() {
    _manualCodeController.dispose();
    _busquedaProductos.dispose();
    _busquedaEnCaja.dispose();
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
    if (!mounted) return;
    setState(() => _cargandoProductos = true);
    // La caja requiere inventario autorizado y existencias actuales.
    final productos = await _apiService.obtenerProductos(soloEnLinea: true);
    if (!mounted) return;
    setState(() {
      _productos = List<Map<String, dynamic>>.from(productos);
      _cargandoProductos = false;
    });
    if (_apiService.ultimoError != null && _productos.isEmpty) {
      _mostrarSnackBar(_apiService.ultimoError!, color: Colors.orange);
      return; // Conservar el borrador hasta recuperar conexión.
    }
    if (_cajaRestaurada) return; // Recargar nunca duplica el carrito.
    await CajaPendiente.restaurar();
    if (!mounted) return;
    _cajaRestaurada = true;
    final seleccionados = CajaPendiente.snapshot();
    final codigo = widget.codigoInicial?.trim() ?? '';
    if (codigo.isNotEmpty) {
      final encontrado = _obtenerProductoPorCodigo(codigo);
      final id = encontrado == null ? null : productoId(encontrado);
      if (id != null) seleccionados[id] = (seleccionados[id] ?? 0) + 1;
    }
    var descartados = false;
    setState(() {
      _itemsTicket.clear();
      for (final entrada in seleccionados.entries) {
        final producto = _productos.where((p) => productoId(p) == entrada.key).firstOrNull;
        if (producto == null) { descartados = true; continue; }
        final granel = producto['is_fractional'] == true || producto['esGranel'] == true;
        final libres = _parsearNumero(producto['stock']) - _parsearNumero(producto['reserved_stock']);
        final cantidad = granel ? entrada.value : entrada.value.floor();
        if (cantidad <= 0 || cantidad > libres) { descartados = true; continue; }
        _itemsTicket.add({
          'id': entrada.key, 'nombre': producto['name'] ?? 'Producto',
          'precio': _parsearNumero(producto['sale_price'] ?? producto['precio'] ?? producto['price']),
          'cantidad': cantidad, 'esGranel': granel, 'code': producto['bar_code'] ?? '',
        });
      }
    });
    _recalcularTotal();
    if (descartados) _mostrarSnackBar('Se descartaron artículos sin identidad válida o sin existencias. Revisa tu cuenta.', color: Colors.orange);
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
    CajaPendiente.reemplazarDesdeTicket(_itemsTicket);
  }

  void _agregarProductoPorCodigo(String codigo) {
    final texto = codigo.trim();
    if (texto.isEmpty) return;
    final producto = _obtenerProductoPorCodigo(texto);
    if (producto == null) {
      _mostrarSnackBar('No existe un producto con código $texto', color: Colors.orange);
      return;
    }
    _agregarProducto(producto);
    _manualCodeController.clear();
  }

  void _agregarProducto(Map<String, dynamic> producto, {bool notificar = true}) {
    final id = productoId(producto);
    if (id == null) {
      if (notificar) _mostrarSnackBar('Producto sin identificador válido. Recarga el inventario.', color: Colors.orange);
      return;
    }
    final granel = producto['is_fractional'] == true || producto['esGranel'] == true;
    if (granel) {
      _mostrarDialogoIngresarPeso(producto);
      return;
    }
    final precio = _parsearNumero(producto['sale_price'] ?? producto['precio'] ?? producto['price']);
    final stock = _parsearNumero(producto['stock']) - _parsearNumero(producto['reserved_stock']);
    final idx = _itemsTicket.indexWhere((x) => x['id'] == id);
    final actual = idx < 0 ? 0.0 : ( _itemsTicket[idx]['cantidad'] as num).toDouble();
    if (stock < actual + 1) {
      if (notificar) _mostrarSnackBar('Existencias disponibles insuficientes.', color: Colors.orange);
      return;
    }
    setState(() {
      if (idx >= 0) {
        _itemsTicket[idx]['cantidad'] = (actual + 1).toInt();
      } else {
        _itemsTicket.add({
          'id': id, 'nombre': producto['name'] ?? 'Producto',
          'precio': precio, 'cantidad': 1, 'esGranel': false,
          'code': producto['bar_code'] ?? '',
        });
      }
    });
    _recalcularTotal();
    if (notificar) _mostrarSnackBar('Producto añadido al ticket.', color: Colors.green);
  }

  void _abrirCatalogoProductos() {
    if (_cargandoProductos || _productos.isEmpty) {
      _mostrarSnackBar('No hay productos cargados todavía.', color: Colors.orange);
      return;
    }
    _busquedaProductos.clear();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, actualizarPanel) {
          final q = _busquedaProductos.text.trim().toLowerCase();
          final filtrados = _productos.where((p) {
            return q.isEmpty || ['name','brand','bar_code'].any((k) =>
              '${p[k] ?? ''}'.toLowerCase().contains(q));
          }).toList();
          return SafeArea(child:SingleChildScrollView(child:Padding(
            padding: EdgeInsets.only(left:16,right:16,top:16,bottom:MediaQuery.viewInsetsOf(sheetContext).bottom+16),
            child: SizedBox(height:(MediaQuery.sizeOf(sheetContext).height - MediaQuery.viewInsetsOf(sheetContext).bottom - 88).clamp(280.0,680.0).toDouble(),
              child:Column(children:[
                Row(children:[
                  const Expanded(child: Text('Agregar productos',style:TextStyle(color:headingColor,fontSize:20,fontWeight:FontWeight.bold))),
                  TextButton.icon(onPressed:()=>Navigator.pop(sheetContext),icon:const Icon(Icons.check),label:const Text('Listo')),
                ]),
                const SizedBox(height:8),
                TextField(controller:_busquedaProductos,autofocus:true,
                  textInputAction:TextInputAction.search,
                  onChanged:(_)=>actualizarPanel((){}),
                  decoration:InputDecoration(hintText:'Buscar nombre, marca o código',prefixIcon:const Icon(Icons.search),
                    suffixIcon:IconButton(onPressed:(){_busquedaProductos.clear();actualizarPanel((){});},icon:const Icon(Icons.close)),
                    filled:true,fillColor:containerColor,border:const OutlineInputBorder())),
                const SizedBox(height:10),
                Expanded(child:ListView.builder(itemCount:filtrados.length,itemBuilder:(_,i){
                  final p = filtrados[i];
                  final disponibles = _parsearNumero(p['stock']) - _parsearNumero(p['reserved_stock']);
                  final precio = _parsearNumero(p['sale_price']);
                  return Card(color:containerColor,child:ListTile(
                    title:Text('${p['name']}'),
                    subtitle:Text('\$${precio.toStringAsFixed(2)} · Disponible: $disponibles'),
                    trailing:IconButton(icon:const Icon(Icons.add_circle,color:buttonColor),
                      onPressed:disponibles<=0?null:(){
                        _agregarProducto(p);
                        actualizarPanel((){}); // NO cerrar selector, permite seguir añadiendo
                      }),
                    onTap:disponibles<=0?null:(){_agregarProducto(p);actualizarPanel((){});},
                  ));
                })),
                const SizedBox(height:7),Text('Productos en la cuenta: ${_itemsTicket.length} · Total: \$${_totalVenta.toStringAsFixed(2)}',
                  style:const TextStyle(fontWeight:FontWeight.bold,color:headingColor)),
              ])),
          )));
        },
      ),
    );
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

      final id = productoId(producto);
      if (id == null) return;
      final libres = _parsearNumero(producto['stock']) - _parsearNumero(producto['reserved_stock']);
      final enCuenta = _itemsTicket.where((x) => x['id'] == id).fold<double>(0, (suma, x) => suma + _parsearNumero(x['cantidad']));
      if (enCuenta + pesoResultado > libres) {
        _mostrarSnackBar('Existencias disponibles insuficientes.', color: Colors.orange);
        return;
      }
      setState(() {
        _itemsTicket.add({
          'id': id,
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

  // Modifica unidades de un articulo del ticket, nunca el stock de la base.
  // El servidor vuelve a validar existencias al finalizar la venta.
  void _cambiarCantidadTicket(int index, int cantidadNueva) {
    if (index < 0 || index >= _itemsTicket.length) return;
    final item = _itemsTicket[index];
    if (item['esGranel'] == true) return;
    if (cantidadNueva < 1) {
      _eliminarProductoTicket(index);
      return;
    }
    // Reducir una cantidad no requiere otra consulta de inventario.
    if (cantidadNueva <= _parsearNumero(item['cantidad'])) {
      setState(() => item['cantidad'] = cantidadNueva);
      _recalcularTotal();
      return;
    }
    final producto = _productos.where((p) => productoId(p) == item['id']).firstOrNull;
    if (producto == null) {
      _mostrarSnackBar('No se pudo verificar el inventario. Recarga productos.',
          color: Colors.orange);
      return;
    }
    final stock = _parsearNumero(producto['stock']) - _parsearNumero(producto['reserved_stock']);
    if (cantidadNueva > stock) {
      _mostrarSnackBar('Solo hay ${stock.toInt()} unidades disponibles.',
          color: Colors.orange);
      return;
    }
    setState(() => item['cantidad'] = cantidadNueva);
    _recalcularTotal();
  }

  Future<void> _editarCantidadTicket(int index) async {
    if (index < 0 || index >= _itemsTicket.length) return;
    final item = _itemsTicket[index];
    if (item['esGranel'] == true) return;
    String cantidadTexto = '${item['cantidad']}';
    final nuevaCantidad = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cantidad de unidades'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item['nombre'].toString()),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: cantidadTexto,
              onChanged: (value) => cantidadTexto = value,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Unidades',
                border: OutlineInputBorder(),
              ),
              onFieldSubmitted: (value) {
                final n = int.tryParse(value);
                if (n != null && n > 0) Navigator.pop(dialogContext, n);
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(cantidadTexto);
              if (n == null || n < 1) return;
              Navigator.pop(dialogContext, n);
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    if (!mounted || nuevaCantidad == null) return;
    _cambiarCantidadTicket(index, nuevaCantidad);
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
        duration: const Duration(seconds: 3),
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
                    initialValue: _opcionPagoSeleccionada,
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
                    const Text('En el siguiente paso asignarás una cuenta registrada o escribirás un nombre.'),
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

  Future<void> _guardarSolicitudDesdeCaja(String tipo, String nombreInicial) async {
    if (_itemsTicket.isEmpty) return;
    List<Map<String,dynamic>> clientes = [];
    try { clientes=await _clienteService.clientesPersonal(); }
    catch (_) { /* Los clientes presenciales siguen disponibles. */ }
    if (!mounted) return;
    String seleccion='nombre';
    String nombre=nombreInicial;
    String correo='';
    final aceptar=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,actualizar)=>AlertDialog(
      title:Text('Registrar $tipo pendiente'),
      content:SizedBox(width:440,child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(initialValue:seleccion,decoration:const InputDecoration(labelText:'Asignar a',border:OutlineInputBorder()),
          items:const [DropdownMenuItem(value:'nombre',child:Text('Nombre del cliente')),DropdownMenuItem(value:'cuenta',child:Text('Cuenta registrada'))],
          onChanged:(v){if(v!=null)actualizar(()=>seleccion=v);}),
        const SizedBox(height:12),
        if(seleccion=='nombre')TextFormField(initialValue:nombre,onChanged:(v)=>nombre=v,
          decoration:const InputDecoration(labelText:'Nombre',border:OutlineInputBorder()))
        else DropdownButtonFormField<String>(isExpanded:true,decoration:const InputDecoration(labelText:'Cuenta Cliente',border:OutlineInputBorder()),
          items:clientes.map((c)=>DropdownMenuItem<String>(value:'${c['email']}',child:Text('${c['name']} · ${c['email']}',overflow:TextOverflow.ellipsis))).toList(),
          onChanged:(v){if(v!=null)correo=v;}),
        const SizedBox(height:12),
        Text('Total: \$${_totalVenta.toStringAsFixed(2)}'),
        const Text('Se guardará como solicitud. NO se registrará venta ni se generará ticket.'),
      ])),actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Volver')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Guardar solicitud')),
      ])));
    if(aceptar!=true)return;
    if(seleccion=='nombre'&&nombre.trim().length<2){_mostrarSnackBar('Escribe un nombre válido.',color:Colors.orange);return;}
    if(seleccion=='cuenta'&&correo.isEmpty){_mostrarSnackBar('Selecciona una cuenta.',color:Colors.orange);return;}
    setState(()=>_procesandoVenta=true);
    try {
      await _clienteService.crearSolicitudPersonalItems(
        email:seleccion=='cuenta'?correo:'',nombre:seleccion=='nombre'?nombre.trim():'',tipo:tipo,
        items:_itemsTicket.map((x)=>{'product_id':x['id'],'quantity':x['cantidad']}).toList(),
      );
      if(!mounted)return;
      setState((){_itemsTicket.clear();_totalVenta=0;});
      CajaPendiente.limpiar();
      _mostrarSnackBar('$tipo guardado correctamente. Aparece en Solicitudes / $tipo.',color:Colors.green);
    }catch(e){_mostrarSnackBar('No se pudo guardar la solicitud: $e',color:Colors.red);}
    finally{if(mounted)setState(()=>_procesandoVenta=false);}
  }

  Future<void> _procesarVenta({
    required String tipoPago,
    required String estatus,
    required double cambio,
    required String cliente,
  }) async {
    if (!mounted || _procesandoVenta) return;
    final DateTime ahora = DateTime.now();
    if (estatus == 'Fiado' || estatus == 'Apartado') {
      await _guardarSolicitudDesdeCaja(estatus, cliente);
      return;
    }

    setState(() {
      _procesandoVenta = true;
    });

    Map<String, dynamic>? ubicacion;
    if (_androidNativo) {
      _mostrarSnackBar('Verificando ubicación de la tienda...');
      final resultado = await LocationService.verifyStoreLocation();
      if (!mounted) return;
      if (!resultado.isInside || resultado.evidence == null) {
        setState(() => _procesandoVenta = false);
        _mostrarSnackBar(resultado.message, color: Colors.red);
        return;
      }
      ubicacion = resultado.evidence;
    }

    final Map<String, dynamic> datosVenta = {
      if (ubicacion != null) 'ubicacion': ubicacion,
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

    final firma = jsonEncode({
      'cliente': cliente, 'tipoPago': tipoPago, 'estatus': estatus,
      'items': datosVenta['items'],
    });
    if (_firmaVentaPendiente != firma) {
      _firmaVentaPendiente = firma;
      _idVentaPendiente = 'venta_${DateTime.now().microsecondsSinceEpoch}_${_itemsTicket.length}';
    }
    datosVenta['request_id'] = _idVentaPendiente;

    final bool ventaRegistrada = await _apiService.crearVenta(datosVenta);
    if (!ventaRegistrada) {
      if (!mounted) return;
      setState(() => _procesandoVenta = false);
      _mostrarSnackBar(
        _apiService.ultimoError ?? 'No se confirmó la venta. Puedes reintentar.',
        color: Colors.red,
      );
      return;
    }
    _firmaVentaPendiente = null;
    _idVentaPendiente = null;
    CajaPendiente.limpiar();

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
          scrollable: true,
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
              Flexible(child: Text(
                'Ticket de venta',
                style: TextStyle(
                  color: headingColor,
                  fontWeight: FontWeight.w900,
                ),
              )),
            ],
          ),
          content: Column(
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
      if (mounted) {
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
            color: color.withValues(alpha: 0.12),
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

  Widget _botonCantidad({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: 36,
      height: 36,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          icon: Icon(icon, color: headingColor, size: 23),
        ),
      ),
    );
  }

  Widget _cajaAdaptable(Widget contenido) {
    if (!_androidNativo) return contenido;
    return LayoutBuilder(builder: (context, restricciones) {
      final altura = restricciones.maxHeight < 620 ? 620.0 : restricciones.maxHeight;
      return SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: SizedBox(height: altura, child: contenido),
      );
    });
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
            onPressed: (_cargandoProductos || _procesandoVenta) ? null : _cargarProductos,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1150),child:Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: _cajaAdaptable(Column(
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
                  label: 'Buscar por código de barras',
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
              const SizedBox(height: 8),
              TextField(
                controller:_busquedaEnCaja,
                textInputAction:TextInputAction.search,
                onChanged:(_)=>setState((){}),
                decoration:InputDecoration(
                  hintText:'Buscar productos por nombre, marca o código',
                  prefixIcon:const Icon(Icons.search),
                  suffixIcon:IconButton(icon:const Icon(Icons.list_alt),
                    tooltip:'Abrir lista de productos',onPressed:_abrirCatalogoProductos),
                  filled:true,fillColor:containerColor,border:const OutlineInputBorder(),
                ),
              ),
              if (_busquedaEnCaja.text.trim().isNotEmpty) ...[
                const SizedBox(height:6),
                SizedBox(height:115,child:ListView(children:_productos.where((p){
                  final q=_busquedaEnCaja.text.trim().toLowerCase();
                  return ['name','brand','bar_code'].any((k)=>'${p[k]??''}'.toLowerCase().contains(q));
                }).take(4).map((p)=>ListTile(dense:true,
                  title:Text('${p['name']}'),
                  subtitle:Text('\$${_parsearNumero(p['sale_price']).toStringAsFixed(2)}'),
                  trailing:IconButton(tooltip:'Añadir al ticket',icon:const Icon(Icons.add_circle,color:buttonColor),onPressed:(){
                    _agregarProducto(p);
                    _busquedaEnCaja.clear();
                    setState((){});
                  }),
                  onTap:(){_agregarProducto(p);_busquedaEnCaja.clear();setState((){});},
                )).toList())),
              ],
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
                      '${_itemsTicket.length} tipos de producto',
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
                          child: SingleChildScrollView(child: Padding(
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
                          )),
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
                                        if (!esGranel) ...[
                                          const SizedBox(height: 9),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _botonCantidad(
                                                icon: Icons.remove,
                                                tooltip: 'Quitar una unidad',
                                                onPressed: () => _cambiarCantidadTicket(
                                                  index, (cantidad as num).toInt() - 1),
                                              ),
                                              InkWell(
                                                borderRadius: BorderRadius.circular(8),
                                                onTap: () => _editarCantidadTicket(index),
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 12, vertical: 7),
                                                  child: Text(
                                                    '$cantidad',
                                                    style: const TextStyle(
                                                      color: headingColor,
                                                      fontSize: 17,
                                                      fontWeight: FontWeight.w900,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              _botonCantidad(
                                                icon: Icons.add,
                                                tooltip: 'Agregar una unidad',
                                                onPressed: () => _cambiarCantidadTicket(
                                                  index, (cantidad as num).toInt() + 1),
                                              ),
                                            ],
                                          ),
                                        ],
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
                    disabledBackgroundColor: buttonColor.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: (_itemsTicket.isEmpty || _procesandoVenta || _cargandoProductos || _productos.isEmpty)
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
          )),
        ))),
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