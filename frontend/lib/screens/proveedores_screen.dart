import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';

class ProveedoresScreen extends StatefulWidget {
  const ProveedoresScreen({super.key});

  @override
  State<ProveedoresScreen> createState() {
    return _ProveedoresScreenState();
  }
}

class _ProveedoresScreenState extends State<ProveedoresScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF687A90);
  static const Color backgroundColor = Colors.white;
  bool _vistaCuadricula=false;

  final ApiService _apiService = ApiService();

  List<dynamic> _proveedores = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarProveedores();
  }

  void _cargarProveedores() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final datos = await _apiService.obtenerProveedores();

      setState(() {
        _proveedores = List.from(datos);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
      duration: const Duration(seconds: 3),
            content: Text(
              'Error al cargar proveedores: $e',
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

  void _mostrarFormulario({
    Map<String, dynamic>? proveedor,
  }) {
    final bool esEditar = proveedor != null;

    final TextEditingController nameController = TextEditingController(
      text: esEditar
          ? (proveedor['name'] ?? proveedor['nombre'] ?? '').toString()
          : '',
    );

    final TextEditingController contactNameController = TextEditingController(
      text: esEditar ? (proveedor['contact_name'] ?? '').toString() : '',
    );

    final TextEditingController phoneController = TextEditingController(
      text: esEditar
          ? (proveedor['phone'] ?? proveedor['telefono'] ?? '').toString()
          : '',
    );

    final TextEditingController emailController = TextEditingController(
      text: esEditar ? (proveedor['email'] ?? '').toString() : '',
    );

    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (
            BuildContext context,
            StateSetter setDialogState,
          ) {
            return AlertDialog(
              backgroundColor: backgroundColor,
              surfaceTintColor: backgroundColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              titlePadding: const EdgeInsets.fromLTRB(
                24,
                22,
                24,
                8,
              ),
              contentPadding: const EdgeInsets.fromLTRB(
                24,
                12,
                24,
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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: containerColor,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      esEditar ? Icons.edit_outlined : Icons.business_outlined,
                      color: buttonColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      esEditar ? 'Editar proveedor' : 'Agregar proveedor',
                      style: const TextStyle(
                        color: headingColor,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _campoFormulario(
                      controller: nameController,
                      label: 'Nombre de la empresa / marca*',
                      hint: 'Ej. Bimbo',
                      icon: Icons.business_outlined,
                    ),
                    const SizedBox(height: 13),
                    _campoFormulario(
                      controller: contactNameController,
                      label: 'Nombre del vendedor / contacto',
                      hint: 'Ej. Juan Pérez',
                      icon: Icons.person_outline_rounded,
                    ),
                    const SizedBox(height: 16),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Contacto',
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Ingresa teléfono o correo electrónico.',
                        style: TextStyle(
                          color: subtitleColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: _decoracionCampo(
                        label: 'Teléfono (opcional si dejas correo)',
                        hint: '10 dígitos',
                        icon: Icons.phone_outlined,
                      ),
                    ),
                    const SizedBox(height: 13),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: _decoracionCampo(
                        label: 'Correo (opcional si dejas teléfono)',
                        hint: 'correo@ejemplo.com',
                        icon: Icons.email_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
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
                  onPressed: () async {
                    final String nombre = nameController.text.trim();
                    final String telefono = phoneController.text.trim();
                    final String email = emailController.text.trim();

                    if (nombre.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
      duration: const Duration(seconds: 3),
                          content: Text(
                            'El nombre de la empresa es obligatorio',
                          ),
                        ),
                      );
                      return;
                    }

                    if (telefono.isEmpty && email.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
      duration: const Duration(seconds: 3),
                          content: Text(
                            'Ingresa al menos un teléfono '
                            '(10 dígitos) o correo.',
                          ),
                          backgroundColor: Colors.orange,
                        ),
                      );
                      return;
                    }

                    if (telefono.isNotEmpty && telefono.length < 10) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
      duration: const Duration(seconds: 3),
                          content: Text(
                            'El teléfono debe tener '
                            '10 dígitos exactos.',
                          ),
                        ),
                      );
                      return;
                    }

                    final Map<String, dynamic> datosProveedor = {
                      'name': nombre,
                      'contact_name': contactNameController.text.trim(),
                      'phone': telefono,
                      'email': email,
                    };

                    bool exito;
                    if (esEditar) {
                      exito = await _apiService.actualizarProveedor(
                        proveedor['_id'].toString(),
                        datosProveedor,
                      );
                    } else {
                      exito = await _apiService.crearProveedor(datosProveedor);
                    }

                    if (mounted) {
                      if (exito) {
                        Navigator.pop(context);
                        _cargarProveedores();

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
      duration: const Duration(seconds: 3),
                            content: Text(
                              esEditar
                                  ? '¡Proveedor actualizado!'
                                  : '¡Proveedor registrado con éxito!',
                            ),
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
      duration: const Duration(seconds: 3),
                            content: Text(
                              'Error al guardar en el backend (revisa la consola de Flutter)',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text(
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

  TextField _campoFormulario({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return TextField(
      controller: controller,
      cursorColor: buttonColor,
      decoration: _decoracionCampo(
        label: label,
        hint: hint,
        icon: icon,
      ),
    );
  }

  InputDecoration _decoracionCampo({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(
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
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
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

  void _eliminarProveedor(String id) async {
    bool exito = await _apiService.eliminarProveedor(id);

    if (exito) {
      _cargarProveedores();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('Proveedor eliminado'),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
      duration: const Duration(seconds: 3),
            content: Text('Error al eliminar en el backend'),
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
          'Gestión de Proveedores',
          style: TextStyle(
            color: headingColor,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(tooltip:'Vista lista',onPressed:()=>setState(()=>_vistaCuadricula=false),icon:Icon(Icons.view_list,color:!_vistaCuadricula?buttonColor:headingColor)),
          IconButton(tooltip:'Tarjetas compactas',onPressed:()=>setState(()=>_vistaCuadricula=true),icon:Icon(Icons.grid_view,color:_vistaCuadricula?buttonColor:headingColor)),
          IconButton(
            icon: const Icon(
              Icons.refresh_rounded,
            ),
            tooltip: 'Actualizar proveedores',
            onPressed: _cargarProveedores,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1260),child:_isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: buttonColor,
              ),
            )
          : _proveedores.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_shipping_outlined,
                          color: buttonColor,
                          size: 58,
                        ),
                        SizedBox(height: 14),
                        Text(
                          'No hay proveedores registrados.',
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
              : _vistaCuadricula ? LayoutBuilder(builder:(ctx,c){
                  final count=c.maxWidth>1150?5:c.maxWidth>750?3:c.maxWidth>500?2:1;
                  return GridView.builder(padding:const EdgeInsets.all(15),itemCount:_proveedores.length,
                    gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:count,mainAxisExtent:168,crossAxisSpacing:10,mainAxisSpacing:10),
                    itemBuilder:(ctx,i){
                      final p=Map<String,dynamic>.from(_proveedores[i]);
                      return Card(color:containerColor,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Row(children:[const Icon(Icons.local_shipping_outlined,color:buttonColor,size:28),const Spacer(),IconButton(tooltip:'Editar proveedor',onPressed:()=>_mostrarFormulario(proveedor:p),icon:const Icon(Icons.edit_outlined,color:buttonColor))]),
                        Text('${p['name']??'Proveedor'}',maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold,color:headingColor)),
                        Text('${p['contact_name']??''}',maxLines:1,overflow:TextOverflow.ellipsis),
                        Text('${p['phone']??''}',maxLines:1,overflow:TextOverflow.ellipsis),
                      ])));
                    });
                }) : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    100,
                  ),
                  itemCount: _proveedores.length,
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
                    final dynamic prov = _proveedores[index];

                    final String nombreProv =
                        (prov['name'] ?? prov['nombre'] ?? 'Sin nombre')
                            .toString();

                    final String phoneProv =
                        (prov['phone'] ?? prov['telefono'] ?? '').toString();

                    final String contactName =
                        (prov['contact_name'] ?? '').toString();

                    final String emailProv = (prov['email'] ?? '').toString();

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
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Icon(
                              Icons.business_outlined,
                              color: buttonColor,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nombreProv,
                                  style: const TextStyle(
                                    color: headingColor,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (contactName.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  _datoProveedor(
                                    icon: Icons.person_outline,
                                    texto: 'Contacto: $contactName',
                                  ),
                                ],
                                if (phoneProv.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  _datoProveedor(
                                    icon: Icons.phone_outlined,
                                    texto: 'Tel: $phoneProv',
                                  ),
                                ],
                                if (emailProv.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  _datoProveedor(
                                    icon: Icons.email_outlined,
                                    texto: 'Correo: $emailProv',
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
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
                                      proveedor: Map<String, dynamic>.from(
                                        prov,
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
                                    _eliminarProveedor(
                                      prov['_id'].toString(),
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
                ))),
      floatingActionButton: FloatingActionButton.extended(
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

  Widget _datoProveedor({
    required IconData icon,
    required String texto,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: subtitleColor,
          size: 16,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(
              color: subtitleColor,
              fontSize: 13,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}