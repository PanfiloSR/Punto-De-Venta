import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class ReportesScreen extends StatefulWidget {
  const ReportesScreen({super.key});

  @override
  State<ReportesScreen> createState() => _ReportesScreenState();
}

class _ReportesScreenState extends State<ReportesScreen> {
  static const azul = Color(0xFF0B2E6B);
  static const azulClaro = Color(0xFFEAF1FB);
  static const acento = Color(0xFF1DA1F2);
  static const borde = Color(0xFFD7E2F1);
  static const fondo = Color(0xFFF6F9FC);

  final Dio dio = Dio();
  final currency = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
  final dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  DateTime dia = DateTime.now();
  String periodo = 'dia';
  bool cargando = false;
  Map<String, dynamic>? datos;
  String? error;

  static String get _base {
    const definida = String.fromEnvironment('API_BASE_URL');
    if (definida.isNotEmpty) return definida.replaceAll(RegExp(r'/+$'), '');
    return kIsWeb ? 'http://localhost:3000' : 'https://puntodeventabackend.onrender.com';
  }

  String get _fecha =>
      '${dia.year.toString().padLeft(4, '0')}-${dia.month.toString().padLeft(2, '0')}-${dia.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<Options> _autorizacion({bool bytes = false}) async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) {
      throw Exception('Inicia sesión para consultar reportes.');
    }
    return Options(
      headers: {'Authorization': 'Bearer $token'},
      responseType: bytes ? ResponseType.bytes : ResponseType.json,
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 40),
    );
  }

  Future<void> _cargar() async {
    if (mounted) {
      setState(() {
        cargando = true;
        error = null;
      });
    }
    try {
      final r = await dio.get(
        '$_base/api/reportes',
        queryParameters: {'periodo': periodo, 'fecha': _fecha},
        options: await _autorizacion(),
      );
      if (mounted) {
        setState(() => datos = Map<String, dynamic>.from(r.data as Map));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  Future<void> _excel() async {
    try {
      final r = await dio.get<List<int>>(
        '$_base/api/reportes/excel',
        queryParameters: {'periodo': periodo, 'fecha': _fecha},
        options: await _autorizacion(bytes: true),
      );
      final bytes = Uint8List.fromList(r.data ?? []);
      if (bytes.isEmpty) throw Exception('El archivo está vacío.');
      final nombre = 'ventas_${periodo}_$_fecha.xlsx';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Guardar reporte de ventas',
        fileName: nombre,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        bytes: bytes,
      );
      if (!mounted) return;
      final mensaje = kIsWeb
          ? 'Excel generado; verifica la carpeta de descargas.'
          : path == null
              ? 'Exportación cancelada por el usuario.'
              : 'Excel generado correctamente.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo descargar Excel: $e')),
        );
      }
    }
  }

  List<Map<String, dynamic>> _lista(String key) {
    final source = (datos?[key] as List?) ?? const [];
    return source.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  List<Map<String, dynamic>> get _seriesTiempo => _lista('series_tiempo');
  List<Map<String, dynamic>> get _metodos => _lista('metodos_pago');
  List<Map<String, dynamic>> get _tipos => _lista('tipos_venta');
  List<Map<String, dynamic>> get _topProductos => _lista('top_productos');
  List<Map<String, dynamic>> get _ventas =>
      ((datos?['registros'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  String _tituloAgrupacion() {
    switch (periodo) {
      case 'dia':
        return 'Tendencia por hora';
      case 'semana':
        return 'Tendencia por día';
      default:
        return 'Tendencia por día';
    }
  }

  String _subtituloAgrupacion() {
    switch (periodo) {
      case 'dia':
        return 'Cada barra representa el total facturado por hora.';
      case 'semana':
        return 'Cada barra representa el total facturado por día.';
      default:
        return 'Cada barra representa el total facturado por día del mes.';
    }
  }

  Color _colorAt(int index) {
    const palette = [
      Color(0xFF0B2E6B),
      Color(0xFF1DA1F2),
      Color(0xFF24B47E),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFF14B8A6),
      Color(0xFFEC4899),
    ];
    return palette[index % palette.length];
  }

  Widget _panel({required String title, String? subtitle, required Widget child, Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borde),
        boxShadow: const [BoxShadow(color: Color(0x10002254), blurRadius: 12, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: azul)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _monto(String titulo, dynamic valor, IconData icono, {String? detalle}) {
    final numero = num.tryParse('$valor') ?? 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borde),
        boxShadow: const [BoxShadow(color: Color(0x0F002254), blurRadius: 8, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: azulClaro, borderRadius: BorderRadius.circular(12)),
                child: Icon(icono, color: azul),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(titulo, style: const TextStyle(fontSize: 14, color: Colors.black87))),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            currency.format(numero),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: azul),
          ),
          if (detalle != null) ...[
            const SizedBox(height: 6),
            Text(detalle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ],
        ],
      ),
    );
  }

  Widget _graficaTiempo() {
    final series = _seriesTiempo;
    if (series.isEmpty) return const Center(child: Text('No hay información para graficar.'));
    final maxY = series.fold<double>(0, (m, e) => math.max(m, (e['total'] as num?)?.toDouble() ?? 0));
    final topY = maxY <= 0 ? 10.0 : (maxY * 1.25);
    return SizedBox(
      height: 280,
      child: BarChart(
        BarChartData(
          maxY: topY,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: topY / 4),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final item = series[groupIndex];
                return BarTooltipItem(
                  '${item['etiqueta']}\nFacturado: ${currency.format(item['total'] ?? 0)}\nCobrado: ${currency.format(item['cobradas'] ?? 0)}\nMovimientos: ${item['movimientos'] ?? 0}',
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                interval: topY / 4,
                getTitlesWidget: (value, meta) => Text(
                  value >= 1000 ? '${(value / 1000).toStringAsFixed(1)}k' : value.toStringAsFixed(0),
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= series.length) return const SizedBox.shrink();
                  final etiqueta = '${series[index]['etiqueta']}';
                  if (periodo == 'mes' && index % 2 != 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Transform.rotate(
                      angle: periodo == 'dia' ? -0.9 : 0,
                      child: Text(
                        etiqueta,
                        style: TextStyle(fontSize: periodo == 'dia' ? 9 : 10, color: Colors.black87),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < series.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: ((series[i]['total'] as num?)?.toDouble() ?? 0),
                    width: 18,
                    borderRadius: BorderRadius.circular(6),
                    gradient: const LinearGradient(colors: [Color(0xFF4FB3FF), Color(0xFF0B2E6B)]),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _pieCard(String title, String subtitle, List<Map<String, dynamic>> source, String valueKey) {
    if (source.isEmpty) {
      return _panel(title: title, subtitle: subtitle, child: const SizedBox(height: 220, child: Center(child: Text('Sin datos para mostrar.'))));
    }
    final total = source.fold<double>(0, (s, e) => s + ((e[valueKey] as num?)?.toDouble() ?? 0));
    return _panel(
      title: title,
      subtitle: subtitle,
      child: SizedBox(
        height: 300,
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 42,
                  sectionsSpace: 3,
                  sections: [
                    for (var i = 0; i < source.length; i++)
                      PieChartSectionData(
                        color: _colorAt(i),
                        value: ((source[i][valueKey] as num?)?.toDouble() ?? 0),
                        radius: 54,
                        title: total <= 0
                            ? '0%'
                            : '${((((source[i][valueKey] as num?)?.toDouble() ?? 0) / total) * 100).toStringAsFixed(0)}%',
                        titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 4,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: source.length,
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (context, i) {
                  final item = source[i];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 4), decoration: BoxDecoration(color: _colorAt(i), borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${item['nombre']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              valueKey == 'total'
                                  ? '${currency.format(item['total'] ?? 0)} • ${(item['cantidad'] ?? 0)} movimientos'
                                  : '${item[valueKey] ?? 0} unidades',
                              style: const TextStyle(fontSize: 12, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tablaResumenTiempo() {
    final rows = _seriesTiempo;
    if (rows.isEmpty) return const Text('No hay información disponible.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Periodo')),
          DataColumn(label: Text('Mov.')),
          DataColumn(label: Text('Facturado')),
          DataColumn(label: Text('Cobrado')),
          DataColumn(label: Text('Utilidad')),
        ],
        rows: rows
            .map(
              (e) => DataRow(
                cells: [
                  DataCell(Text('${e['etiqueta']}')),
                  DataCell(Text('${e['movimientos'] ?? 0}')),
                  DataCell(Text(currency.format(e['total'] ?? 0))),
                  DataCell(Text(currency.format(e['cobradas'] ?? 0))),
                  DataCell(Text(currency.format(e['utilidad'] ?? 0))),
                ],
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _tablaTopProductos() {
    if (_topProductos.isEmpty) return const Text('No hay productos para mostrar.');
    return SizedBox(
      height: 300,
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Producto')),
              DataColumn(label: Text('Unidades')),
              DataColumn(label: Text('Importe')),
            ],
            rows: _topProductos
                .map(
                  (e) => DataRow(cells: [
                    DataCell(Text('${e['nombre']}')),
                    DataCell(Text('${e['unidades'] ?? 0}')),
                    DataCell(Text(currency.format(e['total'] ?? 0))),
                  ]),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _listaMovimientos() {
    if (_ventas.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(child: Text('No hay movimientos en este periodo.')),
      );
    }
    return Column(
      children: _ventas.take(12).map((v) {
        final fecha = DateTime.tryParse('${v['fecha'] ?? ''}');
        final compacto = MediaQuery.sizeOf(context).width < 600;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FBFF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borde),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: azulClaro,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  '${v['origen']}'.toLowerCase().contains('apartado')
                      ? Icons.inventory_2_outlined
                      : '${v['origen']}'.toLowerCase().contains('fiado')
                          ? Icons.request_quote_outlined
                          : Icons.point_of_sale_outlined,
                  color: azul,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${v['cliente'] ?? 'Público General'} · ${v['origen'] ?? 'Venta directa'}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: azul),
                    ),
                    if (compacto) ...[
                      const SizedBox(height: 6),
                      Text(currency.format(v['total'] ?? 0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: azul)),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        _chipInfo(Icons.payments_outlined, '${v['metodo'] ?? 'Sin método'}'),
                        _chipInfo(Icons.flag_outlined, '${v['estado'] ?? ''}'),
                        _chipInfo(Icons.schedule, fecha == null ? '${v['fecha'] ?? ''}' : dateFmt.format(fecha.toLocal())),
                      ],
                    ),
                    if ('${v['productos'] ?? ''}'.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('${v['productos']}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    ],
                  ],
                ),
              ),
              if (!compacto) ...[
                const SizedBox(width: 12),
                Flexible(child: Text(
                  currency.format(v['total'] ?? 0),
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: azul),
                )),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _chipInfo(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: borde)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: Colors.black54), const SizedBox(width: 6), Flexible(child: Text(text, style: const TextStyle(fontSize: 12), softWrap: true))]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resumen = datos != null && datos!['resumen'] is Map
        ? Map<String, dynamic>.from(datos!['resumen'] as Map)
        : <String, dynamic>{};

    return Scaffold(
      backgroundColor: fondo,
      appBar: AppBar(title: const Text('Reportes de ventas')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1260),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _panel(
                title: 'Análisis de ventas',
                subtitle: 'Visualiza el comportamiento del periodo y exporta un reporte profesional.',
                trailing: FilledButton.icon(
                  onPressed: cargando ? null : _excel,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Exportar Excel'),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'dia', label: Text('Día')),
                        ButtonSegment(value: 'semana', label: Text('Semana')),
                        ButtonSegment(value: 'mes', label: Text('Mes')),
                      ],
                      selected: {periodo},
                      onSelectionChanged: (v) {
                        setState(() => periodo = v.first);
                        _cargar();
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_month),
                      label: Text(_fecha),
                      onPressed: () async {
                        final elegido = await showDatePicker(
                          context: context,
                          initialDate: dia,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (elegido != null) {
                          setState(() => dia = elegido);
                          _cargar();
                        }
                      },
                    ),
                    if (cargando) const SizedBox(width: 180, child: LinearProgressIndicator()),
                  ],
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(error!, style: const TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth > 1000 ? 4 : c.maxWidth > 700 ? 2 : 1;
                  final itemWidth = (c.maxWidth - (12 * (cols - 1))) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(width: itemWidth, child: _monto('Ventas facturadas', resumen['total_facturado'], Icons.receipt_long_outlined, detalle: '${resumen['ventas'] ?? 0} movimientos registrados')),
                      SizedBox(width: itemWidth, child: _monto('Importe cobrado', resumen['ingresos_cobrados'], Icons.payments_outlined, detalle: 'Ventas con estatus Pagado')),
                      SizedBox(width: itemWidth, child: _monto('Pendiente de cobro', resumen['cobros_pendientes'], Icons.pending_actions_outlined, detalle: 'Ventas no liquidadas')),
                      SizedBox(width: itemWidth, child: _monto('Utilidad estimada', resumen['utilidad_bruta_estimada_cobrada'], Icons.trending_up_outlined, detalle: 'Solo ventas pagadas con costo disponible')),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth > 980;
                  return Column(
                    children: [
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 7,
                              child: _panel(
                                title: _tituloAgrupacion(),
                                subtitle: _subtituloAgrupacion(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      _chipInfo(Icons.swap_horiz, periodo == 'dia' ? 'Eje X: hora (07:00–22:00)' : periodo == 'semana' ? 'Eje X: día' : 'Eje X: día del mes'),
                                      _chipInfo(Icons.stacked_line_chart, 'Eje Y: pesos MXN'),
                                    ]),
                                    const SizedBox(height: 12),
                                    _graficaTiempo(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 5,
                              child: _pieCard('Métodos de pago', 'Distribución por importe facturado.', _metodos, 'total'),
                            ),
                          ],
                        )
                      else ...[
                        _panel(title: _tituloAgrupacion(), subtitle: _subtituloAgrupacion(), child: _graficaTiempo()),
                        const SizedBox(height: 12),
                        _pieCard('Métodos de pago', 'Distribución por importe facturado.', _metodos, 'total'),
                      ],
                      const SizedBox(height: 12),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: SizedBox(height: 420, child: _panel(title: 'Productos más vendidos', subtitle: 'Ranking por unidades del periodo.', child: _tablaTopProductos()))),
                            const SizedBox(width: 12),
                            Expanded(child: SizedBox(height: 420, child: _pieCard('Tipos de venta', 'Venta directa, apartados, fiados y más.', _tipos, 'total'))),
                          ],
                        )
                      else ...[
                        SizedBox(height: 420, child: _panel(title: 'Productos más vendidos', subtitle: 'Ranking por unidades del periodo.', child: _tablaTopProductos())),
                        const SizedBox(height: 12),
                        SizedBox(height: 420, child: _pieCard('Tipos de venta', 'Venta directa, apartados, fiados y más.', _tipos, 'total')), 
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              _panel(
                title: 'Tabla analítica del periodo',
                subtitle: periodo == 'dia'
                    ? 'Resumen por hora.'
                    : periodo == 'semana'
                        ? 'Resumen por día.'
                        : 'Resumen por semana.',
                child: _tablaResumenTiempo(),
              ),
              const SizedBox(height: 18),
              _panel(
                title: 'Movimientos recientes',
                subtitle: 'Se muestran hasta 12 movimientos del periodo seleccionado.',
                child: _listaMovimientos(),
              ),
              const SizedBox(height: 14),
              Text('${datos?['nota'] ?? 'Las ganancias son estimadas usando costos del catálogo.'}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}
