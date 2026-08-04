import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/mock_db_service.dart';

class ProveedoresScreen extends StatefulWidget {
  const ProveedoresScreen({super.key});

  @override
  State<ProveedoresScreen> createState() => _ProveedoresScreenState();
}

class _ProveedoresScreenState extends State<ProveedoresScreen> {
  List<dynamic> _proveedores = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarProveedores();
  }

  void _cargarProveedores() {
    setState(() => _isLoading = true);
    try {
      final datos = MockDbService.obtenerProveedores();
      setState(() => _proveedores = List.from(datos));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error al cargar proveedores: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _mostrarFormulario({Map<String, dynamic>? proveedor}) {
    final bool esEditar = proveedor != null;

    final nameController = TextEditingController(text: esEditar ? (proveedor['name'] ?? proveedor['nombre'] ?? '') : '');
    final contactNameController = TextEditingController(text: esEditar ? (proveedor['contact_name'] ?? '') : '');
    final phoneController = TextEditingController(text: esEditar ? (proveedor['phone'] ?? proveedor['telefono'] ?? '') : '');
    final emailController = TextEditingController(text: esEditar ? (proveedor['email'] ?? '') : '');

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(esEditar ? "Editar Proveedor" : "Agregar Proveedor"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la Empresa / Marca*',
                    hintText: 'Ej. Bimbo',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contactNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del Vendedor / Contacto',
                    hintText: 'Ej. Juan Pérez',
                  ),
                ),
                const SizedBox(height: 8),

                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8.0, bottom: 4.0),
                    child: Text(
                      'Contacto (Ingresa Teléfono O Correo)*',
                      style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10), // Limitado a 10 dígitos
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Teléfono (10 dígitos)',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo Electrónico',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancelar"),
            ),
            ElevatedButton(
              onPressed: () {
                final nombre = nameController.text.trim();
                final telefono = phoneController.text.trim();
                final email = emailController.text.trim();

                if (nombre.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('El nombre de la empresa es obligatorio')),
                  );
                  return;
                }

                if (telefono.isEmpty && email.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ingresa al menos un teléfono (10 dígitos) o correo.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }

                if (telefono.isNotEmpty && telefono.length < 10) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('El teléfono debe tener 10 dígitos exactos.')),
                  );
                  return;
                }

                final Map<String, dynamic> datosProveedor = {
                  "name": nombre,
                  "contact_name": contactNameController.text.trim(),
                  "phone": telefono,
                  "email": email,
                };

                if (esEditar) {
                  // Actualizar en MockDb
                  final index = MockDbService.proveedores.indexWhere((p) => p['_id'].toString() == proveedor['_id'].toString());
                  if (index != -1) {
                    datosProveedor['_id'] = proveedor['_id'];
                    datosProveedor['createdAt'] = proveedor['createdAt'];
                    MockDbService.proveedores[index] = datosProveedor;
                  }
                } else {
                  // Guardar nuevo en MockDb
                  MockDbService.agregarProveedor(datosProveedor);
                }

                if (mounted) {
                  Navigator.pop(context);
                  _cargarProveedores();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        esEditar ? '¡Proveedor actualizado!' : '¡Proveedor registrado con éxito!',
                      ),
                    ),
                  );
                }
              },
              child: const Text("Guardar"),
            ),
          ],
        ),
      ),
    );
  }

  void _eliminarProveedor(String id) {
    MockDbService.proveedores.removeWhere((p) => p['_id'].toString() == id);
    _cargarProveedores();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Proveedor eliminado')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Proveedores'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _cargarProveedores),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _proveedores.isEmpty
              ? const Center(child: Text('No hay proveedores registrados.'))
              : ListView.builder(
                  itemCount: _proveedores.length,
                  itemBuilder: (context, index) {
                    final prov = _proveedores[index];
                    final nombreProv = prov['name'] ?? prov['nombre'] ?? 'Sin nombre';
                    final phoneProv = prov['phone'] ?? prov['telefono'] ?? '';

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.business_outlined),
                        ),
                        title: Text(
                          nombreProv,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (prov['contact_name'] != null && prov['contact_name'].toString().isNotEmpty)
                              Text("Contacto: ${prov['contact_name']}"),
                            if (phoneProv.isNotEmpty)
                              Text("Tel: $phoneProv"),
                            if (prov['email'] != null && prov['email'].toString().isNotEmpty)
                              Text("Correo: ${prov['email']}"),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              onPressed: () => _mostrarFormulario(proveedor: prov),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _eliminarProveedor(prov['_id'].toString()),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _mostrarFormulario(),
        child: const Icon(Icons.add),
      ),
    );
  }
}