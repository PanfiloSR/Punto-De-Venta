import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/scanner_screen.dart';

class EdicionRapidaScreen extends StatefulWidget {
  const EdicionRapidaScreen({super.key});

  @override
  State<EdicionRapidaScreen> createState() {
    return _EdicionRapidaScreenState();
  }
}

class _EdicionRapidaScreenState extends State<EdicionRapidaScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color iconColor = Color(0xFFA5A5A5);
  static const Color backgroundColor = Colors.white;

  final ApiService _apiService = ApiService();

  final TextEditingController _codigoController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();

  Map<String, dynamic>? _productoActual;
  String _nombreProducto = '';
  bool _proximoACaducar = false;
  bool _productoEncontrado = false;

  // --- Productos cargados desde el backend (ApiService) ---
  List<Map<String, dynamic>> _productos = [];
  bool _cargandoProductos = true;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  @override
  void dispose() {
    _codigoController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  /// Helper para manejar Decimal128 de Mongoose/BSON ({"$numberDecimal": "12"})
  /// así como num, String o nulls convencionales.
  double parseDecimal(dynamic value) {
    if (value == null) return 0.0;

    // Caso: BSON Decimal128 de MongoDB -> {"$numberDecimal": "12.50"}
    if (value is Map && value.containsKey('\$numberDecimal')) {
      return double.tryParse(value['\$numberDecimal'].toString()) ?? 0.0;
    }

    if (value is num) return value.toDouble();

    return double.tryParse(value.toString()) ?? 0.0;
  }

  // --- CARGA DE PRODUCTOS DESDE EL BACKEND ---
  Future<void> _cargarProductos() async {
    setState(() {
      _cargandoProductos = true;
    });

    final List<dynamic> productos = await _apiService.obtenerProductos();

    if (!mounted) {
      return;
    }

    setState(() {
      _productos = List<Map<String, dynamic>>.from(productos);
      _cargandoProductos = false;
    });
  }

  // Búsqueda dentro de los productos ya cargados desde el backend.
  void _buscarYCargarProducto(String codigo) {
    final String codigoLimpio = codigo.trim();

    if (codigoLimpio.isEmpty) {
      return;
    }

    _codigoController.text = codigoLimpio;

    if (_cargandoProductos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
      duration: const Duration(seconds: 3),
          content: Text('⏳ Aún se están cargando los productos.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Map<String, dynamic>? producto;
    for (final p in _productos) {
      if (p['bar_code']?.toString() == codigoLimpio) {
        producto = p;
        break;
      }
    }

    if (producto != null) {
      final double stockParsed = parseDecimal(producto['stock']);

      setState(() {
        _productoActual = producto;
        _productoEncontrado = true;
        _nombreProducto = producto!['name'] ?? 'Producto Sin Nombre';
        _stockController.text = stockParsed.toString();
        _proximoACaducar = producto['proximoACaducar'] == true;
      });
    } else {
      setState(() {
        _productoActual = null;
        _productoEncontrado = false;
        _nombreProducto = '';
        _stockController.clear();
        _proximoACaducar = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
      duration: const Duration(seconds: 3),
          content: Text(
            '❌ El producto con código '
            '"$codigoLimpio" no existe.',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    }
  }

  // Guardar stock y alerta de caducidad directamente en el backend.
  Future<void> _guardarCambios() async {
    if (_productoActual == null) {
      return;
    }

    final double? nuevoStock = double.tryParse(
      _stockController.text.trim(),
    );

    if (nuevoStock == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
      duration: const Duration(seconds: 3),
          content: const Text(
            '⚠️ Ingresa una cantidad de stock válida.',
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
      return;
    }

    final String id = _productoActual!['_id'].toString();

    setState(() {
      _guardando = true;
    });

    final bool exito = await _apiService.actualizarProducto(id, {
      'stock': nuevoStock,
      'proximoACaducar': _proximoACaducar,
    });

    if (!mounted) {
      return;
    }

    setState(() {
      _guardando = false;
    });

    if (exito) {
      // Refleja el cambio en la lista local para no tener que recargar todo.
      final int index = _productos.indexWhere(
        (Map<String, dynamic> producto) {
          return producto['_id'].toString() == id;
        },
      );

      if (index != -1) {
        _productos[index]['stock'] = nuevoStock;
        _productos[index]['proximoACaducar'] = _proximoACaducar;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
      duration: const Duration(seconds: 3),
          content: const Text(
            '✅ Cambios guardados correctamente',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
      duration: const Duration(seconds: 3),
          content: const Text(
            '❌ No se pudieron guardar los cambios. Revisa tu conexión.',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    }
  }

  void _abrirEscaner() async {
    final String? codigoEscaneado = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (BuildContext context) {
          return const ScannerScreen();
        },
      ),
    );

    if (codigoEscaneado != null && codigoEscaneado.isNotEmpty) {
      _buscarYCargarProducto(codigoEscaneado);
    }
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(
        icon,
        color: iconColor,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: containerColor,
      labelStyle: const TextStyle(
        color: subtitleColor,
      ),
      hintStyle: const TextStyle(
        color: iconColor,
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
          width: 1.6,
        ),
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
          'Edición Rápida',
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            20,
            10,
            20,
            28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  icon: const Icon(
                    Icons.qr_code_scanner_rounded,
                  ),
                  label: const Text(
                    'ESCANEAR CÓDIGO DE BARRAS',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: buttonColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: _abrirEscaner,
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: _codigoController,
                cursorColor: buttonColor,
                decoration: _inputDecoration(
                  label: 'Código de barras',
                  hint: 'Ingresa o escanea el código',
                  icon: Icons.qr_code_2_rounded,
                  suffixIcon: IconButton(
                    icon: const Icon(
                      Icons.search_rounded,
                      color: buttonColor,
                    ),
                    tooltip: 'Buscar producto',
                    onPressed: () {
                      _buscarYCargarProducto(
                        _codigoController.text,
                      );
                    },
                  ),
                ),
                onSubmitted: _buscarYCargarProducto,
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAFD),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFE5EDF5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Probar códigos',
                      style: TextStyle(
                        color: headingColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final codigo in _productos
                            .take(3)
                            .map((p) => p['bar_code']?.toString())
                            .whereType<String>())
                          ActionChip(
                            label: Text(
                              codigo,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            backgroundColor: containerColor,
                            side: BorderSide.none,
                            onPressed: () {
                              _buscarYCargarProducto(codigo);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (_productoEncontrado) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: containerColor,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: headingColor.withValues(alpha: 0.04),
                        blurRadius: 16,
                        offset: const Offset(0, 7),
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
                          Icons.inventory_2_outlined,
                          color: buttonColor,
                          size: 27,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Producto encontrado',
                              style: TextStyle(
                                color: subtitleColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _nombreProducto,
                              style: const TextStyle(
                                color: headingColor,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: _stockController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  cursorColor: buttonColor,
                  decoration: _inputDecoration(
                    label: 'Stock actual',
                    hint: 'Cantidad',
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                const SizedBox(height: 15),
                Container(
                  decoration: BoxDecoration(
                    color: containerColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 5,
                    ),
                    activeColor: buttonColor,
                    checkColor: Colors.white,
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.event_busy_outlined,
                        color: Colors.redAccent,
                        size: 22,
                      ),
                    ),
                    title: const Text(
                      '¿Está cerca de caducar?',
                      style: TextStyle(
                        color: headingColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    subtitle: const Text(
                      'Mostrará una advertencia visual al cajero.',
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 12.5,
                      ),
                    ),
                    value: _proximoACaducar,
                    onChanged: (bool? value) {
                      setState(() {
                        _proximoACaducar = value ?? false;
                      });
                    },
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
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
                    onPressed: _guardando ? null : _guardarCambios,
                    icon: _guardando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.save_outlined,
                          ),
                    label: Text(
                      _guardando ? 'GUARDANDO...' : 'GUARDAR CAMBIOS',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 30,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAFD),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFFE5EDF5),
                    ),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.manage_search_rounded,
                        color: buttonColor,
                        size: 56,
                      ),
                      SizedBox(height: 13),
                      Text(
                        'Busca un producto para editarlo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Puedes escanear su código o escribirlo manualmente.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: subtitleColor,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}