import 'services/avisos_temporales.dart';
import 'dart:convert';
import 'utils/texto_legible.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'utils/producto_identidad.dart';

// Importación del servicio de agitación (Acelerómetro)
import 'services/shake_service.dart';

// Importación de pantallas desde la carpeta screens
import 'screens/login_screen.dart';
import 'screens/productos_screen.dart';
import 'screens/ventas_screen.dart';
import 'screens/proveedores_screen.dart';
import 'screens/historial_ventas_screen.dart';
import 'screens/edicion_rapida_screen.dart';
import 'screens/alertas_screen.dart';
import 'screens/usuarios_screen.dart';
import 'screens/apartados_screen.dart';
import 'screens/cliente_screen.dart';
import 'screens/tienda_publica_screen.dart';
import 'screens/solicitudes_screen.dart';
import 'screens/reportes_screen.dart';
import 'services/caja_pendiente.dart';
import 'screens/busqueda_inteligente_screen.dart';
import 'screens/agente_interno_screen.dart';
import 'screens/catalogo_postgres_screen.dart';
import 'services/cliente_service.dart';
import 'services/api_service.dart';
import 'services/location_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // Colores tomados del diseño anterior
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color containerColor = Color(0xFFE9F1FA);
  static const Color backgroundColor = Colors.white;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'POS Punto de Venta',
      scrollBehavior: const AppScrollBehavior(),
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: backgroundColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: buttonColor,
          primary: buttonColor,
          surface: backgroundColor,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: backgroundColor,
          foregroundColor: headingColor,
          surfaceTintColor: backgroundColor,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: headingColor,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
          iconTheme: IconThemeData(
            color: headingColor,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: buttonColor,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 15,
            ),
            alignment: Alignment.centerLeft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            iconColor: Colors.white,
          ),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: buttonColor,
        ),
      ),

      // Se conserva la pantalla inicial actual.
      home: const _InicioConSesion(),
    );
  }
}

/// Recupera la sesión guardada por Firebase al recargar la aplicación.
/// El rol SIEMPRE se consulta al backend; no se confía en una variable local.

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  };
}

class _InicioConSesion extends StatefulWidget {
  const _InicioConSesion();
  @override State<_InicioConSesion> createState()=>_InicioConSesionState();
}
class _InicioConSesionState extends State<_InicioConSesion> {
  Widget? destino;
  @override void initState(){super.initState();_cargarSesion();}
  Future<void> _cargarSesion() async {
    try {
      final auth=FirebaseAuth.instance;
      await auth.authStateChanges().first;
      if(auth.currentUser==null){if(mounted)setState(()=>destino=const TiendaPublicaScreen());return;}
      final perfil=await ApiService().obtenerMiPerfil();
      final rol=perfil['role_id'] is Map ? '${perfil['role_id']['name']??''}' : '';
      if(mounted) {
        setState(()=>destino=rol.toLowerCase()=='cliente'?const ClienteScreen():
        rol.isNotEmpty?MainMenuScreen(rol:rol):const TiendaPublicaScreen());
      }
    } catch (_) {
      if(mounted) {
        setState(()=>destino=FirebaseAuth.instance.currentUser==null?const TiendaPublicaScreen():Scaffold(
        appBar:AppBar(title:const Text('Reanudando sesión')),
        body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Tu cuenta sigue iniciada, pero no se pudo consultar el perfil en el servidor.'),
          FilledButton(onPressed:(){setState(()=>destino=null);_cargarSesion();},child:const Text('Reintentar')),
        ]))));
      }
    }
  }
  @override Widget build(BuildContext context)=>destino??const Scaffold(body:Center(child:CircularProgressIndicator()));
}

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key, required this.rol});

  final String rol;

  @override
  State<MainMenuScreen> createState() {
    return _MainMenuScreenState();
  }
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  // Controla si el FAB principal está expandido mostrando los mini-FABs
  // de "volver", "enlace a pantallas" y "salir".
  bool _fabExpanded = false;
  bool get _androidNativo => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _buscarHome = TextEditingController();
  final _catalogoApi=ClienteService();
  List<Map<String,dynamic>> _productosHome=[];
  List<Map<String,dynamic>> _categoriasHome=[];
  List<Map<String,dynamic>> _masVendidosHome=[];
  int? _categoriaHome;
  bool _cuadriculaHome=true;
  final ScrollController _masVendidosScroll = ScrollController();
  @override void didChangeDependencies(){super.didChangeDependencies();}
  int _consultaHome = 0;
  Future<void> _cargarHome() async {
    final consulta = ++_consultaHome;
    try{
      final p=await _catalogoApi.catalogoPublico(categoria:_categoriaHome,buscar:_buscarHome.text);
      final c=await _catalogoApi.categoriasPublicas();
      final d=await _catalogoApi.destacados();
      if(mounted && consulta == _consultaHome)setState((){_productosHome=p;_categoriasHome=c;_masVendidosHome=d;});
    }catch(_){ /* El menú sigue disponible aunque la búsqueda esté desconectada. */ }
  }


  String get _rol => widget.rol.trim().toLowerCase();
  bool get _esAdmin => _rol == 'administrador' || _rol == 'superadministrador';
  bool get _puedeVender => _esAdmin || _rol == 'vendedor' || _rol == 'empleado';
  bool get _esCliente => _rol == 'cliente';
  bool get _puedeConsultar => _esAdmin || _puedeVender || _rol == 'consultor';

  @override
  void initState() {
    super.initState();
    _cargarHome();
    // Recuperar el borrador de caja después de recargar Chrome.
    CajaPendiente.restaurar();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ShakeService.startListening(context);
      }
    });
  }

  @override
  void dispose() {
    ShakeService.stopListening();
    _buscarHome.dispose();
    _masVendidosScroll.dispose();
    super.dispose();
  }

  bool _configurandoUbicacion = false;

  Future<void> _configurarEstadoGeocerca() async {
    if (!_esAdmin || _configurandoUbicacion) return;
    setState(() => _configurandoUbicacion = true);
    try {
      final actual = await LocationService.geocercaHabilitada();
      if (!mounted) return;
      final nuevo = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Comprobación GPS de ventas'),
        content: Text(actual ? 'La comprobación está activada. Si la desactivas, todos los vendedores podrán cobrar sin GPS.' : 'La comprobación está desactivada. Al activarla se exigirá nuevamente la ubicación en Android.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, !actual), child: Text(actual ? 'Desactivar GPS' : 'Activar GPS'))],
      ));
      if (!mounted || nuevo == null) return;
      await LocationService.cambiarEstadoGeocerca(nuevo);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(nuevo ? 'Comprobación GPS activada.' : 'Comprobación GPS desactivada.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(LocationService.mensajeError(e))));
    } finally {
      if (mounted) setState(() => _configurandoUbicacion = false);
    }
  }

  Future<void> _configurarUbicacionVentas() async {
    if (!_androidNativo || !_esAdmin || _configurandoUbicacion) return;
    setState(() => _configurandoUbicacion = true);
    try {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Obteniendo ubicación GPS...')));
      final evidencia = await LocationService.capturarUbicacion();
      if (!mounted) return;
      final lat = (evidencia['latitude'] as num).toStringAsFixed(6);
      final lon = (evidencia['longitude'] as num).toStringAsFixed(6);
      final precision = (evidencia['accuracy'] as num).toStringAsFixed(1);
      final confirmar = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Ubicación de ventas'),
        content: Text('Latitud: $lat\nLongitud: $lon\nPrecisión: $precision m\n\nEsta ubicación sustituirá la anterior para todos los vendedores. Se permitirán cobros en un radio de 100 metros.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar ubicación'))],
      ));
      if (!mounted || confirmar != true) return;
      await LocationService.guardarUbicacion(evidencia);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ubicación de ventas actualizada correctamente.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(LocationService.mensajeError(e))));
    } finally {
      if (mounted) setState(() => _configurandoUbicacion = false);
    }
  }

  Future<void> _cerrarSesion() async {
    setState(() => _fabExpanded = false);
    ShakeService.stopListening();
    CajaPendiente.limpiar();
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (BuildContext context) {
          return const TiendaPublicaScreen();
        },
      ),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(toolbarHeight: 64, titleSpacing: 0,
        title: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1300),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              if (!_androidNativo && MediaQuery.sizeOf(context).width > 540) ...[
                const CircleAvatar(radius: 19, backgroundColor: MyApp.buttonColor,
                  child: Icon(Icons.storefront_rounded, color: Colors.white, size: 23)),
                const SizedBox(width: 10),
                const Text('Punto de Venta', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(width: 16),
              ],
              Expanded(child: _busquedaHome()),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Mi perfil', icon: const Icon(Icons.account_circle_outlined),
                onSelected: (v) {
                  if (v == 'venta' && _puedeVender) _abrirCaja();
                  if (v == 'ubicacion') _configurarUbicacionVentas();
                  if (v == 'estadoGeocerca') _configurarEstadoGeocerca();
                  if (v == 'salir') _cerrarSesion();
                },
                itemBuilder: (_) => [
                  if (_puedeVender) const PopupMenuItem(value: 'venta',
                    child: ListTile(leading: Icon(Icons.point_of_sale_outlined), title: Text('Ir a venta'))),
                  if (_esAdmin) PopupMenuItem(value: 'estadoGeocerca', enabled: !_configurandoUbicacion,
                    child: const ListTile(leading: Icon(Icons.location_off_outlined), title: Text('Comprobación GPS de ventas'))),
                  if (_androidNativo && _esAdmin) PopupMenuItem(value: 'ubicacion', enabled: !_configurandoUbicacion,
                    child: const ListTile(leading: Icon(Icons.my_location), title: Text('Agregar ubicación actual para ventas'))),
                  const PopupMenuItem(value: 'salir',
                    child: ListTile(leading: Icon(Icons.logout_rounded), title: Text('Cerrar sesión'))),
                ],
              ),
            ]))))),
      body: SafeArea(
        child: Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1300),child:ListView(
          padding: const EdgeInsets.fromLTRB(
            20,
            12,
            20,
            28,
          ),
          children: [
            if (_androidNativo) _buildHeader(),
            if(_buscarHome.text.trim().isNotEmpty)...[const SizedBox(height:12),_resultadosRapidos()],
            const SizedBox(
              height: 26,
            ),
            const Text(
              'Opciones',
              style: TextStyle(
                color: MyApp.headingColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(
              height: 15,
            ),

            // Únicamente se cambió la presentación visual del menú.
            _buildModules(),
            const SizedBox(height:25),
            _catalogoHome(),
          ],
        ))),
      ),
      floatingActionButton: _puedeConsultar ? FloatingActionButton(
        heroTag: 'fab_busqueda_semantica',
        tooltip: 'Búsqueda semántica',
        backgroundColor: MyApp.headingColor,
        onPressed: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => const BusquedaInteligenteScreen())),
        child: const Icon(Icons.auto_awesome, color: Colors.white),
      ) : null,
    );
  }

  // ============================================================
  // FAB DE ACCIONES FLOTANTES: volver / enlace a pantallas / salir
  // ============================================================
  Widget _buildSpeedDialFab() {
    final bool puedeVolver = Navigator.canPop(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_fabExpanded) ...[
          if (_puedeVender) _miniFab(
            heroTag: 'fab_ir_ventas',
            icon: Icons.point_of_sale_outlined,
            label: 'Ir a Ventas',
            onTap: () {
              setState(() => _fabExpanded = false);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (BuildContext context) => const VentasScreen(),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          if (puedeVolver) ...[
            _miniFab(
              heroTag: 'fab_volver',
              icon: Icons.arrow_back_rounded,
              label: 'Volver',
              onTap: () {
                setState(() => _fabExpanded = false);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: 12),
          ],
          _miniFab(
            heroTag: 'fab_salir',
            icon: Icons.logout_rounded,
            label: 'Salir',
            color: Colors.redAccent,
            onTap: _cerrarSesion,
          ),
          const SizedBox(height: 12),
        ],
        FloatingActionButton(
          heroTag: 'fab_principal',
          backgroundColor: MyApp.headingColor,
          onPressed: () {
            setState(() => _fabExpanded = !_fabExpanded);
          },
          child: Icon(
            _fabExpanded ? Icons.close_rounded : Icons.menu_rounded,
          ),
        ),
      ],
    );
  }

  Widget _miniFab({
    required String heroTag,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = MyApp.buttonColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 6,
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: MyApp.headingColor,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: 10),
        FloatingActionButton.small(
          heroTag: heroTag,
          backgroundColor: color,
          onPressed: onTap,
          child: Icon(icon, color: Colors.white),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 14,vertical: 10),
      decoration: BoxDecoration(color:MyApp.containerColor,borderRadius:BorderRadius.circular(16)),
      child: const Row(children:[
        CircleAvatar(radius:22,backgroundColor:MyApp.buttonColor,
          child:Icon(Icons.storefront_rounded,color:Colors.white,size:26)),
        SizedBox(width:12),Expanded(child:Text('Punto de Venta',
          maxLines:1,style:TextStyle(color:MyApp.headingColor,fontSize:19,fontWeight:FontWeight.w800))),
      ]),
    );
  }

  Widget _fotoHome(Map<String,dynamic> p){
    final v='${p['image']??''}';
    const placeholder=Icon(Icons.inventory_2_outlined,color:MyApp.buttonColor,size:32);
    if(v.startsWith('https://'))return Image.network(v,width:58,height:58,fit:BoxFit.contain,errorBuilder:(_,__,___)=>placeholder);
    if(v.startsWith('data:image/')){
      try{return Image.memory(base64Decode(v.substring(v.indexOf(',')+1)),width:58,height:58,fit:BoxFit.contain,errorBuilder:(_,__,___)=>placeholder);}
      catch(_){return placeholder;}
    }
    return placeholder;
  }
  void _detalleHome(Map<String,dynamic> p) {
    int cantidad = 1;
    final stock = double.tryParse('${p['stock'] ?? 0}') ?? 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, actualizar) => FractionallySizedBox(
          widthFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20,
                  MediaQuery.viewInsetsOf(context).bottom + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: _fotoHome(p)),
                    const SizedBox(height: 12),
                    Text(textoLegible(p['name']),
                      style: const TextStyle(fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: MyApp.headingColor)),
                    const SizedBox(height: 6),
                    Text('Marca: ${textoLegible(p['brand']).isEmpty ? 'Sin marca' : textoLegible(p['brand'])}',
                        style: const TextStyle(fontSize: 14)),
                    Text('Categoría: ${textoLegible(p['categoria'])}',
                        style: const TextStyle(fontSize: 14)),
                    if (textoLegible(p['description']).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(textoLegible(p['description'])),
                    ],
                    const SizedBox(height: 14),
                    Wrap(spacing: 16, runSpacing: 8, children: [
                      Text('Precio: \$${p['sale_price']}',
                        style: const TextStyle(fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: MyApp.headingColor)),
                      Text('Stock: ${p['stock']}',
                        style: const TextStyle(fontSize: 15)),
                    ]),
                    if (_puedeVender) ...[
                      const SizedBox(height: 18),
                      LayoutBuilder(builder: (context, c) {
                        final controles = Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.outlined(
                              tooltip: 'Disminuir cantidad',
                              onPressed: cantidad > 1
                                  ? () => actualizar(() => cantidad--)
                                  : null,
                              icon: const Icon(Icons.remove)),
                            SizedBox(width: 44,
                              child: Text('$cantidad', textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 18,
                                  fontWeight: FontWeight.bold))),
                            IconButton.outlined(
                              tooltip: 'Incrementar cantidad',
                              onPressed: cantidad < stock
                                  ? () => actualizar(() => cantidad++)
                                  : null,
                              icon: const Icon(Icons.add)),
                          ],
                        );
                        final agregar = FilledButton.icon(
                          onPressed: stock >= cantidad ? () {
                            Navigator.pop(context);
                            _productoAVenta(p, cantidad: cantidad);
                          } : null,
                          icon: const Icon(Icons.add_shopping_cart),
                          label: const Text('Añadir a venta'),
                        );
                        if (c.maxWidth < 390) {
                          return Column(children: [
                            controles,
                            const SizedBox(height: 10),
                            SizedBox(width: double.infinity, child: agregar),
                          ]);
                        }
                        return Row(children: [
                          controles, const SizedBox(width: 10),
                          Expanded(child: agregar),
                        ]);
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _productoAVenta(Map<String,dynamic> p, {int cantidad = 1}) {
    if (!_puedeVender) return;
    final id = productoId(p);
    if (id == null) return;
    final libres = double.tryParse('${p['stock'] ?? 0}') ?? 0;
    final enCuenta = CajaPendiente.snapshot()[id] ?? 0;
    if (libres < enCuenta + cantidad) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        duration: Duration(seconds: 3),
        content: Text('No hay existencias suficientes para esa cantidad.')));
      return;
    }
    CajaPendiente.agregar(id, cantidad: cantidad.toDouble());
    setState(() {});
    mostrarAvisoTemporal(context, SnackBar(
      duration: const Duration(seconds: 3),
      content: Text('$cantidad × ${textoLegible(p['name'])} añadido a la cuenta.'),
      action: SnackBarAction(label: 'VER CUENTA', onPressed: _abrirCaja),
    ));
  }

  void _abrirCaja() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const VentasScreen()))
        .then((_) { if (mounted) setState(() {}); });
  }

  Widget _busquedaHome() => Row(children:[
    Expanded(child:TextField(controller:_buscarHome,textInputAction:TextInputAction.search,
      onChanged:(_)=>_cargarHome(),
    onSubmitted:(_)=>_cargarHome(),decoration:InputDecoration(
        hintText:'Buscar productos',prefixIcon:const Icon(Icons.search),
        suffixIcon:IconButton(onPressed:_cargarHome,icon:const Icon(Icons.arrow_forward)),
        filled:true,fillColor:MyApp.containerColor,
        border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide.none)))),
    if(_puedeVender)...[
      const SizedBox(width:8),
      IconButton.filledTonal(tooltip:'Abrir cuenta de venta',icon:const Icon(Icons.shopping_cart_checkout),onPressed:_abrirCaja),
],
  ]);
  Widget _resultadosRapidos(){
    if(_productosHome.isEmpty)return const Text('No hay coincidencias.',style:TextStyle(color:MyApp.headingColor));
    return Card(color:MyApp.containerColor,child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Resultados · Toca + para añadir a una venta',style:TextStyle(fontWeight:FontWeight.bold,color:MyApp.headingColor)),
      ..._productosHome.take(5).map((p)=>ListTile(dense:true,
        leading:SizedBox(width:45,child:_fotoHome(p)),
        title:Text(textoLegible(p['name']),maxLines:1,overflow:TextOverflow.ellipsis),
        subtitle:Text('Precio: \$${p['sale_price']} · Disponibles: ${p['stock']}'),
        trailing:_puedeVender?IconButton(onPressed:()=>_productoAVenta(p),tooltip:'Añadir a venta',icon:const Icon(Icons.add_shopping_cart,color:MyApp.buttonColor)):null,
        onTap:()=>_detalleHome(p),
      )),
    ])));
  }

  Widget _fotoTarjetaHome(Map<String,dynamic> p){
    final v='${p['image']??''}';
    const error=Center(child:Icon(Icons.shopping_basket_outlined,color:MyApp.buttonColor,size:58));
    if(v.startsWith('https://'))return Image.network(v,width:double.infinity,height:145,fit:BoxFit.contain,errorBuilder:(_,__,___)=>error);
    if(v.startsWith('data:image/')){
      try{return Image.memory(base64Decode(v.split(',').last),width:double.infinity,height:145,fit:BoxFit.contain,errorBuilder:(_,__,___)=>error);}catch(_){return error;}
    }
    return error;
  }
  Widget _tarjetaHome(Map<String,dynamic> p, double ancho) {
    final marca = textoLegible(p['brand']);
    final categoria = textoLegible(p['categoria']);
    final stock = double.tryParse('${p['stock'] ?? 0}') ?? 0;
    return SizedBox(width: ancho, height: 344,
      child: Card(
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        color: MyApp.containerColor,
        child: InkWell(
          onTap: () => _detalleHome(p),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 146, width: double.infinity,
                  child: ColoredBox(color: Colors.white,
                    child: _fotoTarjetaHome(p))),
                const SizedBox(height: 8),
                Text(textoLegible(p['name']), maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: MyApp.headingColor,
                    fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Marca: ${marca.isEmpty ? 'Sin marca' : marca}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
                Text('Categoría: $categoria', maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
                const Spacer(),
                Row(children: [
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('\$${p['sale_price']}',
                        style: const TextStyle(
                          color: MyApp.headingColor, fontSize: 19,
                          fontWeight: FontWeight.bold)),
                      Text(stock > 0 ? 'Disponible' : 'Agotado',
                        style: const TextStyle(fontSize: 11)),
                    ],
                  )),
                  if (_puedeVender) IconButton.filledTonal(
                    tooltip: 'Elegir cantidad y añadir',
                    onPressed: () => _detalleHome(p),
                    icon: const Icon(Icons.add_shopping_cart),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Widget _catalogoHome(){
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Categorías',style:TextStyle(color:MyApp.headingColor,fontWeight:FontWeight.bold,fontSize:21)),
      const SizedBox(height:8),Wrap(spacing:6,runSpacing:5,children:[
        ChoiceChip(label:const Text('Todas'),selected:_categoriaHome==null,onSelected:(_){setState(()=>_categoriaHome=null);_cargarHome();}),
        ..._categoriasHome.map((c)=>ChoiceChip(label:Text(textoLegible(c['nombre'])),selected:_categoriaHome==c['id'],onSelected:(_){setState(()=>_categoriaHome=c['id'] as int);_cargarHome();})),
      ]),
      const SizedBox(height:18),Row(children:[const Expanded(child:Text('Productos',style:TextStyle(color:MyApp.headingColor,fontWeight:FontWeight.bold,fontSize:21))),
        IconButton(tooltip:'Vista lista',onPressed:()=>setState(()=>_cuadriculaHome=false),icon:Icon(Icons.view_list,color:!_cuadriculaHome?MyApp.buttonColor:MyApp.headingColor)),
        IconButton(tooltip:'Vista cuadrícula',onPressed:()=>setState(()=>_cuadriculaHome=true),icon:Icon(Icons.grid_view,color:_cuadriculaHome?MyApp.buttonColor:MyApp.headingColor)),
      ]),
      LayoutBuilder(builder:(context,c){
        if(!_cuadriculaHome) {
          return Column(children:_productosHome.take(20).map((p)=>Card(color:MyApp.containerColor,child:ListTile(
          leading:SizedBox(width:58,child:_fotoHome(p)),title:Text(textoLegible(p['name'])),subtitle:Text('Marca: ${textoLegible(p['brand'])} · Categoría: ${textoLegible(p['categoria'])} · \$${p['sale_price']}'),
          trailing:_puedeVender?IconButton(onPressed:()=>_productoAVenta(p),tooltip:'Añadir a venta',icon:const Icon(Icons.add_shopping_cart,color:MyApp.buttonColor)):null,
          onTap:()=>_detalleHome(p)))).toList());
        }
        final cols=((c.maxWidth+10)/280).floor().clamp(1,4).toInt();
        final ancho=(c.maxWidth-(cols-1)*10)/cols;
        return Wrap(spacing:10,runSpacing:10,children:_productosHome.take(20).map((p)=>_tarjetaHome(p,ancho)).toList());
      }),
      if(_masVendidosHome.isNotEmpty)...[
        const SizedBox(height:22),const Text('Más vendidos',style:TextStyle(color:MyApp.headingColor,fontWeight:FontWeight.bold,fontSize:20)),
        const SizedBox(height:6),const Text('Usa la rueda del mouse, arrastra o la barra inferior para recorrer.', style: TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height:8),Scrollbar(
          controller: _masVendidosScroll,
          thumbVisibility: true,
          interactive: true,
          child: Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent && _masVendidosScroll.hasClients) {
                final siguiente = (_masVendidosScroll.offset + signal.scrollDelta.dy)
                    .clamp(0.0, _masVendidosScroll.position.maxScrollExtent).toDouble();
                _masVendidosScroll.jumpTo(siguiente);
              }
            },
            child: SizedBox(
              height: 360,
              child: ListView(
                controller: _masVendidosScroll,
                scrollDirection: Axis.horizontal,
                children: _masVendidosHome.map((p)=>Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _tarjetaHome(p,245),
                )).toList(),
              ),
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _buildModules() {
    return LayoutBuilder(
      builder: (
        BuildContext context,
        BoxConstraints constraints,
      ) {
        final int columns = _androidNativo ? 2 : constraints.maxWidth > 1050
            ? 4
            : constraints.maxWidth > 650
                ? 3
                : constraints.maxWidth > 370
                    ? 2
                    : 1;

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          // Altura suficiente para textos incluso al reducir el navegador.
          childAspectRatio: 1,
          mainAxisExtent: _androidNativo ? null : (constraints.maxWidth > 1050 ? 205 :
              constraints.maxWidth > 650 ? 215 : 225),
          children: [
            if (_puedeVender) _moduleCard(
              title: 'Iniciar venta',
              description: 'Escanea productos y cobra',
              icon: Icons.point_of_sale_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const VentasScreen();
                    },
                  ),
                );
              },
            ),
            if (_puedeVender) _moduleCard(
              title: 'Apartados',
              description: 'Registrar y consultar apartados',
              icon: Icons.shopping_bag_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) => const SolicitudesScreen(tipoInicial: 'Apartado'),
                  ),
                );
              },
            ),
            if (_puedeVender) _moduleCard(
              title: 'Fiados',
              description: 'Cuentas, saldos y cobros pendientes',
              icon: Icons.receipt_long_outlined,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => const SolicitudesScreen(tipoInicial: 'Fiado'))),
            ),
            if (_puedeVender) _moduleCard(
              title: 'Solicitudes de clientes',
              description: 'Autorizar apartados y fiados',
              icon: Icons.assignment_turned_in_outlined,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SolicitudesScreen())),
            ),
            if (_puedeConsultar) _moduleCard(
              title: 'Agente inteligente',
              description: 'Consulta el inventario y reportes autorizados con Groq',
              icon: Icons.smart_toy_outlined,
              onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AgenteInternoScreen())),
            ),
            if (_esAdmin || _rol == 'consultor') _moduleCard(
              title: 'Reportes',
              description: 'Ventas, ingresos y exportar a Excel',
              icon: Icons.bar_chart_rounded,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => const ReportesScreen())),
            ),
            if (_puedeConsultar) _moduleCard(
              title: 'Alertas',
              description: 'Stock bajo y productos por caducar',
              icon: Icons.notifications_active_outlined,
              iconColor: Colors.orange,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const AlertasScreen();
                    },
                  ),
                );
              },
            ),
            if (_puedeConsultar) _moduleCard(
              title: 'Historial',
              description: 'Consulta las ventas realizadas',
              icon: Icons.history_rounded,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const HistorialVentasScreen();
                    },
                  ),
                );
              },
            ),
            if (_puedeConsultar) _moduleCard(
              title: 'Catalogo PostgreSQL',
              description: 'Consultar productos de PostgreSQL (solo lectura)',
              icon: Icons.storage_rounded,
              onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CatalogoPostgresScreen())),
            ),
            if (_puedeConsultar) _moduleCard(
              title: 'Inventario',
              description: 'Productos, precios y existencias',
              icon: Icons.inventory_2_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return ProductosScreen(soloLectura: !_esAdmin);
                    },
                  ),
                );
              },
            ),
            if (_esAdmin) _moduleCard(
              title: 'Edición rápida',
              description: 'Actualiza productos con el escáner',
              icon: Icons.qr_code_scanner_rounded,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const EdicionRapidaScreen();
                    },
                  ),
                );
              },
            ),
            if (_esAdmin) _moduleCard(
              title: 'Proveedores',
              description: 'Consulta y administra contactos',
              icon: Icons.local_shipping_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const ProveedoresScreen();
                    },
                  ),
                );
              },
            ),
            if (_esAdmin) _moduleCard(
              title: 'Usuarios',
              description: 'Administración de perfiles y roles',
              icon: Icons.manage_accounts_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) => const UsuariosScreen(),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _moduleCard({
    required String title,
    required String description,
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = MyApp.buttonColor,
  }) {
    if (_androidNativo) {
      return Material(
        color: MyApp.containerColor,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap, borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Center(child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: 138, child: Column(
                mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 50, height: 50,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                    child: Icon(icon, color: iconColor, size: 30)),
                  const SizedBox(height: 8),
                  Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: MyApp.headingColor, fontSize: 15, fontWeight: FontWeight.w900, height: 1.1)),
                  const SizedBox(height: 4),
                  Text(description, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF718197), fontSize: 11, height: 1.2)),
                ],
              )),
            )),
          ),
        ),
      );
    }
    return Material(
      color: MyApp.containerColor,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: 34,
                ),
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: MyApp.headingColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF718197),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}