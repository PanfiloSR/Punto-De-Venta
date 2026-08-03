import 'dart:convert';
import 'package:workmanager/workmanager.dart';
import 'local_db.dart';
import 'api_service.dart';

const String syncTaskName = "syncPendingOperations";

/// Debe estar en el nivel superior del archivo (fuera de cualquier clase)
/// para que Workmanager pueda ejecutarlo en segundo plano.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == syncTaskName) {
      await SyncService().syncNow();
    }
    return Future.value(true);
  });
}

class SyncService {
  final LocalDb _localDb = LocalDb();
  final ApiService _apiService = ApiService();

  Future<void> init() async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      "1",
      syncTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  Future<void> syncNow() async {
    final pendientes = await _localDb.getPendingSync();
    for (final item in pendientes) {
      final payload = jsonDecode(item['payload']);
      bool exito = false;

      if (item['entity'] == 'product' && item['action'] == 'create') {
        exito = await _apiService.crearProducto(payload);
      } else if (item['entity'] == 'product' && item['action'] == 'update') {
        exito = await _apiService.actualizarProducto(payload['_id'], payload);
      }

      if (exito) {
        await _localDb.removeFromQueue(item['id']);
      }
    }

    // Refresca el catálogo local con lo que haya en el servidor
    final remotos = await _apiService.obtenerProductos();
    if (remotos.isNotEmpty) {
      await _localDb.upsertProducts(List<Map<String, dynamic>>.from(remotos));
    }
  }
}