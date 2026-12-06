import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Solo la ruta autenticada de Node.js; nunca expone INTERNAL_API_KEY.
class AgenteInternoScreen extends StatefulWidget {
  const AgenteInternoScreen({super.key});
  @override
  State<AgenteInternoScreen> createState() => _AgenteInternoScreenState();
}

class _AgenteInternoScreenState extends State<AgenteInternoScreen> {
  final TextEditingController _pregunta = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 65),
  ));
  final List<({bool usuario, String texto})> _mensajes = [
    (
      usuario: false,
      texto:
          'Pregunta por existencias, productos con poco stock o reportes permitidos para tu rol.'
    ),
  ];
  bool _enviando = false;

  String get _baseUrl {
    const definida = String.fromEnvironment('API_BASE_URL');
    if (definida.isNotEmpty) return definida.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }

  @override
  void dispose() {
    _pregunta.dispose();
    _scroll.dispose();
    _dio.close();
    super.dispose();
  }

  Future<void> _enviar([String? sugerida]) async {
    if (_enviando) return;
    final texto = (sugerida ?? _pregunta.text).trim();
    if (texto.length < 3) return;
    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      setState(() => _mensajes.add((
            usuario: false,
            texto: 'Inicia sesión para usar el agente interno.'
          )));
      return;
    }
    setState(() {
      _mensajes.add((usuario: true, texto: texto));
      _pregunta.clear();
      _enviando = true;
    });
    try {
      final token = await usuario.getIdToken();
      if (token == null) {
        throw StateError('No se pudo obtener el token de sesión.');
      }
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '$_baseUrl/api/agente',
        data: {'pregunta': texto},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final datos = respuesta.data ?? {};
      final textoRespuesta =
          (datos['respuesta'] ?? 'El agente no devolvió una respuesta.')
              .toString();
      if (mounted) {
        setState(() => _mensajes.add((usuario: false, texto: textoRespuesta)));
      }
    } on DioException catch (e) {
      final contenido = e.response?.data;
      String detalle =
          'No se pudo consultar al agente. Revisa Node.js y FastAPI.';
      if (contenido is Map) {
        detalle =
            (contenido['error'] ?? contenido['detail'] ?? detalle).toString();
      }
      if (e.response?.statusCode == 401) {
        detalle = 'Tu sesión no es válida. Vuelve a iniciar sesión.';
      }
      if (e.response?.statusCode == 403) {
        detalle = 'Tu rol no tiene acceso a este agente.';
      }
      if (mounted) {
        setState(() => _mensajes.add((usuario: false, texto: detalle)));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _mensajes.add((
              usuario: false,
              texto: 'Ocurrió un error al consultar el agente.'
            )));
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(_scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const azul = Color(0xFF002254);
    return Scaffold(
      appBar: AppBar(title: const Text('Agente inteligente')),
      body: SafeArea(
          child: Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ActionChip(
                        label: const Text('Consultar arroz'),
                        onPressed: _enviando
                            ? null
                            : () => _enviar(
                                '¿Cuánto arroz blanco hay disponible?')),
                    ActionChip(
                        label: const Text('Stock bajo'),
                        onPressed: _enviando
                            ? null
                            : () => _enviar(
                                '¿Qué productos tienen pocas existencias?')),
                    ActionChip(
                        label: const Text('Ventas últimos 7 días'),
                        onPressed: _enviando
                            ? null
                            : () => _enviar(
                                'Resume las ventas de los últimos 7 días')),
                  ]),
                  const SizedBox(height: 10),
                  Expanded(
                      child: ListView.builder(
                    controller: _scroll,
                    itemCount: _mensajes.length,
                    itemBuilder: (context, i) {
                      final mensaje = _mensajes[i];
                      return Align(
                          alignment: mensaje.usuario
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 650),
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: mensaje.usuario
                                  ? azul
                                  : const Color(0xFFE9F1FA),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: SelectableText(mensaje.texto,
                                style: TextStyle(
                                    color:
                                        mensaje.usuario ? Colors.white : azul)),
                          ));
                    },
                  )),
                  if (_enviando) const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: TextField(
                      controller: _pregunta,
                      enabled: !_enviando,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _enviar(),
                      decoration: InputDecoration(
                        hintText: 'Pregunta sobre inventario o ventas...',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    )),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Enviar',
                      onPressed: _enviando ? null : () => _enviar(),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ]),
                ]))),
      )),
    );
  }
}
