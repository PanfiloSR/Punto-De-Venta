import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Catalogo PostgreSQL en modo consulta. NO crea ventas ni modifica existencias.
class CatalogoPostgresScreen extends StatefulWidget {
  const CatalogoPostgresScreen({super.key});
  @override
  State<CatalogoPostgresScreen> createState() => _CatalogoPostgresScreenState();
}

class _CatalogoPostgresScreenState extends State<CatalogoPostgresScreen> {
  final _buscar = TextEditingController();
  List<Map<String, dynamic>> _productos = [];
  bool _cargando = true;
  String _error = '';

  String get _baseUrl {
    const url = String.fromEnvironment('API_BASE_URL');
    if (url.isNotEmpty) return url.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }

  @override
  void initState() { super.initState(); _cargar(); }
  @override
  void dispose() { _buscar.dispose(); super.dispose(); }

  Future<void> _cargar() async {
    if (mounted) setState(() { _cargando = true; _error = ''; });
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) throw StateError('Inicia sesion para consultar el catalogo.');
      final r = await Dio().get('$_baseUrl/api/postgres/catalogo',
        queryParameters: {'q': _buscar.text.trim()},
        options: Options(headers: {'Authorization': 'Bearer $token'}));
      if (mounted) {
        setState(() {
        _productos = (r.data['productos'] as List)
          .map((x) => Map<String, dynamic>.from(x as Map)).toList();
      });
      }
    } catch (e) {
      if (mounted) setState(() { _error = 'No se pudo cargar el catalogo: $e'; });
    } finally {
      if (mounted) setState(() { _cargando = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Catalogo PostgreSQL'), toolbarHeight: 64),
    body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      const Align(alignment: Alignment.centerLeft, child: Text(
        'Consulta de productos · Sin modificar inventario ni ventas',
        style: TextStyle(color: Color(0xFF55677A)))),
      const SizedBox(height: 12),
      TextField(controller: _buscar, onSubmitted: (_) => _cargar(),
        decoration: InputDecoration(hintText: 'Buscar por nombre, marca o codigo',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(onPressed: _cargar, icon: const Icon(Icons.arrow_forward)),
          border: const OutlineInputBorder())),
      const SizedBox(height: 10),
      if (_cargando) const LinearProgressIndicator(),
      if (_error.isNotEmpty) Text(_error, style: const TextStyle(color: Colors.red)),
      if (!_cargando) Align(alignment: Alignment.centerLeft,
        child: Text('${_productos.length} productos encontrados')),
      const SizedBox(height: 8),
      Expanded(child: ListView.builder(itemCount: _productos.length,
        itemBuilder: (context, i) {
          final p = _productos[i];
          return Card(child: ListTile(
            leading: const Icon(Icons.inventory_2_outlined, color: Color(0xFF00C0FF)),
            title: Text('${p['nombre'] ?? ''}'),
            subtitle: Text('${p['marca'] ?? ''} · ${p['categoria'] ?? ''} · Disponibles: ${p['existencias']} ${p['unidad_codigo'] ?? ''}'),
            trailing: Text('\$${p['precio_venta']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ));
        })),
    ])),
  );
}
