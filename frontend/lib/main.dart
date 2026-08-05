import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

// Importación del servicio de agitación (Acelerómetro)
import 'services/shake_service.dart';

// Importación de pantallas desde la carpeta screens
import 'screens/login_screen.dart';
import 'screens/productos_screen.dart';
import 'screens/ventas_screen.dart';
import 'screens/proveedores_screen.dart';
import 'screens/usuarios_screen.dart';
import 'screens/apartados_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Panel Principal',
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.logout_rounded,
            ),
            tooltip: 'Cerrar Sesión',
            onPressed: () {
              // Se conserva la funcionalidad actual.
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
            },
          ),
          const SizedBox(
            width: 8,
          ),
        ],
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

          // Mismo tamaño y proporción del dashboard anterior.
          childAspectRatio: 0.95,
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
            _moduleCard(
              title: 'Apartados y fiados',
              description: 'Consulta operaciones pendientes',
              icon: Icons.bookmark_added_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const ApartadosScreen();
                    },
                  ),
                );
              },
            ),
            _moduleCard(
              title: 'Usuarios',
              description: 'Consulta y administra usuarios',
              icon: Icons.people_alt_outlined,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (BuildContext context) {
                      return const UsuariosScreen();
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
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: 29,
                ),
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: MyApp.headingColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF718197),
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
