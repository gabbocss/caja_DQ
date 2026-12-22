import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'api_endpoints.dart';
import 'api_http_client_factory_stub.dart'
    if (dart.library.io) 'api_http_client_factory_io.dart';

/// Cliente para comunicarse con el servidor local del restaurante
///
/// En Android/Linux/Windows, las peticiones HTTPS al servidor central 24/7
/// (IP con certificado autofirmado) usan [createApiHttpClient] con
/// [HttpClient.badCertificateCallback] limitado al host configurado.
class ApiClient {
  final String baseUrl;
  final http.Client _client;

  ApiClient(String baseUrl, {http.Client? client})
      : baseUrl = ApiEndpoints.normalizeBaseUrl(baseUrl),
        _client = client ?? createApiHttpClient(ApiEndpoints.normalizeBaseUrl(baseUrl));

  Uri _apiUri(String path) => ApiEndpoints.uri(this.baseUrl, path);

  /// Extrae `error` del JSON de respuesta o cae al mensaje por defecto.
  String _mensajeErrorApi(http.Response response, String fallback) {
    try {
      final data = json.decode(response.body);
      if (data is Map && data['error'] != null) {
        final err = data['error'].toString().trim();
        if (err.isNotEmpty) return err;
      }
    } catch (_) {}
    return '$fallback: ${response.statusCode}';
  }

  /// Cierra el cliente HTTP
  void dispose() {
    _client.close();
  }

  // ==================== PRODUCTOS ====================

  /// Sustituye el catálogo completo en el servidor central (POST array JSON).
  ///
  /// Omite `imagen` (fotos base64): el VPS las rechazaba al superar ~2 MB y
  /// cerraba la conexión (errno 104). Reservas/móvil no usan esas fotos.
  Future<int> subirCatalogoProductos(List<Producto> productos) async {
    final uri = _apiUri(ApiEndpoints.productos);
    try {
      final payload = productos.map((p) {
        final jsonMap = p.toJson();
        jsonMap['imagen'] = null;
        return jsonMap;
      }).toList();
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(payload),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return productos.length;
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        '${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en subirCatalogoProductos ($uri): $e');
      rethrow;
    }
  }

  /// Obtiene todos los productos del servidor
  Future<List<Producto>> obtenerProductos() async {
    final uri = _apiUri(ApiEndpoints.productos);
    try {
      final response = await _client.get(
        uri,
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Producto.fromJson(item)).toList();
      } else {
        throw Exception('Error al obtener productos: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerProductos ($uri): $e');
      rethrow;
    }
  }

  /// Obtiene los productos del buffet
  Future<List<Producto>> obtenerProductosBuffet() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/productos/buffet'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Producto.fromJson(item)).toList();
      } else {
        throw Exception('Error al obtener productos buffet: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerProductosBuffet: $e');
      rethrow;
    }
  }

  /// Guarda un producto
  Future<int> guardarProducto(Producto producto) async {
    try {
      final response = await _client.post(
        Uri.parse('$baseUrl/api/productos'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(producto.toJson()),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['id'] as int? ?? 0;
      } else {
        throw Exception('Error al guardar producto: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en guardarProducto: $e');
      rethrow;
    }
  }

  /// Elimina un producto
  Future<bool> eliminarProducto(int id) async {
    try {
      final response = await _client.delete(
        Uri.parse('$baseUrl/api/productos/$id'),
      );

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Error en eliminarProducto: $e');
      return false;
    }
  }

  /// Actualiza solo la disponibilidad de un producto (agotado / disponible)
  Future<void> actualizarDisponibilidad(int id, bool disponible) async {
    try {
      final response = await _client.put(
        Uri.parse('$baseUrl/api/productos/$id/disponibilidad'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'disponible': disponible}),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Error al actualizar disponibilidad: ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('Error en actualizarDisponibilidad: $e');
      rethrow;
    }
  }

  // ==================== CATEGORÍAS ====================

  /// Obtiene todas las categorías
  Future<List<Categoria>> obtenerCategorias() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/categorias'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Categoria.fromJson(item)).toList();
      } else {
        throw Exception('Error al obtener categorías: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerCategorias: $e');
      rethrow;
    }
  }

  // ==================== MESAS ====================

  /// Obtiene todas las mesas
  Future<List<Mesa>> obtenerMesas() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/mesas'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Mesa.fromJson(item)).toList();
      } else {
        throw Exception('Error al obtener mesas: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerMesas: $e');
      rethrow;
    }
  }

  /// Obtiene una mesa por número
  Future<Mesa?> obtenerMesaPorNumero(int numero) async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/mesas/$numero'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        return Mesa.fromJson(json.decode(response.body));
      }
      return null;
    } catch (e) {
      debugPrint('Error en obtenerMesaPorNumero: $e');
      return null;
    }
  }

  /// Obtiene la URL del QR para pedir buffet en una mesa (UI camarero).
  Future<String> obtenerUrlQrMesa(int numeroMesa) async {
    final response = await _client.get(
      Uri.parse('$baseUrl/api/mesas/$numeroMesa/qr'),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al obtener QR de mesa: ${response.statusCode}');
    }
    final data = json.decode(response.body) as Map<String, dynamic>;
    return data['url'] as String;
  }

  /// Actualiza el estado de una mesa
  Future<void> actualizarEstadoMesa(int numero, EstadoMesa estado) async {
    try {
      await _client.put(
        Uri.parse('$baseUrl/api/mesas/$numero/estado'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'estado': estado.name}),
      );
    } catch (e) {
      debugPrint('Error en actualizarEstadoMesa: $e');
      rethrow;
    }
  }

  /// Aplica un descuento sobre el total de la mesa (no entra en cajón).
  Future<Map<String, dynamic>> registrarDescuentoMesa({
    required int numeroMesa,
    required double importe,
    String? nota,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/api/mesas/descuento'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode({
        'numero': numeroMesa,
        'importe': importe,
        if (nota != null) 'nota': nota,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Error al registrar descuento: ${response.statusCode}');
    }
    return json.decode(response.body) as Map<String, dynamic>;
  }

  /// Aplica un cobro parcial o total a la cuenta de la mesa en el servidor.
  Future<Map<String, dynamic>> registrarPagoMesa({
    required int numeroMesa,
    required double importe,
    required String metodo,
    double? importeRecibido,
    required bool pagoTotal,
    double? cuotaTeorica,
    double? cuotaAcordada,
    bool esRedondeoCuota = false,
    double? descuentoCondonado,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/api/mesas/pago'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode({
        'numero': numeroMesa,
        'importe': importe,
        'metodo': metodo,
        if (importeRecibido != null) 'importeRecibido': importeRecibido,
        'pagoTotal': pagoTotal,
        if (cuotaTeorica != null) 'cuotaTeorica': cuotaTeorica,
        if (cuotaAcordada != null) 'cuotaAcordada': cuotaAcordada,
        if (esRedondeoCuota) 'esRedondeoCuota': esRedondeoCuota,
        if (descuentoCondonado != null) 'descuentoCondonado': descuentoCondonado,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Error al registrar pago: ${response.statusCode}');
    }
    return json.decode(response.body) as Map<String, dynamic>;
  }

  /// Libera una mesa: cierra la cuenta (marca pedidos como pagados) y deja la mesa libre.
  /// [registrarEnAnalytics] solo en cobros; el botón Liberar deja el default `false`.
  Future<void> liberarMesa(
    int numeroMesa, {
    bool isBuffetClose = false,
    bool registrarEnAnalytics = false,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse('$baseUrl/api/mesas/liberar'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'numero': numeroMesa,
          'isBuffetClose': isBuffetClose,
          'registrarEnAnalytics': registrarEnAnalytics,
        }),
      );
      if (response.statusCode != 200) {
        throw Exception('Error al liberar mesa: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en liberarMesa: $e');
      rethrow;
    }
  }

  /// Cuenta por mesa: pedidos no pagados de la mesa
  Future<List<Pedido>> obtenerCuentaMesa(int numeroMesa) async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/mesas/$numeroMesa/cuenta'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Pedido.fromJson(item)).toList();
      }
      throw Exception('Error al obtener cuenta: ${response.statusCode}');
    } catch (e) {
      debugPrint('Error en obtenerCuentaMesa: $e');
      rethrow;
    }
  }

  /// Mesas que tienen al menos un pedido no pagado (cuenta abierta)
  Future<List<int>> obtenerMesasConCuentaAbierta() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/mesas/cuentas-abiertas'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.cast<int>();
      }
      return [];
    } catch (e) {
      debugPrint('Error en obtenerMesasConCuentaAbierta: $e');
      return [];
    }
  }

  /// Obtiene la configuración de buffet activa del servidor (precio cubierto, horarios, etc.)
  Future<ConfiguracionBuffet?> obtenerConfiguracionBuffetActiva() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/configuracion-buffet'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return ConfiguracionBuffet.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error en obtenerConfiguracionBuffetActiva: $e');
      return null;
    }
  }

  // ==================== PEDIDOS ====================

  /// Obtiene todos los pedidos activos
  Future<List<Pedido>> obtenerPedidosActivos() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/pedidos/activos'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Pedido.fromJson(item)).toList();
      } else {
        throw Exception('Error al obtener pedidos: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerPedidosActivos: $e');
      rethrow;
    }
  }

  /// Obtiene pedidos de una mesa específica
  Future<List<Pedido>> obtenerPedidosDeMesa(int mesaNumero) async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/pedidos/mesa/$mesaNumero'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Pedido.fromJson(item)).toList();
      } else {
        return [];
      }
    } catch (e) {
      debugPrint('Error en obtenerPedidosDeMesa: $e');
      return [];
    }
  }

  /// Obtiene pedidos para la cocina (pendientes + preparando).
  /// Timeout corto: en KDS un GET colgado no debe bloquear el polling indefinidamente.
  Future<List<Pedido>> obtenerPedidosCocina() async {
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/api/pedidos/cocina'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) => Pedido.fromJson(item)).toList();
      } else {
        // No devolver []: vaciaría la pantalla de cocina ante un fallo temporal.
        throw Exception(
          'Error al obtener pedidos cocina: HTTP ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('Error en obtenerPedidosCocina: $e');
      rethrow;
    }
  }

  /// Sesión de camarero (cookie de login vía QR personal). Null si no hay.
  Future<Map<String, dynamic>?> obtenerSesionCamarero() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl${ApiEndpoints.camarerosSesion}'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic> && data['nombre'] != null) {
          return data;
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error en obtenerSesionCamarero: $e');
      return null;
    }
  }

  /// Guarda un nuevo pedido
  Future<int> guardarPedido(Pedido pedido) async {
    try {
      final response = await _client.post(
        Uri.parse('$baseUrl/api/pedidos'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(pedido.toJson()),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['id'] as int? ?? 0;
      }

      // Propagar mensaje del servidor (p. ej. productos agotados)
      String? mensajeServidor;
      List<dynamic>? agotados;
      try {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) {
          mensajeServidor = data['mensaje'] as String?;
          agotados = data['productos_agotados'] as List?;
        }
      } catch (_) {}
      if (agotados != null && agotados.isNotEmpty) {
        throw Exception(
          mensajeServidor ??
              'Los siguientes productos están agotados: ${agotados.join(', ')}',
        );
      }
      if (mensajeServidor != null && mensajeServidor.isNotEmpty) {
        throw Exception(mensajeServidor);
      }
      throw Exception('Error al guardar pedido: ${response.statusCode}');
    } catch (e) {
      debugPrint('Error en guardarPedido: $e');
      rethrow;
    }
  }

  /// Actualiza el estado de un pedido
  Future<void> actualizarEstadoPedido(int pedidoId, EstadoPedido estado) async {
    try {
      await _client.put(
        Uri.parse('$baseUrl/api/pedidos/$pedidoId/estado'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'estado': estado.name}),
      );
    } catch (e) {
      debugPrint('Error en actualizarEstadoPedido: $e');
      rethrow;
    }
  }

  // ==================== DESTINOS ====================

  /// Obtiene destinos activos del servidor (necesario en web donde no hay BD local).
  Future<List<DestinoImpresion>> obtenerDestinosActivos() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/api/destinos/activos'),
        headers: {'Accept': 'application/json'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((item) =>
                DestinoImpresion.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        throw Exception(
            'Error al obtener destinos activos: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error en obtenerDestinosActivos: $e');
      rethrow;
    }
  }

  /// Actualiza el estado de un ítem de un pedido
  Future<void> actualizarEstadoItem(
    int pedidoId,
    int itemIndex,
    EstadoPedido estado,
  ) async {
    try {
      await _client.put(
        Uri.parse('$baseUrl/api/pedidos/$pedidoId/item/$itemIndex/estado'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'estado': estado.name}),
      );
    } catch (e) {
      debugPrint('Error en actualizarEstadoItem: $e');
      rethrow;
    }
  }

  /// Envía al servidor la solicitud de imprimir un ticket de cocina (plato + mesa).
  /// El servidor imprime en la impresora configurada para el destino o en la impresora buffet si [useBuffetPrinter].
  Future<void> imprimirTicketCocina(
    int mesaNumero,
    String nombreProducto,
    int productoId,
    int cantidad,
    int? destinoId,
    double precioUnitario, {
    bool useBuffetPrinter = false,
  }) async {
    try {
      await _client.post(
        Uri.parse('$baseUrl/api/cocina/imprimir-ticket'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'mesaNumero': mesaNumero,
          'nombreProducto': nombreProducto,
          'productoId': productoId,
          'cantidad': cantidad,
          'destinoId': destinoId,
          'precioUnitario': precioUnitario,
          'useBuffetPrinter': useBuffetPrinter,
        }),
      );
    } catch (e) {
      debugPrint('Error en imprimirTicketCocina: $e');
      rethrow;
    }
  }

  // ==================== RESERVAS ====================

  /// Comprueba que la URL apunta al [LocalServer] de programa_caja (GET /api).
  Future<bool> verificarApiProgramaCaja() async {
    try {
      final response = await _client
          .get(
            _apiUri(ApiEndpoints.apiRoot),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      return data is Map<String, dynamic> &&
          data['endpoints'] is Map<String, dynamic> &&
          (data['endpoints'] as Map).containsKey('reservas');
    } catch (e) {
      debugPrint('ApiClient: no es API programa_caja en $baseUrl: $e');
      return false;
    }
  }

  /// GET /api/reservas — pendientes, canceladas y cerradas en retención
  /// (la caja hace upsert por id y así ve cobros/asientos del otro escritorio).
  Future<List<Reserva>> obtenerReservasPendientes() async {
    return _obtenerReservasDesdeVps();
  }

  /// GET /api/reservas?incluye=sincronizadas — pendientes editables (app móvil).
  Future<List<Reserva>> obtenerReservasEditables() async {
    return _obtenerReservasDesdeVps(incluyeSincronizadas: true);
  }

  Future<List<Reserva>> _obtenerReservasDesdeVps({
    bool incluyeSincronizadas = false,
  }) async {
    var uri = _apiUri(ApiEndpoints.reservas);
    if (incluyeSincronizadas) {
      uri = uri.replace(queryParameters: {'incluye': 'sincronizadas'});
    }
    try {
      final response = await _client.get(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => Reserva.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      throw Exception(
        'GET $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en _obtenerReservasDesdeVps ($uri): $e');
      rethrow;
    }
  }

  /// POST /api/reservas — crear o actualizar reserva.
  Future<Reserva> guardarReserva(Reserva reserva) async {
    try {
      final response = await _client.post(
        _apiUri(ApiEndpoints.reservas),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(reserva.toJson()),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Reserva.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
      throw Exception('Error al guardar reserva: ${response.statusCode}');
    } catch (e) {
      debugPrint('Error en guardarReserva: $e');
      rethrow;
    }
  }

  /// POST /api/reservas/marcar-sincronizadas — no-op en el VPS (compat. clientes antiguos).
  Future<void> marcarReservasSincronizadas(List<int> ids) async {
    if (ids.isEmpty) return;
    final uri = _apiUri(ApiEndpoints.reservasMarcarSincronizadas);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'ids': ids}),
      );
      if (response.statusCode != 200) {
        throw Exception(
          'POST $uri → ${response.statusCode}. '
          'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
        );
      }
    } catch (e) {
      debugPrint('Error en marcarReservasSincronizadas ($uri): $e');
      rethrow;
    }
  }

  /// GET /api/marketing/campanias
  Future<List<Map<String, dynamic>>> listarCampanias({
    bool soloActivas = false,
  }) async {
    var uri = _apiUri(ApiEndpoints.marketingCampanias);
    if (soloActivas) {
      uri = uri.replace(queryParameters: {'activas': '1'});
    }
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al listar campañas: ${response.statusCode}');
    }
    final data = json.decode(response.body) as List<dynamic>;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// POST /api/marketing/campanias
  Future<Map<String, dynamic>> guardarCampania(
    Map<String, dynamic> body,
  ) async {
    final response = await _client.post(
      _apiUri(ApiEndpoints.marketingCampanias),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Error al guardar campaña: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  Future<void> eliminarCampania(int id) async {
    final response = await _client.delete(
      ApiEndpoints.marketingCampaniaItem(baseUrl, id),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al eliminar campaña: ${response.statusCode}');
    }
  }

  /// GET /api/marketing/eventos
  Future<List<Map<String, dynamic>>> listarEventos({
    bool soloActivos = false,
  }) async {
    var uri = _apiUri(ApiEndpoints.marketingEventos);
    if (soloActivos) {
      uri = uri.replace(queryParameters: {'activos': '1'});
    }
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al listar eventos: ${response.statusCode}');
    }
    final data = json.decode(response.body) as List<dynamic>;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> guardarEvento(Map<String, dynamic> body) async {
    final response = await _client.post(
      _apiUri(ApiEndpoints.marketingEventos),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Error al guardar evento: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  Future<void> eliminarEvento(int id) async {
    final response = await _client.delete(
      ApiEndpoints.marketingEventoItem(baseUrl, id),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al eliminar evento: ${response.statusCode}');
    }
  }

  /// GET /api/bonos-regalo
  Future<List<Map<String, dynamic>>> listarBonosRegalo({
    bool soloDisponibles = false,
    bool soloCanjeados = false,
  }) async {
    final query = <String, String>{};
    if (soloDisponibles) query['disponibles'] = '1';
    if (soloCanjeados) query['canjeados'] = '1';
    final uri = query.isEmpty
        ? _apiUri(ApiEndpoints.bonosRegalo)
        : _apiUri(ApiEndpoints.bonosRegalo).replace(queryParameters: query);
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error al listar bonos regalo: ${response.statusCode}');
    }
    final data = json.decode(response.body) as List<dynamic>;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// POST /api/bonos-regalo
  Future<Map<String, dynamic>> crearBonoRegalo(
    Map<String, dynamic> body,
  ) async {
    final response = await _client.post(
      _apiUri(ApiEndpoints.bonosRegalo),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        _mensajeErrorApi(response, 'Error al crear bono regalo'),
      );
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// GET /api/bonos-regalo/codigo/:codigo
  Future<Map<String, dynamic>?> buscarBonoRegaloPorCodigo(String codigo) async {
    final response = await _client.get(
      ApiEndpoints.bonoRegaloCodigo(baseUrl, codigo),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw Exception('Error al buscar bono: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// POST /api/bonos-regalo/:id/canjear
  Future<Map<String, dynamic>> canjearBonoRegalo(
    String id, {
    String? notas,
  }) async {
    final response = await _client.post(
      ApiEndpoints.bonoRegaloCanjear(baseUrl, id),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode({
        if (notas != null && notas.trim().isNotEmpty) 'notas': notas.trim(),
      }),
    );
    if (response.statusCode != 200) {
      throw Exception(
        _mensajeErrorApi(response, 'Error al canjear bono'),
      );
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// POST /api/bonos-regalo/:id/reactivar
  Future<Map<String, dynamic>> reactivarBonoRegalo(String id) async {
    final response = await _client.post(
      ApiEndpoints.bonoRegaloReactivar(baseUrl, id),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception(
        _mensajeErrorApi(response, 'Error al reactivar bono'),
      );
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// GET /api/analytics/contexto-dia?fecha=
  Future<Map<String, dynamic>> obtenerContextoDia(String fecha) async {
    final uri = _apiUri(ApiEndpoints.analyticsContextoDia).replace(
      queryParameters: {'fecha': fecha},
    );
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('Error contexto día: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// GET /api/clientes/:id o /api/clientes?telefono=
  Future<Map<String, dynamic>> obtenerFichaCliente({
    int? id,
    String? telefono,
  }) async {
    final Uri uri;
    if (id != null) {
      uri = ApiEndpoints.clienteItem(baseUrl, id);
    } else if (telefono != null && telefono.trim().isNotEmpty) {
      uri = _apiUri(ApiEndpoints.clientes).replace(
        queryParameters: {'telefono': telefono.trim()},
      );
    } else {
      throw ArgumentError('Indica id o teléfono del cliente');
    }
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) {
      throw Exception('Cliente no encontrado');
    }
    if (response.statusCode != 200) {
      throw Exception('Error ficha cliente: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// PATCH /api/clientes/:id — notas / nombre CRM.
  Future<Map<String, dynamic>> actualizarCliente({
    required int id,
    String? alergiasNotas,
    String? nombre,
  }) async {
    final body = <String, dynamic>{};
    if (alergiasNotas != null) body['alergiasNotas'] = alergiasNotas;
    if (nombre != null) body['nombre'] = nombre;
    final response = await _client.patch(
      ApiEndpoints.clienteItem(baseUrl, id),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode != 200) {
      throw Exception('Error al actualizar cliente: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// GET /api/analytics/prediccion?fecha=&servicio=
  Future<Map<String, dynamic>> obtenerPrediccion({
    required String fecha,
    required String servicio,
  }) async {
    final uri = _apiUri(ApiEndpoints.analyticsPrediccion).replace(
      queryParameters: {
        'fecha': fecha,
        'servicio': servicio,
      },
    );
    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception(
        'Error predicción: ${response.statusCode}. '
        '${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    }
    return Map<String, dynamic>.from(json.decode(response.body) as Map);
  }

  /// POST /api/analytics/venta — histórico de cierre de mesa/asporto (fase 3).
  Future<Map<String, dynamic>> enviarVentaAnalytics(
    Map<String, dynamic> payload,
  ) async {
    final uri = _apiUri(ApiEndpoints.analyticsVenta);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(payload),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en enviarVentaAnalytics ($uri): $e');
      rethrow;
    }
  }

  /// PUT /api/reservas/<id>/estado — marcar sentada/cancelada en servidor central.
  Future<void> actualizarEstadoReserva({
    required int id,
    required EstadoReserva estado,
    int? mesaAsignada,
  }) async {
    try {
      final response = await _client.put(
        ApiEndpoints.reservasEstado(baseUrl, id),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'estado': estado.name,
          if (mesaAsignada != null) 'mesaAsignada': mesaAsignada,
        }),
      );
      if (response.statusCode != 200) {
        throw Exception(
          'Error al actualizar estado reserva: ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('Error en actualizarEstadoReserva: $e');
      rethrow;
    }
  }

  // ==================== LISTA DE LA COMPRA (VPS) ====================

  /// GET /api/lista-compra
  Future<List<Map<String, dynamic>>> obtenerListaCompra() async {
    final uri = _apiUri(ApiEndpoints.listaCompra);
    try {
      final response = await _client.get(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      throw Exception(
        'GET $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en obtenerListaCompra ($uri): $e');
      rethrow;
    }
  }

  /// POST /api/lista-compra — crear o actualizar ítem.
  Future<Map<String, dynamic>> guardarItemListaCompra(
    Map<String, dynamic> item,
  ) async {
    final uri = _apiUri(ApiEndpoints.listaCompra);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(item),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Map<String, dynamic>.from(json.decode(response.body) as Map);
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en guardarItemListaCompra ($uri): $e');
      rethrow;
    }
  }

  /// PUT /api/lista-compra/<id>
  Future<Map<String, dynamic>> actualizarItemListaCompra(
    int id,
    Map<String, dynamic> cambios,
  ) async {
    final uri = ApiEndpoints.listaCompraItem(baseUrl, id);
    try {
      final response = await _client.put(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(cambios),
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body) as Map);
      }
      throw Exception(
        'PUT $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en actualizarItemListaCompra ($uri): $e');
      rethrow;
    }
  }

  /// DELETE /api/lista-compra/<id>
  Future<void> eliminarItemListaCompra(int id) async {
    final uri = ApiEndpoints.listaCompraItem(baseUrl, id);
    try {
      final response = await _client.delete(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode != 200) {
        throw Exception(
          'DELETE $uri → ${response.statusCode}. '
          'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
        );
      }
    } catch (e) {
      debugPrint('Error en eliminarItemListaCompra ($uri): $e');
      rethrow;
    }
  }

  /// POST /api/lista-compra/vaciar-compra — resetea flags; no borra el catálogo.
  Future<void> vaciarCompraListaCompra() async {
    final uri = _apiUri(ApiEndpoints.listaCompraVaciarCompra);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: '{}',
      );
      if (response.statusCode != 200) {
        throw Exception(
          'POST $uri → ${response.statusCode}. '
          'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
        );
      }
    } catch (e) {
      debugPrint('Error en vaciarCompraListaCompra ($uri): $e');
      rethrow;
    }
  }

  /// POST /api/lista-compra/reordenar — fija el orden del catálogo.
  Future<List<Map<String, dynamic>>> reordenarListaCompra(List<int> ids) async {
    final uri = _apiUri(ApiEndpoints.listaCompraReordenar);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'ids': ids}),
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en reordenarListaCompra ($uri): $e');
      rethrow;
    }
  }

  // ==================== SUPERMERCADOS (VPS) ====================

  Future<List<Map<String, dynamic>>> obtenerSupermercados() async {
    final uri = _apiUri(ApiEndpoints.supermercados);
    try {
      final response = await _client.get(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      throw Exception(
        'GET $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en obtenerSupermercados ($uri): $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> guardarSupermercado(
    Map<String, dynamic> item,
  ) async {
    final uri = _apiUri(ApiEndpoints.supermercados);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(item),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Map<String, dynamic>.from(json.decode(response.body) as Map);
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en guardarSupermercado ($uri): $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> reordenarSupermercados(
    List<int> ids,
  ) async {
    final uri = _apiUri(ApiEndpoints.supermercadosReordenar);
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'ids': ids}),
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      throw Exception(
        'POST $uri → ${response.statusCode}. '
        'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
      );
    } catch (e) {
      debugPrint('Error en reordenarSupermercados ($uri): $e');
      rethrow;
    }
  }

  Future<void> eliminarSupermercado(int id) async {
    final uri = ApiEndpoints.supermercadoItem(baseUrl, id);
    try {
      final response = await _client.delete(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode != 200) {
        throw Exception(
          'DELETE $uri → ${response.statusCode}. '
          'Cuerpo: ${response.body.length > 200 ? '${response.body.substring(0, 200)}…' : response.body}',
        );
      }
    } catch (e) {
      debugPrint('Error en eliminarSupermercado ($uri): $e');
      rethrow;
    }
  }

  /// Verifica la conexión con el servidor ([ApiEndpoints.healthApi] o [ApiEndpoints.health]).
  Future<bool> verificarConexion() async {
    for (final path in [ApiEndpoints.healthApi, ApiEndpoints.health]) {
      try {
        final response = await _client
            .get(_apiUri(path))
            .timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) return true;
      } catch (_) {}
    }
    debugPrint('Error verificando conexión en $baseUrl');
    return false;
  }
}
