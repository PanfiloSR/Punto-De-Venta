import 'package:flutter/material.dart';

import '../services/api_service.dart';

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key});

  @override
  State<UsuariosScreen> createState() {
    return _UsuariosScreenState();
  }
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color subtitleColor = Color(0xFF718197);
  static const Color iconColor = Color(0xFFA5A5A5);
  static const Color backgroundColor = Colors.white;

  final ApiService _apiService = ApiService();

  List<dynamic> _usuarios = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarUsuarios();
  }

  // 1. CONSULTA (Read de Usuarios) — contra el backend real
  void _cargarUsuarios() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final datos = await _apiService.obtenerUsuarios();

      if (mounted) {
        setState(() {
          _usuarios = datos;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
      duration: const Duration(seconds: 3),
            content: Text(
              'Error al cargar usuarios: $e',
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

  // 2. MODIFICACIÓN (nombre y rol) de un usuario ya existente
  void _mostrarFormularioUsuario(
    Map<String, dynamic> usuario,
  ) {
    final TextEditingController nameController = TextEditingController(
      text: usuario['name'],
    );

    // role_id llega poblado como objeto {_id, name}
    // por el populate del backend.
    final dynamic roleActual = usuario['role_id'];

    final TextEditingController roleIdController = TextEditingController(
      text: roleActual is Map
          ? roleActual['_id']?.toString() ?? ''
          : roleActual?.toString() ?? '',
    );

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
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
                child: const Icon(
                  Icons.manage_accounts_outlined,
                  color: buttonColor,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Modificar usuario',
                  style: TextStyle(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  cursorColor: buttonColor,
                  decoration: _inputDecoration(
                    label: 'Nombre completo',
                    hint: 'Nombre del usuario',
                    icon: Icons.person_outline_rounded,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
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
                      const Icon(
                        Icons.email_outlined,
                        color: iconColor,
                        size: 21,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Correo electrónico',
                              style: TextStyle(
                                color: subtitleColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              usuario['email']?.toString() ?? '',
                              style: const TextStyle(
                                color: headingColor,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: roleIdController,
                  cursorColor: buttonColor,
                  decoration: _inputDecoration(
                    label: 'ID de rol',
                    hint: 'role_id',
                    icon: Icons.badge_outlined,
                  ),
                ),
              ],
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
              onPressed: () async {
                final Map<String, dynamic> datosUsuario = {
                  'name': nameController.text.trim(),
                  'role_id': roleIdController.text.trim(),
                };

                final bool exito = await _apiService.actualizarUsuario(
                  usuario['_id'].toString(),
                  datosUsuario,
                );

                if (mounted) {
                  Navigator.pop(dialogContext);

                  if (exito) {
                    _cargarUsuarios();

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
      duration: const Duration(seconds: 3),
                        content: Text(
                          '¡Usuario actualizado!',
                        ),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
      duration: const Duration(seconds: 3),
                        content: Text(
                          'Error al actualizar usuario',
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
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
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
          'Control de Usuarios (JWT)',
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
            tooltip: 'Actualizar usuarios',
            onPressed: _cargarUsuarios,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: buttonColor,
              ),
            )
          : _usuarios.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          color: buttonColor,
                          size: 60,
                        ),
                        SizedBox(height: 14),
                        Text(
                          'No hay usuarios registrados todavía.',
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
                    14,
                    20,
                    30,
                  ),
                  itemCount: _usuarios.length,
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
                    final dynamic user = _usuarios[index];

                    final String rolNombre = user['role_id'] is Map
                        ? user['role_id']['name']?.toString() ??
                            'Sin rol asignado'
                        : 'Sin rol asignado';

                    final String nombre =
                        user['name']?.toString() ?? '(sin nombre)';

                    final String email = user['email']?.toString() ?? '';

                    return Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: headingColor.withOpacity(
                              0.035,
                            ),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.person_outline_rounded,
                              color: buttonColor,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nombre,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: headingColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.email_outlined,
                                      color: subtitleColor,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: subtitleColor,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.badge_outlined,
                                      color: subtitleColor,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        'Rol: $rolNombre',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: subtitleColor,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              tooltip: 'Editar usuario',
                              icon: const Icon(
                                Icons.edit_outlined,
                                color: buttonColor,
                                size: 22,
                              ),
                              onPressed: () {
                                _mostrarFormularioUsuario(
                                  Map<String, dynamic>.from(
                                    user,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
