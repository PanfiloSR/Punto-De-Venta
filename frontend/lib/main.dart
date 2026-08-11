import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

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
      home: const MainMenuScreen(),
    );
  }
}

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() {
    return _MainMenuScreenState();
  }
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  // Controla si el FAB principal está expandido mostrando los mini-FABs
  // de "volver", "enlace a pantallas" y "salir".
  bool _fabExpanded = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ShakeService.startListening(context);
      }
    });
  }

  @override
  void dispose() {
    ShakeService.stopListening();
    super.dispose();
  }

  void _cerrarSesion() {
    setState(() => _fabExpanded = false);
    ShakeService.stopListening();

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (BuildContext context) {
          return const LoginScreen();
        },
      ),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Panel Principal',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            20,
            12,
            20,
            28,
          ),
          children: [
            _buildHeader(),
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
          ],
        ),
      ),
      floatingActionButton: _buildSpeedDialFab(),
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
          _miniFab(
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
                color: Colors.black.withOpacity(0.08),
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
      padding: const EdgeInsets.all(
        22,
      ),
      decoration: BoxDecoration(
        color: MyApp.containerColor,
        borderRadius: BorderRadius.circular(
          26,
        ),
        boxShadow: [
          BoxShadow(
            color: MyApp.headingColor.withOpacity(
              0.06,
            ),
            blurRadius: 24,
            offset: const Offset(
              0,
              12,
            ),
          ),
        ],
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 29,
            backgroundColor: MyApp.buttonColor,
            child: Icon(
              Icons.storefront_rounded,
              color: Colors.white,
              size: 31,
            ),
          ),
          SizedBox(
            width: 16,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Punto de Venta',
                  style: TextStyle(
                    color: MyApp.headingColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(
                  height: 5,
                ),
                Text(
                  'Selecciona una opción para continuar',
                  style: TextStyle(
                    color: Color(0xFF687386),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModules() {
    return LayoutBuilder(
      builder: (
        BuildContext context,
        BoxConstraints constraints,
      ) {
        final int columns = constraints.maxWidth > 700 ? 4 : 2;

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 0.85,
          children: [
            _moduleCard(
              title: 'Iniciar venta',
              description: 'Registra una venta o agita el teléfono',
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
            _moduleCard(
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
            _moduleCard(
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
            _moduleCard(
              title: 'Inventario',
              description: 'Productos, precios y existencias',
              icon: Icons.inventory_2_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const ProductosScreen();
                    },
                  ),
                );
              },
            ),
            _moduleCard(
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
            _moduleCard(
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
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: 26,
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