import 'package:flutter/material.dart';
import '../services/api_service.dart';

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key});

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _usuarios = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarUsuarios();
  }

  // 1. CONSULTA (Read de Usuarios) — ahora contra el backend real
  void _cargarUsuarios() async {
    setState(() => _isLoading = true);
    try {
      final datos = await _apiService.obtenerUsuarios();
      setState(() => _usuarios = datos);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Error al cargar usuarios: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 2. MODIFICACIÓN (nombre y rol) de un usuario ya existente
  void _mostrarFormularioUsuario(Map<String, dynamic> usuario) {
    final nameController = TextEditingController(text: usuario['name']);

    // role_id llega poblado como objeto {_id, name} por el populate del backend
    final roleActual = usuario['role_id'];
    final roleIdController = TextEditingController(
      text: roleActual is Map ? roleActual['_id'] : roleActual?.toString() ?? '',
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Modificar Usuario"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Nombre Completo'),
            ),
            Text(
              "Correo: ${usuario['email']} (no editable aquí)",
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: roleIdController,
              decoration: const InputDecoration(
                labelText: 'ID de Rol (role_id)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancelar"),
          ),
          ElevatedButton(
            onPressed: () async {
              final Map<String, dynamic> datosUsuario = {
                "name": nameController.text.trim(),
                "role_id": roleIdController.text.trim(),
              };

              final exito = await _apiService.actualizarUsuario(
                usuario['_id'].toString(),
                datosUsuario,
              );

              if (mounted) {
                Navigator.pop(context);
                if (exito) {
                  _cargarUsuarios();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('¡Usuario actualizado!')),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Error al actualizar usuario')),
                  );
                }
              }
            },
            child: const Text("Guardar"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de Usuarios (JWT)'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _cargarUsuarios),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _usuarios.isEmpty
              ? const Center(child: Text('No hay usuarios registrados todavía.'))
              : ListView.builder(
                  itemCount: _usuarios.length,
                  itemBuilder: (context, index) {
                    final user = _usuarios[index];
                    final rolNombre = (user['role_id'] is Map)
                        ? user['role_id']['name']
                        : 'Sin rol asignado';

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(
                          user['name'] ?? '(sin nombre)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text("${user['email']}\nRol: $rolNombre"),
                        isThreeLine: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () => _mostrarFormularioUsuario(user),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}