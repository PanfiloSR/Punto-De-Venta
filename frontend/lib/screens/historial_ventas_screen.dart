import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';

// ============================================================
// MODELOS DE DATOS (Alineados exactamente a tu Schema de Mongoose)
// ============================================================

class ItemVenta {
  final String productId;
  final String name;
  final double price;
  final double quantity;
  final double total;

  ItemVenta({
    required this.productId,
    required this.name,
    required this.price,
    required this.quantity,
    required this.total,
  });

  factory ItemVenta.fromMap(Map<String, dynamic> map) {
    return ItemVenta(
      productId: map['product_id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Producto',
      price: double.tryParse(map['price']?.toString() ?? '0') ?? 0.0,
      quantity: double.tryParse(map['quantity']?.toString() ?? '1') ?? 1.0,
      total: double.tryParse(map['total']?.toString() ?? '0') ?? 0.0,
    );
  }
}

class Venta {
  final String id;
  final String userId;
  final String cliente;
  final String origen;
  final String tipoPago; // 'Efectivo', 'Transferencia'
  String estatus;        // 'Pagado', 'Fiado', 'Apartado'
  final double total;
  final DateTime fecha;
  final List<ItemVenta> items;

  Venta({
    required this.id,
    required this.userId,
    required this.cliente,
    required this.origen,
    required this.tipoPago,
    required this.estatus,
    required this.total,
    required this.fecha,
    required this.items,
  });

  bool get esPendiente => estatus == 'Fiado' || estatus == 'Apartado';

  factory Venta.fromMap(Map<String, dynamic> map) {
    final DateTime fechaParsed = map['createdAt'] != null
        ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now()
        : DateTime.now();

    final List<dynamic> itemsList = map['items'] ?? [];
    final List<ItemVenta> itemsParsed =
        itemsList.map((item) => ItemVenta.fromMap(item as Map<String, dynamic>)).toList();

    return Venta(
      id: map['_id']?.toString() ?? map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      cliente: map['cliente']?.toString() ?? 'Público General',
      origen: map['origen']?.toString() ?? ((map['order_id']!=null)?'Apartado / Fiado':'Venta directa'),
      tipoPago: map['tipoPago']?.toString() ?? 'Efectivo',
      estatus: map['estatus']?.toString() ?? 'Pagado',
      total: double.tryParse(map['total']?.toString() ?? '0') ?? 0.0,
      fecha: fechaParsed,
      items: itemsParsed,
    );
  }
}

// ============================================================
// PANTALLA PRINCIPAL DE HISTORIAL
// ============================================================

class HistorialVentasScreen extends StatefulWidget {
  const HistorialVentasScreen({super.key});

  @override
  State<HistorialVentasScreen> createState() => _HistorialVentasScreenState();
}

class _HistorialVentasScreenState extends State<HistorialVentasScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color backgroundColor = Colors.white;

  final ApiService _apiService = ApiService();

  List<Venta> _ventas = [];
  String _filtroEstatus = 'Todos'; // Opçiones: 'Todos', 'Pagado', 'Fiado', 'Apartado'
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  Future<void> _cargarHistorial() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final List<dynamic> data = await _apiService.obtenerVentas();
      setState(() {
        _ventas = data
            .map((item) => Venta.fromMap(item as Map<String, dynamic>))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al conectar con el servidor.';
      });
    }
  }

  // Cambiar estatus de "Fiado" o "Apartado" a "Pagado"
  Future<void> _registrarPago(Venta venta) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Liquidar ${venta.estatus}'),
        content: Text(
          '¿Deseas marcar la cuenta de "${venta.cliente}" por \$${venta.total.toStringAsFixed(2)} como PAGADA?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF43A047)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar Pago', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      // Actualizamos estatus en backend
      // ⚠️ IMPORTANTE: se valida el resultado real del backend.
      // Antes se ignoraba este booleano y el estatus se actualizaba
      // localmente aunque el PATCH fallara, por eso al recargar el
      // historial desde el servidor el estatus "regresaba" a su
      // valor anterior (nunca se había guardado de verdad).
      final bool actualizado =
          await _apiService.actualizarEstatusVenta(
        venta.id,
        'Pagado',
        tipoPago: venta.tipoPago,
      );

      if (!actualizado) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
      duration: const Duration(seconds: 3),
              content: Text(
                'No se pudo guardar el cambio en el servidor. Revisa tu conexión e intenta de nuevo.',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      setState(() {
        venta.estatus = 'Pagado';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('¡Venta marcada como PAGADA con éxito!'),
            backgroundColor: Color(0xFF43A047),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('Error al actualizar venta: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============================================================
  // TICKET: VER Y COMPARTIR (disponible para CUALQUIER estatus)
  // ============================================================

  final TextEditingController _whatsappController = TextEditingController();

  String _generarTextoTicket(Venta venta) {
    final String fechaFormateada = DateFormat('dd/MM/yyyy HH:mm').format(venta.fecha);

    final StringBuffer sb = StringBuffer();

    sb.writeln('=== TICKET DE VENTA ===');
    sb.writeln('Fecha: $fechaFormateada');
    sb.writeln('Cliente: ${venta.cliente}');
    sb.writeln('Tipo de venta: ${venta.origen}');
    sb.writeln('Método: ${venta.tipoPago}');
    sb.writeln('Estatus: ${venta.estatus}');
    sb.writeln('-----------------------');

    for (final item in venta.items) {
      final String cantidadTexto = item.quantity.truncateToDouble() == item.quantity
          ? item.quantity.toInt().toString()
          : item.quantity.toStringAsFixed(2);

      sb.writeln('${cantidadTexto}x ${item.name}');
      sb.writeln(
        '   \$${item.price.toStringAsFixed(2)} -> \$${item.total.toStringAsFixed(2)}',
      );
    }

    sb.writeln('-----------------------');
    sb.writeln('TOTAL: \$${venta.total.toStringAsFixed(2)}');
    sb.writeln('\n¡Gracias por su compra!');

    return sb.toString();
  }

  void _enviarTicketWhatsapp(String ticketTexto) async {
    final String telefono = _whatsappController.text.trim();

    if (telefono.length < 10) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('Ingresa un número de 10 dígitos válido.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final String mensaje = Uri.encodeComponent(ticketTexto);
    final Uri url = Uri.parse(
      'https://api.whatsapp.com/send?phone=52$telefono&text=$mensaje',
    );

    try {
      final bool abierto = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!abierto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('No se pudo abrir WhatsApp.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('Error al abrir WhatsApp: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _verTicket(Venta venta) {
    _whatsappController.clear();
    final String ticketTexto = _generarTextoTicket(venta);

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: backgroundColor,
          surfaceTintColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: buttonColor),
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
                  decoration: InputDecoration(
                    labelText: 'Teléfono WhatsApp',
                    hintText: '7711234567',
                    prefixIcon: const Icon(Icons.send_to_mobile_outlined),
                    filled: true,
                    fillColor: containerColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.share_rounded, color: Colors.green),
              tooltip: 'Enviar por WhatsApp',
              onPressed: () => _enviarTicketWhatsapp(ticketTexto),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: buttonColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _whatsappController.dispose();
    super.dispose();
  }

  // Obtener la lista filtrada por el estatus seleccionado
  List<Venta> get _ventasFiltradas {
    if (_filtroEstatus == 'Todos') return _ventas;
    return _ventas.where((v) => v.estatus == _filtroEstatus).toList();
  }

  void _mostrarDetalleVenta(Venta venta) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => _DetalleVentaModal(
        venta: venta,
        onPagar: () {
          Navigator.pop(context);
          _registrarPago(venta);
        },
        onVerTicket: () {
          Navigator.pop(context);
          _verTicket(venta);
        },
      ),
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
          'Historial de Ventas',
          style: TextStyle(
            color: headingColor,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
            onPressed: _cargarHistorial,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // 4 FILTROS (TODOS, PAGADO, FIADO, APARTADO)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: containerColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['Todos', 'Pagado', 'Fiado', 'Apartado'].map((estatus) {
                  final isSelected = _filtroEstatus == estatus;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        estatus,
                        style: TextStyle(
                          color: isSelected ? Colors.white : headingColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: buttonColor,
                      backgroundColor: Colors.white,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _filtroEstatus = estatus;
                          });
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // LISTADO DE VENTAS
          Expanded(child: _buildBodyContent()),
        ],
      ),
    );
  }

  Widget _buildBodyContent() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: _cargarHistorial,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    if (_ventasFiltradas.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.receipt_long_outlined, color: buttonColor, size: 58),
              const SizedBox(height: 14),
              Text(
                'No hay ventas con estatus "$_filtroEstatus".',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: headingColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _cargarHistorial,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 30),
        itemCount: _ventasFiltradas.length,
        separatorBuilder: (_, __) => const SizedBox(height: 11),
        itemBuilder: (context, index) {
          final venta = _ventasFiltradas[index];
          return _VentaCardItem(
            venta: venta,
            onTap: () => _mostrarDetalleVenta(venta),
            onPagarDirecto: venta.esPendiente ? () => _registrarPago(venta) : null,
            onVerTicket: () => _verTicket(venta),
          );
        },
      ),
    );
  }
}

// ============================================================
// COMPONENTES AUXILIARES
// ============================================================

class _VentaCardItem extends StatelessWidget {
  final Venta venta;
  final VoidCallback onTap;
  final VoidCallback? onPagarDirecto;
  final VoidCallback onVerTicket;

  const _VentaCardItem({
    required this.venta,
    required this.onTap,
    required this.onVerTicket,
    this.onPagarDirecto,
  });

  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);

  Color _obtenerColorEstatus(String estatus) {
    switch (estatus) {
      case 'Pagado':
        return const Color(0xFF43A047);
      case 'Fiado':
        return Colors.orange;
      case 'Apartado':
        return Colors.deepPurple;
      default:
        return headingColor;
    }
  }

  IconData _obtenerIconoEstatus(String estatus) {
    switch (estatus) {
      case 'Pagado':
        return Icons.check_circle_outline;
      case 'Fiado':
        return Icons.assignment_late_outlined;
      case 'Apartado':
        return Icons.bookmark_border;
      default:
        return Icons.receipt;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String fechaTexto = DateFormat('dd/MM/yyyy HH:mm').format(venta.fecha);
    final Color colorEstatus = _obtenerColorEstatus(venta.estatus);

    return Material(
      color: containerColor,
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        borderRadius: BorderRadius.circular(21),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _obtenerIconoEstatus(venta.estatus),
                  color: colorEstatus,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      venta.cliente,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      fechaTexto,
                      style: const TextStyle(color: subtitleColor, fontSize: 12),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          venta.estatus,
                          style: TextStyle(
                            color: colorEstatus,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          ' • ${venta.tipoPago}',
                          style: const TextStyle(
                            color: subtitleColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '\$${venta.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: headingColor,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Botón de ticket: disponible para CUALQUIER estatus
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onVerTicket,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.receipt_long_outlined,
                            color: buttonColor,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (venta.esPendiente && onPagarDirecto != null)
                        InkWell(
                          onTap: onPagarDirecto,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF43A047),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Pagar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                      else
                        const Icon(Icons.chevron_right_rounded, color: subtitleColor),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetalleVentaModal extends StatelessWidget {
  final Venta venta;
  final VoidCallback onPagar;
  final VoidCallback onVerTicket;

  const _DetalleVentaModal({
    required this.venta,
    required this.onPagar,
    required this.onVerTicket,
  });

  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);

  Color _obtenerColorEstatus(String estatus) {
    switch (estatus) {
      case 'Pagado':
        return const Color(0xFF43A047);
      case 'Fiado':
        return Colors.orange;
      case 'Apartado':
        return Colors.deepPurple;
      default:
        return headingColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String fechaFormateada = DateFormat('dd/MM/yyyy HH:mm').format(venta.fecha);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          12,
          22,
          22 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 45,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D8E3),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Detalle de Venta',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _obtenerColorEstatus(venta.estatus),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    venta.estatus,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildInfoRow(Icons.calendar_today_outlined, 'Fecha', fechaFormateada),
            const SizedBox(height: 10),
            _buildInfoRow(Icons.person_outline_rounded, 'Cliente', venta.cliente),
            const SizedBox(height: 10),
            _buildInfoRow(Icons.payment_outlined, 'Método de Pago', venta.tipoPago),
            const SizedBox(height: 24),
            const Text(
              'Productos',
              style: TextStyle(
                color: headingColor,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            if (venta.items.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text(
                  'Sin detalle de productos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: subtitleColor),
                ),
              )
            else
              ...venta.items.map((item) => _buildItemCard(item)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
              decoration: BoxDecoration(
                color: headingColor,
                borderRadius: BorderRadius.circular(20),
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
                    '\$${venta.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),

            // BOTÓN VER/COMPARTIR TICKET (disponible para CUALQUIER estatus)
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: headingColor,
                  side: const BorderSide(color: buttonColor, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: onVerTicket,
                icon: const Icon(Icons.receipt_long_outlined, color: buttonColor),
                label: const Text(
                  'VER Y COMPARTIR TICKET',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ),

            // BOTÓN DE PAGO (SOLO SI ES FIADO O APARTADO)
            if (venta.esPendiente) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF43A047),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: onPagar,
                  icon: const Icon(Icons.check_circle_outline, color: Colors.white),
                  label: Text(
                    'MARCAR ${venta.estatus.toUpperCase()} COMO PAGADO',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: buttonColor, size: 21),
          const SizedBox(width: 11),
          Text(
            '$label: ',
            style: const TextStyle(
              color: headingColor,
              fontWeight: FontWeight.w800,
            ),
          ),
          Expanded(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: subtitleColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(ItemVenta item) {
    final String cantidadTexto = item.quantity.truncateToDouble() == item.quantity
        ? item.quantity.toInt().toString()
        : item.quantity.toStringAsFixed(2);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(18),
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
            child: const Icon(
              Icons.inventory_2_outlined,
              color: buttonColor,
              size: 23,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$cantidadTexto x ${item.name}',
                  style: const TextStyle(
                    color: headingColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '\$${item.price.toStringAsFixed(2)} c/u',
                  style: const TextStyle(
                    color: subtitleColor,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '\$${item.total.toStringAsFixed(2)}',
            style: const TextStyle(
              color: headingColor,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}