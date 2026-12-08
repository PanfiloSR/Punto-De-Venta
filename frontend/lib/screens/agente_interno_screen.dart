import 'dart:async';
import 'dart:typed_data';
import 'package:record/record.dart';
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
    connectTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 30),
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

  final AudioRecorder _grabador = AudioRecorder();
  final BytesBuilder _audio = BytesBuilder(copy: true);
  StreamSubscription<Uint8List>? _audioSub;
  Completer<void>? _audioFin;
  Timer? _limiteVoz;
  bool _grabando = false;
  bool _vozOcupada = false;
  bool _audioError = false;
  // PCM16 mono, 16 kHz: ventanas de 20 ms (320 muestras).
  static const int _muestrasVentana = 320;
  static const int _umbralCuadrado = 450 * 450;
  static const int _ventanasSilencio = 100; // 2 segundos
  int _muestras = 0;
  int _energia = 0;
  int? _bytePendiente;
  int _ventanasVoz = 0;
  int _silencio = 0;
  bool _hablo = false;

  void _reiniciarDetector() {
    _muestras = 0;
    _energia = 0;
    _bytePendiente = null;
    _ventanasVoz = 0;
    _silencio = 0;
    _hablo = false;
  }

  bool _detectarSilencio(Uint8List bloque) {
    for (final byte in bloque) {
      final bajo = _bytePendiente;
      if (bajo == null) {
        _bytePendiente = byte;
        continue;
      }
      _bytePendiente = null;
      final entero = bajo | (byte << 8);
      final muestra = entero >= 32768 ? entero - 65536 : entero;
      _energia += muestra * muestra;
      _muestras++;
      if (_muestras < _muestrasVentana) continue;
      final voz = _energia >= _umbralCuadrado * _muestrasVentana;
      _muestras = 0;
      _energia = 0;
      if (voz) {
        _ventanasVoz++;
        if (_ventanasVoz >= 3) _hablo = true;
        _silencio = 0;
      } else {
        _ventanasVoz = 0;
        if (_hablo && ++_silencio >= _ventanasSilencio) return true;
      }
    }
    return false;
  }

  String _errorConexion(DioException e, String operacion) {
    final status = e.response?.statusCode;
    debugPrint('[Agente/$operacion] destino=$_baseUrl tipo=${e.type.name} HTTP=${status ?? 'sin respuesta'}');
    if (status == 401) return 'Tu sesión no es válida. Vuelve a iniciar sesión.';
    if (status == 403) return 'Tu rol no tiene acceso a este agente.';
    final datos = e.response?.data;
    if (datos is Map) {
      final detalle = datos['error'] ?? datos['detail'];
      if (detalle != null) return 'HTTP $status: $detalle';
    }
    if (status != null) return 'El servidor respondió HTTP $status ($operacion).';
    if (e.type == DioExceptionType.receiveTimeout) return 'El agente tardó demasiado en responder. Revisa FastAPI y Groq.';
    return 'Sin conexión al agente ($operacion, ${e.type.name}). Revisa Node.js y la conexión local.';
  }

  bool get _ocupado => _enviando || _vozOcupada || _grabando;

  void _avisoVoz(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  Future<void> _iniciarVoz() async {
    if (_ocupado) return;
    setState(() => _vozOcupada = true);
    try {
      if (!await _grabador.hasPermission()) {
        _avisoVoz('Autoriza el micrófono para grabar.');
        return;
      }
      if (!mounted) return;
      _audio.clear();
      _reiniciarDetector();
      _audioError = false;
      final fin = Completer<void>();
      _audioFin = fin;
      final stream = await _grabador.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1,
      ));
      if (!mounted) return;
      _audioSub = stream.listen((bloque) {
        final restante = 960000 - _audio.length;
        if (restante > 0) {
          _audio.add(bloque.length <= restante ? bloque : bloque.sublist(0, restante));
        }
        if (_grabando && !_vozOcupada) {
          final silencio = _detectarSilencio(bloque);
          if (silencio || _audio.length >= 960000) {
            unawaited(_detenerVoz(automatico: true));
          }
        }
      }, onError: (Object error) {
        _audioError = true;
        if (!fin.isCompleted) fin.complete();
      }, onDone: () {
        if (!fin.isCompleted) fin.complete();
      });
      setState(() => _grabando = true);
      _limiteVoz = Timer(const Duration(seconds: 30), () => unawaited(_detenerVoz(automatico: true)));
    } catch (_) {
      _avisoVoz('No se pudo iniciar el micrófono.');
    } finally {
      if (mounted) setState(() => _vozOcupada = false);
    }
  }

  Future<void> _detenerVoz({bool automatico = false}) async {
    if (!_grabando || _vozOcupada) return;
    _limiteVoz?.cancel();
    String? preguntaVoz;
    setState(() { _grabando = false; _vozOcupada = true; });
    try {
      await _grabador.stop();
      await _audioFin?.future.timeout(const Duration(seconds: 2), onTimeout: () {});
      await _audioSub?.cancel();
      final bytes = _audio.takeBytes();
      if (_audioError || bytes.length < 1600) {
        _avisoVoz('No se capturó audio suficiente. Intenta nuevamente.');
        return;
      }
      if (automatico && !_hablo) {
        _avisoVoz('No se detectó voz. Intenta nuevamente.');
        return;
      }
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) {
        _avisoVoz('Inicia sesión para usar el micrófono.');
        return;
      }
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '$_baseUrl/api/agente/voz',
        data: Stream<Uint8List>.value(bytes),
        options: Options(contentType: 'application/octet-stream', headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          if (!kIsWeb) 'Content-Length': bytes.length.toString(),
        }),
      );
      final texto = respuesta.data?['texto']?.toString().trim() ?? '';
      if (!mounted) return;
      if (texto.isEmpty) { _avisoVoz('No se reconocieron palabras.'); return; }
      if (texto.length < 3) {
        _avisoVoz('No se reconoció una pregunta suficiente.');
        return;
      }
      preguntaVoz = texto;
    } on DioException catch (e) {
      _avisoVoz(_errorConexion(e, 'voz'));
    } catch (_) {
      _avisoVoz('No se pudo transcribir el audio.');
    } finally {
      await _audioSub?.cancel();
      _audioSub = null;
      if (mounted) setState(() => _vozOcupada = false);
    }
    // Enviar solo después de liberar el bloqueo de transcripción.
    // Un borrador escrito previamente no forma parte de la pregunta de voz.
    if (mounted && preguntaVoz != null) {
      await _enviar(preguntaVoz, true);
    }
  }

  String get _baseUrl {
    const definida = String.fromEnvironment('API_BASE_URL');
    if (definida.isNotEmpty) return definida.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) return 'http://localhost:3000';
    return 'https://puntodeventabackend.onrender.com';
  }

  @override
  void dispose() {
    _limiteVoz?.cancel();
    unawaited(_audioSub?.cancel() ?? Future<void>.value());
    unawaited(_grabador.dispose());
    _pregunta.dispose();
    _scroll.dispose();
    _dio.close();
    super.dispose();
  }

  Future<void> _enviar([String? sugerida, bool conservarBorrador = false]) async {
    if (_ocupado) return;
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
      if (!conservarBorrador) _pregunta.clear();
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
        options: Options(contentType: Headers.jsonContentType, headers: {
          'Authorization': 'Bearer $token', 'Accept': 'application/json',
        }),
      );
      final datos = respuesta.data ?? {};
      final textoRespuesta =
          (datos['respuesta'] ?? 'El agente no devolvió una respuesta.')
              .toString();
      if (mounted) {
        setState(() => _mensajes.add((usuario: false, texto: textoRespuesta)));
      }
    } on DioException catch (e) {
      final detalle = _errorConexion(e, 'pregunta');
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
                        onPressed: _ocupado
                            ? null
                            : () => _enviar(
                                '¿Cuánto arroz blanco hay disponible?')),
                    ActionChip(
                        label: const Text('Stock bajo'),
                        onPressed: _ocupado
                            ? null
                            : () => _enviar(
                                '¿Qué productos tienen pocas existencias?')),
                    ActionChip(
                        label: const Text('Ventas últimos 7 días'),
                        onPressed: _ocupado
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
                  if (_enviando || _vozOcupada) const LinearProgressIndicator(minHeight: 2),
                  if (_grabando) const Text('Escuchando... se enviará al guardar silencio (2 s).'),
                  if (_vozOcupada && !_grabando) const Text('Preparando o transcribiendo audio...'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: TextField(
                      controller: _pregunta,
                      enabled: !_ocupado,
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
                    IconButton(
                      tooltip: _grabando ? 'Detener grabación' : 'Grabar pregunta',
                      onPressed: _enviando || _vozOcupada ? null : (_grabando ? () => _detenerVoz() : _iniciarVoz),
                      icon: Icon(_grabando ? Icons.stop_circle : Icons.mic, color: _grabando ? Colors.red : azul),
                    ),
                    IconButton.filled(
                      tooltip: 'Enviar',
                      onPressed: _ocupado ? null : () => _enviar(),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ]),
                ]))),
      )),
    );
  }
}
