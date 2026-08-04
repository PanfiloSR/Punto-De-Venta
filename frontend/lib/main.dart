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
import 'screens/alertas_screen.dart'; // 👈 PANTALLA DE ALERTAS AGREGADA

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'POS Punto de Venta',
      theme: ThemeData(useMaterial3: true),
      home: const MainMenuScreen(),
    );
  }
}

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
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
        title: const Text('Panel Principal'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar Sesión',
            onPressed: () {
              ShakeService.stopListening();

              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          ElevatedButton.icon(
            icon: const Icon(Icons.point_of_sale),
            label: const Text('Iniciar Venta (O Agita el teléfono)'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const VentasScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          // ⚠️ NUEVO BOTÓN DE ALERTAS ⚠️
          ElevatedButton.icon(
            icon: const Icon(Icons.notifications_active, color: Colors.orange),
            label: const Text('Alertas (Stock Bajo / Caducidad)'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AlertasScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.history),
            label: const Text('Historial de Ventas'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistorialVentasScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.inventory),
            label: const Text('Inventario / Productos'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProductosScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Edición Rápida por Escáner'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EdicionRapidaScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.local_shipping),
            label: const Text('Proveedores'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProveedoresScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.bookmark_added),
            label: const Text('Apartados y Fiados'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ApartadosScreen()),
              );
            },
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            icon: const Icon(Icons.people),
            label: const Text('Usuarios'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const UsuariosScreen()),
              );
            },
          ),
        ],
      ),
    );
  }
}