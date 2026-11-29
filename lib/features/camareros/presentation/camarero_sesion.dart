import 'package:flutter/foundation.dart';

import '../../../core/di/injection_container.dart';
import '../../../core/network/api_client.dart';

/// Identidad del camarero en la sesión web (no afecta Android nativo).
class CamareroSesion {
  CamareroSesion._();

  static String? id;
  static String? nombre;

  static bool get haySesion => nombre != null && nombre!.isNotEmpty;

  /// Nombre al crear pedidos; sin sesión se mantiene el fallback actual ('Mesero').
  static String nombreParaPedido({String fallback = 'Mesero'}) =>
      haySesion ? nombre! : fallback;

  static Future<void> cargarDesdeApi() async {
    if (!kIsWeb) return;
    try {
      if (!sl.isRegistered<ApiClient>()) return;
      final data = await sl<ApiClient>().obtenerSesionCamarero();
      if (data == null) {
        id = null;
        nombre = null;
        return;
      }
      id = data['id'] as String?;
      nombre = data['nombre'] as String?;
    } catch (e) {
      debugPrint('CamareroSesion: no se pudo cargar: $e');
    }
  }

  static void limpiar() {
    id = null;
    nombre = null;
  }
}
