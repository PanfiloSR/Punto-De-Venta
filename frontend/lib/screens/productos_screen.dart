import 'dart:convert';
import '../utils/texto_legible.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/scanner_screen.dart';

class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key, this.soloLectura = false});
  final bool soloLectura;

  @override
  State<ProductosScreen> createState() {
    return _ProductosScreenState();
  }
}

class _ProductosScreenState extends State<ProductosScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color iconColor = Color(0xFFA5A5A5);
  static const Color backgroundColor = Colors.white;

  static const List<String> unidadesValidas = ['pza', 'kg', 'gr', 'lt'];

  final ApiService _apiService = ApiService();

  List<dynamic> _productos = [];
  List<dynamic> _proveedores = [];
  bool _isLoading = true;
  final _busqueda = TextEditingController();
  bool _cuadricula = true;
  int? _categoriaSeleccionada;
  Map<int, String> _categorias = {};
  String _nombreCategoria(dynamic p) {
    final id = int.tryParse('${p['category_id']}');
    final nombre = _categorias[id] ?? p['categoria'] ?? p['category'] ?? '';
    return textoLegible(nombre).isEmpty ? 'Sin categoría' : textoLegible(nombre);
  }
  List<dynamic> get _filtrados => _productos.where((p) {
    final q=_busqueda.text.trim().toLowerCase();
    if(_categoriaSeleccionada!=null && int.tryParse('${p['category_id']}')!=_categoriaSeleccionada)return false;
    if(q.isEmpty)return true;
    return [p['name'],p['brand'],p['bar_code']].any((v)=>'${v??''}'.toLowerCase().contains(q));
  }).toList();

  @override
  void initState() {
    super.initState();
    _cargarProductos();
    if (!widget.soloLectura) _cargarProveedores();
  }

  @override void dispose(){_busqueda.dispose();super.dispose();}

  Widget _gridCard(dynamic p){
    final stock=_numeroSeguro(p['stock']);
    final price=_numeroSeguro(p['sale_price']);
    return Card(color:containerColor,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Center(child:_fotoProducto(p['image']?.toString()??'',lado:110)),
      const SizedBox(height:6),
      Text(textoLegible(p['name']),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold,color:headingColor)),
      Text('Marca: ${textoLegible(p['brand']).isEmpty ? 'Sin marca' : textoLegible(p['brand'])}',maxLines:1,overflow:TextOverflow.ellipsis),
      Text('Categoría: ${_nombreCategoria(p)}', maxLines:1,overflow:TextOverflow.ellipsis),
      const Spacer(),Text('Precio: \$${price.toStringAsFixed(2)}'),
      Text('Stock: $stock'),
      if(!widget.soloLectura)Align(alignment:Alignment.centerRight,child:IconButton(tooltip:'Editar',icon:const Icon(Icons.edit,color:buttonColor),onPressed:()=>_mostrarFormulario(producto:Map<String,dynamic>.from(p)))),
    ])));
  }

  // Helper para procesar Decimal128 o valores numéricos provenientes de MongoDB
  double _numeroSeguro(dynamic valor) {
    if (valor == null) return 0.0;
    if (valor is num) return valor.toDouble();
    if (valor is Map && valor.containsKey(r'$numberDecimal')) {
      return double.tryParse(valor[r'$numberDecimal'].toString()) ?? 0.0;
    }
    return double.tryParse(valor.toString()) ?? 0.0;
  }

  void _cargarProductos() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final datos = await _apiService.obtenerProductos();
      final categorias = await _apiService.obtenerCategoriasPg();
      if (!mounted) return;

      setState(() {
        _productos = List.from(datos);
        _categorias = categorias;
        if (!_categorias.containsKey(_categoriaSeleccionada)) {
          _categoriaSeleccionada = null;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
      duration: const Duration(seconds: 3),
            content: Text(
              'Error al cargar inventario: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _cargarProveedores() async {
    final datos = await _apiService.obtenerProveedores();

    if (mounted) {
      setState(() {
        _proveedores = List.from(datos);
      });
    }
  }

  String? _extraerProviderId(dynamic producto) {
    final dynamic provider = producto?['provider_id'];

    if (provider == null) {
      return null;
    }

    if (provider is Map) {
      return provider['_id']?.toString();
    }

    return provider.toString();
  }

  bool _esFraccionadoPorUnidad(String unidad) {
    return unidad == 'kg' || unidad == 'gr' || unidad == 'lt';
  }

  String _generarCodigoInterno13() {
    final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();

    final String randomDigits = (Random().nextInt(900) + 100).toString();

    final String base13 =
        '20${timestamp.substring(timestamp.length - 8)}$randomDigits';

    return base13.substring(0, 13);
  }

  // Miniatura compatible con imagenes guardadas en MongoDB y URL HTTPS.
  Widget _fotoProducto(String imagen, {double lado = 54}) {
    final icono = Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.image_outlined, color: buttonColor),
    );
    if (imagen.isEmpty) return icono;
    Widget foto;
    if (imagen.startsWith('data:image/')) {
      try {
        foto = Image.memory(
          base64Decode(imagen.substring(imagen.indexOf(',') + 1)),
          width: lado, height: lado, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => icono,
        );
      } catch (_) { return icono; }
    } else if (imagen.startsWith('https://')) {
      foto = Image.network(imagen, width: lado, height: lado, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => icono);
    } else { return icono; }
    return ClipRRect(borderRadius: BorderRadius.circular(12), child: foto);
  }

  void _mostrarFormulario({
    Map<String, dynamic>? producto,
  }) {
    final bool esEditar = producto != null;
    if (_categorias.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudieron cargar las categorías. Actualiza el inventario.')),
      );
      return;
    }
    int? categoriaFormulario = esEditar
        ? int.tryParse('${producto['category_id']}') : null;
    if (!_categorias.containsKey(categoriaFormulario)) categoriaFormulario = null;
    String imagenSeleccionada = producto?['image']?.toString() ?? '';

    final TextEditingController nameController = TextEditingController(
      text: esEditar ? producto['name']?.toString() ?? '' : '',
    );

    final TextEditingController brandController = TextEditingController(
      text: esEditar ? producto['brand']?.toString() ?? '' : '',
    );

    final TextEditingController descriptionController = TextEditingController(
      text: esEditar ? producto['description']?.toString() ?? '' : '',
    );

    final TextEditingController purchasePriceController = TextEditingController(
      text: esEditar ? _numeroSeguro(producto['purchase_price']).toString() : '',
    );

    final TextEditingController salePriceController = TextEditingController(
      text: esEditar ? _numeroSeguro(producto['sale_price']).toString() : '',
    );

    final TextEditingController stockController = TextEditingController(
      text: esEditar ? _numeroSeguro(producto['stock']).toString() : '',
    );

    final TextEditingController minStockController = TextEditingController(
      text: esEditar ? _numeroSeguro(producto['min_stock']).toString() : '5',
    );

    final TextEditingController barCodeController = TextEditingController(
      text: esEditar ? producto['bar_code']?.toString() ?? '' : '',
    );

    bool isWasteSusceptible =
        esEditar ? producto['is_waste_susceptible'] ?? false : false;

    // Extracción de la fecha de expiración si existe en el objeto
    DateTime? fechaExpiracion = esEditar && producto['expiration_date'] != null
        ? DateTime.tryParse(producto['expiration_date'].toString())
        : null;

    String unidadSeleccionada = esEditar
        ? (unidadesValidas.contains(producto['unit']?.toString())
            ? producto['unit'].toString()
            : 'pza')
        : 'pza';

    bool isFractional = _esFraccionadoPorUnidad(unidadSeleccionada);

    String? proveedorSeleccionado =
        esEditar ? _extraerProviderId(producto) : null;

    // Mensaje de error mostrado DENTRO del diálogo (no como SnackBar),
    // porque un SnackBar del Scaffold de atrás queda oculto detrás de
    // la barrera gris semitransparente del diálogo modal.
    String? errorDialogMensaje;
    bool guardando = false;
    bool buscandoOff = false;
    void recalcularPrecioVenta(
      String costoText,
      bool esMerma,
      StateSetter setDialogState,
    ) {
      final double costo = double.tryParse(costoText) ?? 0.0;

      if (costo > 0) {
        final double porcentaje = esMerma ? 1.20 : 1.15;
        final double precioSugerido = costo * porcentaje;

        setDialogState(() {
          salePriceController.text = precioSugerido.toStringAsFixed(2);
        });
      }
    }

        // Consulta Open Food Facts y, si el usuario acepta, precarga el formulario.
    Future<void> sugerirDesdeOpenFoodFacts(
      BuildContext dialogContext,
      StateSetter setDialogState,
    ) async {
      final String codigo = barCodeController.text.trim();

      // 1) Validar antes de llamar al servidor.
      if (!RegExp(r'^\d{8,14}$').hasMatch(codigo)) {
        setDialogState(() {
          errorDialogMensaje =
              'Escribe o escanea un código de 8 a 14 dígitos para buscar.';
        });
        return;
      }

      // 2) Si ya existe en el inventario, no tiene caso consultar fuera.
      final bool yaExiste = _productos.any((p) =>
          p['bar_code']?.toString() == codigo &&
          p['_id']?.toString() != producto?['_id']?.toString());
      if (yaExiste) {
        setDialogState(() {
          errorDialogMensaje = 'Ya existe un producto con ese código de barras.';
        });
        return;
      }

      // 3) Consultar (a través de nuestro backend).
      setDialogState(() {
        buscandoOff = true;
        errorDialogMensaje = null;
      });
      final Map<String, dynamic>? datos =
          await _apiService.consultarOpenFoodFacts(codigo);
      if (!dialogContext.mounted) return;
      setDialogState(() => buscandoOff = false);

      // 4) Fallos: nunca bloquean el alta manual.
      if (datos == null) {
        setDialogState(() {
          errorDialogMensaje = _apiService.ultimoError ??
              'No se pudo consultar Open Food Facts. Captura los datos manualmente.';
        });
        return;
      }
      if (datos['encontrado'] != true) {
        setDialogState(() {
          errorDialogMensaje =
              'Open Food Facts no tiene este código. Captura los datos manualmente.';
        });
        return;
      }

      // 5) Pedir confirmación: nunca se aplica nada sin que el usuario acepte.
      final bool? aplicar = await showDialog<bool>(
        context: dialogContext,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('Producto encontrado'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nombre: ${datos['nombre']}'),
              if ((datos['marca'] ?? '').toString().isNotEmpty)
                Text('Marca: ${datos['marca']}'),
              if ((datos['cantidad'] ?? '').toString().isNotEmpty)
                Text('Contenido: ${datos['cantidad']}'),
              const SizedBox(height: 10),
              const Text(
                'Datos de Open Food Facts (licencia ODbL). '
                'Podrás editarlos antes de guardar.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Descartar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aplicar datos'),
            ),
          ],
        ),
      );
      if (aplicar != true || !dialogContext.mounted) return;

      // 6) Precargar el formulario (el usuario aún puede editar todo).
      setDialogState(() {
        nameController.text = (datos['nombre'] ?? '').toString();
        final String marca = (datos['marca'] ?? '').toString();
        if (marca.isNotEmpty) brandController.text = marca;
        final String cantidad = (datos['cantidad'] ?? '').toString();
        if (cantidad.isNotEmpty && descriptionController.text.trim().isEmpty) {
          descriptionController.text = cantidad;
        }
        final String imagen = (datos['imagen_url'] ?? '').toString();
        if (imagen.isNotEmpty && imagenSeleccionada.isEmpty) {
          imagenSeleccionada = imagen; // no pisa una foto que ya elegiste
        }
        errorDialogMensaje = null;
      });
    }

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (
            BuildContext context,
            StateSetter setDialogState,
          ) {
            return AlertDialog(
              backgroundColor: backgroundColor,
              surfaceTintColor: backgroundColor,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 20,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
              titlePadding: const EdgeInsets.fromLTRB(
                22,
                22,
                22,
                8,
              ),
              contentPadding: const EdgeInsets.fromLTRB(
                22,
                8,
                22,
                8,
              ),
              actionsPadding: const EdgeInsets.fromLTRB(
                16,
                8,
                16,
                16,
              ),
              title: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: containerColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      esEditar
                          ? Icons.edit_outlined
                          : Icons.inventory_2_outlined,
                      color: buttonColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      esEditar ? 'Editar producto' : 'Agregar nuevo producto',
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (errorDialogMensaje != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDECEA),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline_rounded,
                                  color: Colors.red, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  errorDialogMensaje!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _buildOptionCard(
                        title: '¿Susceptible a merma o caducidad?',
                        subtitle: 'Aplica un margen sugerido del 20%.',
                        icon: Icons.warning_amber_rounded,
                        value: isWasteSusceptible,
                        onChanged: (bool? value) {
                          setDialogState(() {
                            isWasteSusceptible = value ?? false;
                          });

                          recalcularPrecioVenta(
                            purchasePriceController.text,
                            isWasteSusceptible,
                            setDialogState,
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: containerColor,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline, color: buttonColor, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isFractional
                                    ? 'Este producto admite kilos/litros con decimales (según la unidad elegida abajo).'
                                    : 'Este producto se vende por pieza, en cantidades enteras.',
                                style: const TextStyle(
                                  color: subtitleColor,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Seleccionar y comprimir foto desde Chrome o Android.
                      Row(children: [
                        _fotoProducto(imagenSeleccionada, lado: 86),
                        const SizedBox(width: 12),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.add_photo_alternate_outlined),
                              label: const Text('Agregar / cambiar foto'),
                              onPressed: guardando ? null : () async {
                                try {
                                  final elegido = await FilePicker.platform.pickFiles(
                                    type: FileType.custom,
                                    allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
                                    withData: true,
                                  );
                                  if (elegido == null) return;
                                  final bytes = elegido.files.single.bytes;
                                  if (bytes == null || bytes.length > 8 * 1024 * 1024) {
                                    if (dialogContext.mounted) {
                                      setDialogState(() =>
                                      errorDialogMensaje = 'Selecciona una imagen de hasta 8 MB.');
                                    }
                                    return;
                                  }
                                  final original = img.decodeImage(bytes);
                                  if (original == null) {
                                    if (dialogContext.mounted) {
                                      setDialogState(() =>
                                      errorDialogMensaje = 'No se pudo leer la foto. Prueba con JPG o PNG.');
                                    }
                                    return;
                                  }
                                  final ancho = original.width > 640 ? 640 : original.width;
                                  final reducida = img.copyResize(original, width: ancho);
                                  var comprimida = img.encodeJpg(reducida, quality: 67);
                                  if (comprimida.length > 350 * 1024) {
                                    final pequena = img.copyResize(original, width: original.width > 440 ? 440 : original.width);
                                    comprimida = img.encodeJpg(pequena, quality: 52);
                                  }
                                  if (!dialogContext.mounted) return;
                                  if (comprimida.length > 350 * 1024) {
                                    setDialogState(() => errorDialogMensaje =
                                      'La imagen supera 350 KB incluso comprimida. Utiliza otra fotografía.');
                                    return;
                                  }
                                  setDialogState(() {
                                    imagenSeleccionada = 'data:image/jpeg;base64,${base64Encode(comprimida)}';
                                    errorDialogMensaje = null;
                                  });
                                } catch (e) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() =>
                                    errorDialogMensaje = 'No se pudo seleccionar la fotografía: $e');
                                  }
                                }
                              },
                            ),
                            if (imagenSeleccionada.isNotEmpty)
                              TextButton.icon(
                                onPressed: guardando ? null : () => setDialogState(() => imagenSeleccionada = ''),
                                icon: const Icon(Icons.delete_outline, size: 18),
                                label: const Text('Quitar foto'),
                              ),
                          ],
                        )),
                      ]),
                      const SizedBox(height: 10),
                      const Text(
                        'Información general',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 11),
                      _buildField(
                        controller: nameController,
                        label: 'Nombre comercial*',
                        hint: 'Nombre del producto',
                        icon: Icons.inventory_2_outlined,
                      ),
                      const SizedBox(height: 12),
                      _buildField(
                        controller: brandController,
                        label: 'Marca',
                        hint: 'Opcional',
                        icon: Icons.sell_outlined,
                      ),
                      const SizedBox(height: 12),
                      _buildField(
                        controller: descriptionController,
                        label: 'Descripción',
                        hint: 'Descripción del producto',
                        icon: Icons.description_outlined,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Caducidad / Expiración',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 11),
                      InkWell(
                        onTap: () async {
                          final DateTime? fechaSeleccionada = await showDatePicker(
                            context: context,
                            initialDate: fechaExpiracion ??
                                DateTime.now().add(const Duration(days: 30)),
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 3650)),
                          );

                          if (fechaSeleccionada != null) {
                            setDialogState(() {
                              fechaExpiracion = fechaSeleccionada;
                            });
                          }
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: containerColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                color: iconColor,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Fecha de expiración',
                                      style: TextStyle(
                                        color: subtitleColor,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      fechaExpiracion != null
                                          ? '${fechaExpiracion!.day.toString().padLeft(2, '0')}/${fechaExpiracion!.month.toString().padLeft(2, '0')}/${fechaExpiracion!.year}'
                                          : 'Sin fecha (Toca para seleccionar)',
                                      style: TextStyle(
                                        color: fechaExpiracion != null
                                            ? headingColor
                                            : iconColor,
                                        fontWeight: fechaExpiracion != null
                                            ? FontWeight.w800
                                            : FontWeight.normal,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (fechaExpiracion != null)
                                IconButton(
                                  icon: const Icon(
                                    Icons.cancel_outlined,
                                    color: Colors.redAccent,
                                    size: 20,
                                  ),
                                  tooltip: 'Quitar fecha',
                                  onPressed: () {
                                    setDialogState(() {
                                      fechaExpiracion = null;
                                    });
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Precios y existencias',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildField(
                              controller: purchasePriceController,
                              label: 'Precio compra*',
                              hint: '0.00',
                              prefixText: '\$',
                              icon: Icons.shopping_cart_outlined,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onChanged: (String value) {
                                recalcularPrecioVenta(
                                  value,
                                  isWasteSusceptible,
                                  setDialogState,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildField(
                              controller: salePriceController,
                              label: 'Precio venta*',
                              hint: '0.00',
                              prefixText: '\$',
                              helperText: isWasteSusceptible
                                  ? '+20% sugerido'
                                  : '+15% sugerido',
                              icon: Icons.attach_money_rounded,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildField(
                              controller: stockController,
                              label: isFractional
                                  ? 'Stock inicial* ($unidadSeleccionada)'
                                  : 'Stock inicial* (piezas)',
                              hint: '0',
                              icon: Icons.numbers_outlined,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: isFractional,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildField(
                              controller: minStockController,
                              label: 'Stock mínimo',
                              hint: '5',
                              icon: Icons.notification_important_outlined,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: isFractional,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: categoriaFormulario,
                        isExpanded: true,
                        decoration: _inputDecoration(label: 'Categoría*', hint: 'Selecciona una categoría', icon: Icons.category_outlined),
                        items: _categorias.entries.map((c) => DropdownMenuItem<int>(
                          value: c.key, child: Text(textoLegible(c.value), overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: (v) => setDialogState(() => categoriaFormulario = v),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: unidadSeleccionada,
                        decoration: _inputDecoration(
                          label: 'Unidad de medida*',
                          hint: 'Selecciona una unidad',
                          icon: Icons.straighten_outlined,
                        ),
                        items: unidadesValidas.map((String unidad) {
                          final etiquetas = {
                            'pza': 'Pieza (pza)',
                            'kg': 'Kilogramo (kg)',
                            'gr': 'Gramo (gr)',
                            'lt': 'Litro (lt)',
                          };
                          return DropdownMenuItem<String>(
                            value: unidad,
                            child: Text(etiquetas[unidad] ?? unidad),
                          );
                        }).toList(),
                        onChanged: (String? value) {
                          if (value == null) return;
                          setDialogState(() {
                            unidadSeleccionada = value;
                            isFractional = _esFraccionadoPorUnidad(value);
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Proveedor',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 11),
                      DropdownButtonFormField<String>(
                        initialValue: proveedorSeleccionado,
                        isExpanded: true,
                        decoration: _inputDecoration(
                          label: 'Proveedor',
                          hint: 'Sin proveedor (compra directa)',
                          icon: Icons.local_shipping_outlined,
                        ),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text(
                              'Sin proveedor (compra directa)',
                            ),
                          ),
                          ..._proveedores.map(
                            (dynamic prov) {
                              return DropdownMenuItem<String>(
                                value: prov['_id'].toString(),
                                child: Text(
                                  (prov['name'] ??
                                          prov['nombre'] ??
                                          'Sin nombre')
                                      .toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ],
                        onChanged: (String? value) {
                          setDialogState(() {
                            proveedorSeleccionado = value;
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Código de barras',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildField(
                              controller: barCodeController,
                              label: 'Código de barras',
                              hint: 'Escanea o genera uno',
                              icon: Icons.qr_code_2_rounded,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _squareActionButton(
                            icon: Icons.qr_code_scanner_rounded,
                            tooltip: 'Escanear con cámara',
                            color: buttonColor,
                            onPressed: () async {
                              final String? scannedCode =
                                  await Navigator.push<String>(
                                context,
                                MaterialPageRoute(
                                  builder: (BuildContext context) {
                                    return const ScannerScreen();
                                  },
                                ),
                              );

                              if (scannedCode != null) {
                                setDialogState(() {
                                  barCodeController.text = scannedCode;
                                });
                                // Solo en alta, y si aún no escribiste el nombre.
                                if (!esEditar &&
                                    nameController.text.trim().isEmpty &&
                                    dialogContext.mounted) {
                                  await sugerirDesdeOpenFoodFacts(
                                      dialogContext, setDialogState);
                                }
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          _squareActionButton(
                            icon: Icons.autorenew_rounded,
                            tooltip: 'Generar código de 13 dígitos',
                            color: Colors.green,
                            onPressed: () {
                              setDialogState(() {
                                barCodeController.text =
                                    _generarCodigoInterno13();
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: buscandoOff
                              ? null
                              : () => sugerirDesdeOpenFoodFacts(
                                  dialogContext, setDialogState),
                          icon: buscandoOff
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.cloud_download_outlined, size: 18),
                          label: Text(buscandoOff
                              ? 'Buscando...'
                              : 'Buscar datos en Open Food Facts'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(
                      color: subtitleColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: buttonColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                  ),
                  onPressed: guardando
                      ? null
                      : () async {
                    if (nameController.text.trim().isEmpty) {
                      setDialogState(() {
                        errorDialogMensaje = 'El nombre es obligatorio';
                      });
                      return;
                    }

                    String codigoFinal = barCodeController.text.trim();

                    if (codigoFinal.isEmpty) {
                      codigoFinal = _generarCodigoInterno13();
                    }

                    if (categoriaFormulario == null) {
                      setDialogState(() => errorDialogMensaje = 'Selecciona una categoría');
                      return;
                    }
                    final Map<String, dynamic> datosProducto = {
                      'category_id': categoriaFormulario,
                      'name': nameController.text.trim(),
                      'brand': brandController.text.trim(),
                      'bar_code': codigoFinal,
                      'description': descriptionController.text.trim(),
                      'image': imagenSeleccionada,
                      'sale_price': double.tryParse(
                            salePriceController.text,
                          ) ??
                          0.0,
                      'purchase_price': double.tryParse(
                            purchasePriceController.text,
                          ) ??
                          0.0,
                      'stock': double.tryParse(
                            stockController.text,
                          ) ??
                          0.0,
                      'min_stock': double.tryParse(
                            minStockController.text,
                          ) ??
                          0.0,
                      'unit': unidadSeleccionada,
                      'is_waste_susceptible': isWasteSusceptible,
                      'is_fractional': isFractional,
                      'expiration_date': fechaExpiracion?.toIso8601String(),
                    };

                    if (proveedorSeleccionado != null &&
                        proveedorSeleccionado!.isNotEmpty) {
                      datosProducto['provider_id'] = proveedorSeleccionado;
                    }

                    setDialogState(() {
                      guardando = true;
                      errorDialogMensaje = null;
                    });

                    bool exito;
                    if (esEditar) {
                      exito = await _apiService.actualizarProducto(
                        producto['_id'].toString(),
                        datosProducto,
                      );
                    } else {
                      exito = await _apiService.crearProducto(datosProducto);
                    }

                    if (!exito) {
                      setDialogState(() {
                        guardando = false;
                        // Mensaje claro tomado del backend (ej. código de
                        // barras duplicado) en vez del genérico anterior.
                        errorDialogMensaje = _apiService.ultimoError ??
                            'Error al guardar en el backend (revisa la consola de Flutter para el detalle)';
                      });
                      return;
                    }

                    if (mounted) {
                      Navigator.pop(dialogContext);
                      _cargarProductos();

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
      duration: const Duration(seconds: 3),
                          content: Text(
                            esEditar
                                ? '¡Producto actualizado!'
                                : '¡Producto guardado exitosamente!',
                          ),
                        ),
                      );
                    }
                  },
                  child: guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                    'Guardar',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: CheckboxListTile(
        value: value,
        onChanged: onChanged,
        activeColor: buttonColor,
        checkColor: Colors.white,
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 4,
        ),
        secondary: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: buttonColor,
            size: 21,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: headingColor,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            color: subtitleColor,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? prefixText,
    String? helperText,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      cursorColor: buttonColor,
      onChanged: onChanged,
      decoration: _inputDecoration(
        label: label,
        hint: hint,
        icon: icon,
        prefixText: prefixText,
        helperText: helperText,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    String? prefixText,
    String? helperText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      helperText: helperText,
      prefixIcon: Icon(
        icon,
        color: iconColor,
      ),
      filled: true,
      fillColor: containerColor,
      labelStyle: const TextStyle(
        color: subtitleColor,
      ),
      hintStyle: const TextStyle(
        color: iconColor,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: buttonColor,
          width: 1.6,
        ),
      ),
    );
  }

  Widget _squareActionButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            width: 50,
            height: 56,
            child: Icon(
              icon,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  void _eliminarProducto(String id) async {
    bool exito = await _apiService.eliminarProducto(id);

    if (exito) {
      _cargarProductos();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: Duration(seconds: 3),
            content: Text(
              'Producto eliminado del inventario',
            ),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: Duration(seconds: 3),
            content: Text(
              'Error al eliminar en el backend (revisa la consola de Flutter)',
            ),
          ),
        );
      }
    }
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
          'Gestión de Inventario',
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
            tooltip: 'Actualizar inventario',
            onPressed: _cargarProductos,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1360),child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,8,16,4),child:TextField(
          controller:_busqueda,onChanged:(_)=>setState((){}),
          decoration:InputDecoration(hintText:'Buscar por nombre, marca o código',prefixIcon:const Icon(Icons.search),
            suffixIcon:IconButton(tooltip:'Limpiar búsqueda',onPressed:(){_busqueda.clear();setState((){});},icon:const Icon(Icons.close)),
            filled:true,fillColor:containerColor,border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide.none)))),
        SizedBox(height:49,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:14),children:[
          Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(label:const Text('Todas'),selected:_categoriaSeleccionada==null,onSelected:(_)=>setState(()=>_categoriaSeleccionada=null))),
          ..._categorias.entries.map((c)=>Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(label:Text(textoLegible(c.value)),selected:_categoriaSeleccionada==c.key,onSelected:(_)=>setState(()=>_categoriaSeleccionada=c.key)))),
        ])),
        Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
          Text('${_filtrados.length} productos'),const Spacer(),
          IconButton(tooltip:'Vista lista',onPressed:()=>setState(()=>_cuadricula=false),icon:Icon(Icons.view_list,color:!_cuadricula?buttonColor:subtitleColor)),
          IconButton(tooltip:'Vista cuadrícula',onPressed:()=>setState(()=>_cuadricula=true),icon:Icon(Icons.grid_view,color:_cuadricula?buttonColor:subtitleColor)),
        ])),
        Expanded(child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: buttonColor,
              ),
            )
          : _filtrados.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          color: buttonColor,
                          size: 62,
                        ),
                        SizedBox(height: 15),
                        Text(
                          'No hay productos registrados.',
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
              : _cuadricula ? LayoutBuilder(builder:(context,c){
                  final count=c.maxWidth>1100?5:c.maxWidth>700?4:c.maxWidth>450?2:1;
                  return GridView.builder(padding:const EdgeInsets.fromLTRB(12,10,12,100),itemCount:_filtrados.length,
                    gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:count,mainAxisExtent:340,crossAxisSpacing:8,mainAxisSpacing:8),
                    itemBuilder:(_,i)=>_gridCard(_filtrados[i]));
                }) : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    100,
                  ),
                  itemCount: _filtrados.length,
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
                    final dynamic producto = _filtrados[index];

                    final String nombre =
                        (producto['name'] ?? 'Sin nombre').toString();

                    final String marca = (producto['brand'] ?? '').toString();

                    final String codigo =
                        (producto['bar_code'] ?? 'Sin código').toString();

                    final String unidad =
                        (producto['unit'] ?? 'pza').toString();

                    final double stock = _numeroSeguro(producto['stock']);
                    final double precioVenta = _numeroSeguro(producto['sale_price']);
                    final double stockMinimo = _numeroSeguro(producto['min_stock']);

                    final bool stockBajo = stock <= stockMinimo;

                    // Cálculo y estado de expiración
                    final String? rawExpDate = producto['expiration_date']?.toString();
                    final DateTime? expDate =
                        rawExpDate != null ? DateTime.tryParse(rawExpDate) : null;

                    final DateTime hoy = DateTime.now();
                    final bool estaVencido =
                        expDate != null && expDate.isBefore(hoy);
                    final bool porVencer = expDate != null &&
                        !estaVencido &&
                        expDate.isBefore(hoy.add(const Duration(days: 7)));

                    return Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(22),
                        border: estaVencido
                            ? Border.all(color: Colors.redAccent, width: 1.5)
                            : porVencer
                                ? Border.all(color: Colors.orange, width: 1.5)
                                : null,
                        boxShadow: [
                          BoxShadow(
                            color: headingColor.withValues(
                              alpha: 0.035,
                            ),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: _fotoProducto(
                              producto['image']?.toString() ?? '',
                              lado: 54,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  textoLegible(nombre),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: headingColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text('Marca: ${marca.isEmpty ? 'Sin marca' : textoLegible(marca)}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                                Text('Categoría: ${_nombreCategoria(producto)}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.qr_code_2_rounded,
                                      color: subtitleColor,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        'Código: $codigo',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: subtitleColor,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _buildInfoPill(
                                      icon: Icons.inventory_outlined,
                                      text:
                                          'Stock: ${_formatNumber(stock)} $unidad',
                                      color: stockBajo
                                          ? Colors.redAccent
                                          : subtitleColor,
                                    ),
                                    _buildInfoPill(
                                      icon: Icons.attach_money_rounded,
                                      text: precioVenta.toStringAsFixed(2), // Se eliminó el '\$'
                                      color: headingColor,
                                    ),
                                    if (expDate != null)
                                      _buildInfoPill(
                                        icon: estaVencido
                                            ? Icons.event_busy_rounded
                                            : Icons.event_available_rounded,
                                        text: estaVencido
                                            ? 'Vencido: ${expDate.day.toString().padLeft(2, '0')}/${expDate.month.toString().padLeft(2, '0')}/${expDate.year}'
                                            : 'Vence: ${expDate.day.toString().padLeft(2, '0')}/${expDate.month.toString().padLeft(2, '0')}/${expDate.year}',
                                        color: estaVencido
                                            ? Colors.redAccent
                                            : porVencer
                                                ? Colors.orange
                                                : subtitleColor,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 7),
                          if (!widget.soloLectura) Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 38,
                                height: 38,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  tooltip: 'Editar',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    color: buttonColor,
                                    size: 21,
                                  ),
                                  onPressed: () {
                                    _mostrarFormulario(
                                      producto: Map<String, dynamic>.from(
                                        producto,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 38,
                                height: 38,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  tooltip: 'Eliminar',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.redAccent,
                                    size: 21,
                                  ),
                                  onPressed: () {
                                    _eliminarProducto(
                                      producto['_id'].toString(),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                )),
        ]))),
      floatingActionButton: widget.soloLectura ? null : FloatingActionButton.extended(
        onPressed: () {
          _mostrarFormulario();
        },
        backgroundColor: buttonColor,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Agregar',
          style: TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }

  Widget _buildInfoPill({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: color,
            size: 14,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2);
  }
}