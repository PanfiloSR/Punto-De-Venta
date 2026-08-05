import 'package:flutter/material.dart';

import '../services/mock_db_service.dart';

class HistorialVentasScreen extends StatefulWidget {
  const HistorialVentasScreen({super.key});

  @override
  State<HistorialVentasScreen> createState() {
    return _HistorialVentasScreenState();
  }
}

class _HistorialVentasScreenState extends State<HistorialVentasScreen> {
  // ============================================================
  // COLORES DEL DISEÑO
  // ============================================================

  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color backgroundColor = Colors.white;

  // ============================================================
  // FUNCIONALIDAD ACTUAL
  // ============================================================

  List<Map<String, dynamic>> _ventas = [];

  String _filtroTipo = 'Todos';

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

    return _ventas.where((Map<String, dynamic> venta) {
      return venta['tipoPago'] == _filtroTipo;
    }).toList();
  }

  // ============================================================
  // DETALLE DE LA VENTA
  // ============================================================

  void _mostrarDetalleVenta(
    Map<String, dynamic> venta,
  ) {
    final DateTime fecha = venta['fecha'] is DateTime
        ? venta['fecha'] as DateTime
        : DateTime.tryParse(
              venta['fecha']?.toString() ?? '',
            ) ??
            DateTime.now();

    final String fechaFormateada = '${fecha.day.toString().padLeft(2, '0')}/'
        '${fecha.month.toString().padLeft(2, '0')}/'
        '${fecha.year} '
        '${fecha.hour.toString().padLeft(2, '0')}:'
        '${fecha.minute.toString().padLeft(2, '0')}';

    final List<dynamic> items = venta['items'] ?? [];

    final double totalVenta = double.tryParse(
          venta['total']?.toString() ?? '0',
        ) ??
        0.0;

    final bool esFiado = venta['tipoPago'] == 'Fiado';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(28),
        ),
      ),
      builder: (BuildContext context) {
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
                const SizedBox(
                  height: 22,
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Detalle de venta',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: esFiado
                            ? const Color(0xFFFFA726)
                            : const Color(0xFF43A047),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        venta['tipoPago']?.toString() ?? 'Efectivo',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(
                  height: 20,
                ),
                _buildInformationRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Fecha',
                  value: fechaFormateada,
                ),
                const SizedBox(
                  height: 10,
                ),
                _buildInformationRow(
                  icon: Icons.person_outline_rounded,
                  label: 'Cliente',
                  value: venta['cliente']?.toString() ?? 'Público General',
                ),
                const SizedBox(
                  height: 24,
                ),
                const Text(
                  'Productos',
                  style: TextStyle(
                    color: headingColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(
                  height: 12,
                ),
                if (items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: containerColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      'No hay productos registrados en esta venta.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: subtitleColor,
                      ),
                    ),
                  )
                else
                  ...items.map<Widget>(
                    (dynamic item) {
                      final double precio = double.tryParse(
                            item['precio']?.toString() ?? '0',
                          ) ??
                          0.0;

                      final int cantidad = int.tryParse(
                            item['cantidad']?.toString() ?? '1',
                          ) ??
                          1;

                      final double subtotal = precio * cantidad;

                      return Container(
                        margin: const EdgeInsets.only(
                          bottom: 10,
                        ),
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
                                borderRadius: BorderRadius.circular(
                                  13,
                                ),
                              ),
                              child: const Icon(
                                Icons.inventory_2_outlined,
                                color: buttonColor,
                                size: 23,
                              ),
                            ),
                            const SizedBox(
                              width: 13,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$cantidad x '
                                    '${item['nombre'] ?? 'Producto'}',
                                    style: const TextStyle(
                                      color: headingColor,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(
                                    height: 3,
                                  ),
                                  Text(
                                    '\$${precio.toStringAsFixed(2)} c/u',
                                    style: const TextStyle(
                                      color: subtitleColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '\$${subtotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: headingColor,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(
                  height: 10,
                ),
                Container(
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
                          'TOTAL',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '\$${totalVenta.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInformationRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: buttonColor,
            size: 21,
          ),
          const SizedBox(
            width: 11,
          ),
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

  // ============================================================
  // PANTALLA
  // ============================================================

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
            icon: const Icon(
              Icons.refresh_rounded,
            ),
            tooltip: 'Actualizar historial',
            onPressed: _cargarHistorial,
          ),
          const SizedBox(
            width: 8,
          ),
        ],
      ),
      body: Column(
        children: [
          // ====================================================
          // FILTROS
          // ====================================================

          Container(
            margin: const EdgeInsets.fromLTRB(
              20,
              10,
              20,
              14,
            ),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: containerColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filtrar por tipo de pago',
                  style: TextStyle(
                    color: headingColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(
                  height: 12,
                ),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'Todos',
                        label: Text('Todos'),
                      ),
                      ButtonSegment<String>(
                        value: 'Efectivo',
                        label: Text('Efectivo'),
                      ),
                      ButtonSegment<String>(
                        value: 'Fiado',
                        label: Text('Fiado'),
                      ),
                    ],
                    selected: <String>{
                      _filtroTipo,
                    },
                    style: ButtonStyle(
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (Set<WidgetState> states) {
                          if (states.contains(
                            WidgetState.selected,
                          )) {
                            return Colors.white;
                          }

                          return headingColor;
                        },
                      ),
                      backgroundColor: WidgetStateProperty.resolveWith(
                        (Set<WidgetState> states) {
                          if (states.contains(
                            WidgetState.selected,
                          )) {
                            return buttonColor;
                          }

                          return Colors.white;
                        },
                      ),
                      side: WidgetStateProperty.all(
                        const BorderSide(
                          color: buttonColor,
                        ),
                      ),
                    ),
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

          // ====================================================
          // LISTA DE VENTAS
          // ====================================================

          Expanded(
            child: _ventasFiltradas.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            color: buttonColor,
                            size: 58,
                          ),
                          SizedBox(
                            height: 14,
                          ),
                          Text(
                            'No hay ventas registradas.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: headingColor,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      2,
                      20,
                      30,
                    ),
                    itemCount: _ventasFiltradas.length,
                    separatorBuilder: (
                      BuildContext context,
                      int index,
                    ) {
                      return const SizedBox(
                        height: 11,
                      );
                    },
                    itemBuilder: (
                      BuildContext context,
                      int index,
                    ) {
                      final Map<String, dynamic> venta =
                          _ventasFiltradas[index];

                      final DateTime fecha = venta['fecha'] is DateTime
                          ? venta['fecha'] as DateTime
                          : DateTime.tryParse(
                                venta['fecha']?.toString() ?? '',
                              ) ??
                              DateTime.now();

                      final bool esFiado = venta['tipoPago'] == 'Fiado';

                      final double total = double.tryParse(
                            venta['total']?.toString() ?? '0',
                          ) ??
                          0.0;

                      final String fechaTexto =
                          '${fecha.day.toString().padLeft(2, '0')}/'
                          '${fecha.month.toString().padLeft(2, '0')}/'
                          '${fecha.year} '
                          '${fecha.hour.toString().padLeft(2, '0')}:'
                          '${fecha.minute.toString().padLeft(2, '0')}';

                      return Material(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(21),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            21,
                          ),
                          onTap: () {
                            _mostrarDetalleVenta(
                              venta,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(
                              17,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(
                                      15,
                                    ),
                                  ),
                                  child: Icon(
                                    esFiado
                                        ? Icons.assignment_late_outlined
                                        : Icons.payments_outlined,
                                    color: esFiado
                                        ? Colors.orange
                                        : const Color(
                                            0xFF43A047,
                                          ),
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(
                                  width: 14,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        venta['cliente']?.toString() ??
                                            'Cliente',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: headingColor,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(
                                        height: 4,
                                      ),
                                      Text(
                                        fechaTexto,
                                        style: const TextStyle(
                                          color: subtitleColor,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(
                                        height: 3,
                                      ),
                                      Text(
                                        venta['tipoPago']?.toString() ??
                                            'Efectivo',
                                        style: TextStyle(
                                          color: esFiado
                                              ? Colors.orange
                                              : const Color(
                                                  0xFF43A047,
                                                ),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  width: 10,
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '\$${total.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        color: headingColor,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(
                                      height: 5,
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: subtitleColor,
                                    ),
                                  ],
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
  }
}
