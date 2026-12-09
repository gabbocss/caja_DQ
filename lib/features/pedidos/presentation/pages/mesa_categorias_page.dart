import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/core.dart';
import '../../../../core/services/reserva_carta_cache_service.dart';
import '../providers/pedidos_mobile_provider.dart';
import '../widgets/barra_busqueda_pedidos.dart';
import '../widgets/carrito_panel.dart';
import '../widgets/dialogo_consumo_actual_lectura.dart';
import '../widgets/dialogo_orden_plato.dart';
import '../widgets/producto_grid.dart';
import 'pedidos_page.dart' show ItemCarrito;

enum _DecisionSalidaMesa {
  cancelar,
  enviar,
  noEnviar,
}

/// Pantalla de categorías para una mesa.
/// Muestra la lista de categorías (Bebidas, Primeros, etc.); al tocar una se navega a platos.
/// Icono QR en la appBar: al pulsarlo se abre un diálogo con el QR para pedir buffet desde el móvil.
class MesaCategoriasPage extends StatefulWidget {
  final int numeroMesa;

  const MesaCategoriasPage({super.key, required this.numeroMesa});

  @override
  State<MesaCategoriasPage> createState() => _MesaCategoriasPageState();
}

class _MesaCategoriasPageState extends State<MesaCategoriasPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<String> _categorias = [];
  List<Producto> _productos = [];
  bool _cargando = true;
  String? _qrUrl;
  bool _qrCargando = true;
  String? _qrError;
  bool _manejandoSalida = false;
  /// Búsqueda de platos en todas las categorías (no filtra nombres de categoría).
  String _textoBusqueda = '';
  final TextEditingController _busquedaController = TextEditingController();
  final FocusNode _busquedaFocus = FocusNode();
  int? _flashProductoId;

  /// Carta con disponibilidad actual (API); fallback a caché si no hay red.
  Future<List<Producto>> _obtenerProductos() async {
    if (sl.isRegistered<ApiClient>()) {
      return ReservaCartaCacheService.instance.cargarPreferiendoRemoto(
        () => sl<ApiClient>().obtenerProductos(),
      );
    }
    return DatabaseService.instance.obtenerProductos();
  }

  ({List<Map<String, dynamic>> ajustes, Set<int> agotados}) _validarStockCarrito(
    List<ItemCarrito> items,
    List<Producto> productos,
  ) {
    final cantidadPorProducto = <int, int>{};
    for (final item in items) {
      final id = item.producto.id;
      if (id == null || id <= 0) continue;
      cantidadPorProducto[id] = (cantidadPorProducto[id] ?? 0) + item.cantidad;
    }

    final ajustes = <Map<String, dynamic>>[];
    final agotados = <int>{};
    for (final entry in cantidadPorProducto.entries) {
      final id = entry.key;
      final solicitado = entry.value;
      Producto? producto;
      for (final p in productos) {
        if (p.id == id) {
          producto = p;
          break;
        }
      }
      if (producto == null) {
        agotados.add(id);
        continue;
      }
      if (!producto.isAvailable) {
        agotados.add(id);
        continue;
      }
      if (producto.usarInventario) {
        final disponible = producto.stockDisponible;
        if (disponible < solicitado) {
          if (disponible > 0) {
            ajustes.add({
              'id': id,
              'nombre': producto.nombre,
              'solicitado': solicitado,
              'disponible': disponible,
            });
          } else {
            agotados.add(id);
          }
        }
      }
    }
    return (ajustes: ajustes, agotados: agotados);
  }

  Future<bool> _mostrarDialogoSalidaMesa({
    required BuildContext context,
    required PedidosMobileProvider mobileProvider,
    required int numeroMesa,
  }) async {
    while (true) {
      final items = mobileProvider.carritoMesa(numeroMesa);
      if (items.isEmpty) return true;

      final decision = await showDialog<_DecisionSalidaMesa>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF16213E),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFFFD700)),
              SizedBox(width: 8),
              Text(
                'Platos sin enviar',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
          content: const Text(
            'tienes platos sin enviar ¿Que quieres hacer?',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(_DecisionSalidaMesa.cancelar),
              child: const Text('Cancelar', style: TextStyle(color: Colors.white)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(_DecisionSalidaMesa.enviar),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF00D9A5),
              ),
              child: const Text('Enviar'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.of(ctx).pop(_DecisionSalidaMesa.noEnviar),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE94560),
              ),
              child: const Text(
                'NO enviar',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );

      if (decision == null) return false;

      switch (decision) {
        case _DecisionSalidaMesa.cancelar:
          return false;
        case _DecisionSalidaMesa.noEnviar:
          final confirmar = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              backgroundColor: const Color(0xFF16213E),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('Confirmar', style: TextStyle(color: Colors.white)),
              content: const Text(
                'Vas a salir sin enviar los platos. ¿Seguro que quieres continuar?',
                style: TextStyle(color: Colors.white70),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancelar', style: TextStyle(color: Colors.white)),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE94560)),
                  child: const Text('Sí, salir'),
                ),
              ],
            ),
          );
          // Si cancela, volvemos al primer diálogo
          if (confirmar != true) {
            continue;
          }
          mobileProvider.vaciarCarritoPendiente(numeroMesa);
          return true;
        case _DecisionSalidaMesa.enviar:
          if (mobileProvider.enviando) return false;
          // Validar con carta ya en memoria (sin GET al tocar Enviar).
          final result = _validarStockCarrito(items, _productos);
          if (result.ajustes.isNotEmpty || result.agotados.isNotEmpty) {
            await showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                backgroundColor: const Color(0xFF16213E),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: const Text('No se puede enviar', style: TextStyle(color: Colors.white)),
                content: const Text(
                  'Hay productos sin stock suficiente o agotados. Revisa el carrito.',
                  style: TextStyle(color: Colors.white70),
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE94560)),
                    child: const Text('ENTENDIDO'),
                  ),
                ],
              ),
            );
            return false;
          }

          final ok = await mobileProvider.sendOrder(numeroMesa);
          if (!context.mounted) return false;
          if (!ok) {
            final productosActualizados = await _obtenerProductos();
            if (mounted) setState(() => _productos = productosActualizados);
            if (!context.mounted) return false;
            final msg = mobileProvider.error ?? 'Error al enviar';
            final lower = msg.toLowerCase();
            final esAgotado =
                lower.contains('agotado') || lower.contains('disponible');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(msg),
                backgroundColor: esAgotado ? Colors.orange : Colors.red,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return ok;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _cargarCategoriasYProductos();
    _cargarUrlQr();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PedidosMobileProvider>().loadCuentaMesa(widget.numeroMesa);
    });
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    _busquedaFocus.dispose();
    super.dispose();
  }

  void _limpiarBusqueda() {
    _busquedaController.clear();
    _busquedaFocus.unfocus();
    setState(() => _textoBusqueda = '');
  }

  void _iluminarBordeBreve(int? productoId) {
    if (productoId == null || productoId <= 0) return;
    setState(() => _flashProductoId = productoId);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_flashProductoId == productoId) {
        setState(() => _flashProductoId = null);
      }
    });
  }

  /// Long-press: reparte las unidades del plato entre 1º / 2º / 3º / postres.
  Future<void> _mostrarDialogoOrdenPlato(
    Producto producto,
    PedidosMobileProvider provider,
  ) async {
    final id = producto.id;
    if (id == null || id <= 0 || !producto.isAvailable) return;

    HapticFeedback.mediumImpact();

    final dist = provider.distribucionOrdenPlato(widget.numeroMesa, id);
    if (dist.total <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Añade ${producto.nombre} al pedido antes de asignar el turno',
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final result = await DialogoOrdenPlato.mostrar(
      context: context,
      nombrePlato: producto.nombre,
      total: dist.total,
      segundoInicial: dist.segundo,
      terceroInicial: dist.tercero,
      despuesInicial: dist.despues,
      variantesIniciales: provider.variantesOrdenPlato(widget.numeroMesa, id),
    );
    if (result == null || !mounted) return;

    provider.aplicarDistribucionOrdenPlato(
      numeroMesa: widget.numeroMesa,
      productoId: id,
      total: result.total,
      segundo: result.segundo,
      tercero: result.tercero,
      despues: result.despues,
      variantes: result.variantes,
    );
  }

  Future<void> _openCarrito() async {
    final provider = context.read<PedidosMobileProvider>();
    await provider.loadCuentaMesa(widget.numeroMesa);
    if (!mounted) return;
    _scaffoldKey.currentState?.openEndDrawer();
  }

  Future<void> _cargarUrlQr() async {
    setState(() {
      _qrCargando = true;
      _qrError = null;
    });
    try {
      String url;
      if (sl.isRegistered<ApiClient>()) {
        url = await sl<ApiClient>().obtenerUrlQrMesa(widget.numeroMesa);
      } else {
        final baseUrl = _obtenerBaseUrlServidor();
        final token = await DatabaseService.instance.getQrTokenForMesa(widget.numeroMesa);
        url = '$baseUrl/qr/$token';
      }
      if (mounted) setState(() {
        _qrUrl = url;
        _qrCargando = false;
      });
    } catch (e) {
      debugPrint('Error al cargar URL QR: $e');
      if (mounted) setState(() {
        _qrError = e.toString();
        _qrCargando = false;
      });
    }
  }

  String _obtenerBaseUrlServidor() {
    if (sl.isRegistered<LocalServer>() && LocalServer.instance.serverUrl != null) {
      final url = LocalServer.instance.serverUrl!;
      return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    }
    final base = serverUrl ?? 'http://localhost:8080';
    return base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  }

  Future<void> _cargarCategoriasYProductos() async {
    setState(() => _cargando = true);
    try {
      List<String> cats;
      if (sl.isRegistered<ApiClient>()) {
        final list = await sl<ApiClient>().obtenerCategorias();
        cats = list.map((c) => c.nombre).toList();
      } else {
        final list = await DatabaseService.instance.obtenerCategorias();
        cats = list.map((c) => c.nombre).toList();
      }
      final productos = await _obtenerProductos();
      if (mounted) {
        setState(() {
          _categorias = cats.isNotEmpty ? cats : CategoriaProducto.todas;
          _productos = productos;
          _cargando = false;
        });
      }
    } catch (e) {
      debugPrint('Error al cargar categorías/productos: $e');
      if (mounted) {
        setState(() {
          _categorias = CategoriaProducto.todas;
          _productos = [];
          _cargando = false;
        });
      }
    }
  }

  static IconData _iconoCategoria(String categoria) {
    switch (categoria) {
      case CategoriaProducto.tacos:
        return Icons.lunch_dining;
      case CategoriaProducto.antojitos:
        return Icons.tapas;
      case CategoriaProducto.platosFuertes:
        return Icons.dinner_dining;
      case CategoriaProducto.sopas:
        return Icons.soup_kitchen;
      case CategoriaProducto.ensaladas:
        return Icons.eco;
      case CategoriaProducto.postres:
        return Icons.cake;
      case CategoriaProducto.bebidas:
        return Icons.local_drink;
      case CategoriaProducto.bebidasAlcoholicas:
        return Icons.local_bar;
      case CategoriaProducto.extras:
        return Icons.add_circle;
      default:
        return Icons.restaurant;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        if (_manejandoSalida) return;
        _manejandoSalida = true;
        try {
          final mobileProvider = context.read<PedidosMobileProvider>();
          final ok = await _mostrarDialogoSalidaMesa(
            context: context,
            mobileProvider: mobileProvider,
            numeroMesa: widget.numeroMesa,
          );
          if (!context.mounted) return;
          if (ok) context.pop();
        } finally {
          _manejandoSalida = false;
        }
      },
      child: Consumer<PedidosMobileProvider>(
        builder: (context, mobileProvider, _) {
          final items = mobileProvider.carritoMesa(widget.numeroMesa);
          final cuenta = mobileProvider.cuentaMesa(widget.numeroMesa);
          final mesasCuenta = mobileProvider.mesasConCuentaAbierta;
          final cantidadesEnCarrito = <int, int>{};
          for (final item in items) {
            final id = item.producto.id;
            if (id == null || id <= 0) continue;
            cantidadesEnCarrito[id] = (cantidadesEnCarrito[id] ?? 0) + item.cantidad;
          }
          final buscando = _textoBusqueda.trim().isNotEmpty;

          return Scaffold(
            key: _scaffoldKey,
            backgroundColor: const Color(0xFF1A1A2E),
            appBar: AppBar(
              title: Text(
                'Mesa ${widget.numeroMesa} - Categorías',
                style: const TextStyle(fontSize: 16),
              ),
              backgroundColor: const Color(0xFF16213E),
              foregroundColor: Colors.white,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () async {
                  final ok = await _mostrarDialogoSalidaMesa(
                    context: context,
                    mobileProvider: mobileProvider,
                    numeroMesa: widget.numeroMesa,
                  );
                  if (!context.mounted) return;
                  if (ok) context.pop();
                },
              ),
              actions: [
                Stack(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.shopping_cart),
                      onPressed: _openCarrito,
                      tooltip: 'Ver carrito',
                    ),
                    if (items.isNotEmpty)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFFE94560),
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                          child: Text(
                            '${items.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.qr_code_2),
                  onPressed: _mostrarDialogoQrMesa,
                  tooltip: 'Ver QR para pedir buffet',
                ),
              ],
            ),
            body: _cargando
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      BarraBusquedaPedidos(
                        controller: _busquedaController,
                        focusNode: _busquedaFocus,
                        hintText: 'Buscar en todos los platos...',
                        textoActual: _textoBusqueda,
                        onChanged: (value) {
                          setState(() => _textoBusqueda = value);
                        },
                        onLimpiar: _limpiarBusqueda,
                      ),
                      Expanded(
                        child: buscando
                            ? ProductoGrid(
                                // Sin filtro de categoría: busca platos en toda la carta
                                textoBusqueda: _textoBusqueda,
                                productos: _productos,
                                crossAxisCount: 2,
                                gridAltoFraccion: 0.5,
                                cantidadesEnCarrito: cantidadesEnCarrito,
                                productoIdBordeIluminado: _flashProductoId,
                                mostrarPrecio: false,
                                onProductoTap: (producto) {
                                  if (!producto.isAvailable) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${producto.nombre} está agotado',
                                        ),
                                        backgroundColor: Colors.orange,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }
                                  mobileProvider.addToCart(
                                    widget.numeroMesa,
                                    producto,
                                  );
                                  _iluminarBordeBreve(producto.id);
                                },
                                onProductoLongPress: (producto) {
                                  _mostrarDialogoOrdenPlato(
                                    producto,
                                    mobileProvider,
                                  );
                                },
                              )
                            : _buildListaCategorias(),
                      ),
                    ],
                  ),
            endDrawer: Drawer(
              backgroundColor: const Color(0xFF1A1A2E),
              width: MediaQuery.of(context).size.width * 0.9,
              child: SafeArea(
                child: CarritoPanel(
                  mesaSeleccionada: widget.numeroMesa,
                  items: items,
                  consumoActual: cuenta,
                  mesasConCuentaAbierta: mesasCuenta,
                  mostrarSelectorMesas: false,
                  onMesaChanged: (_) {},
                  onEditarConsumo: cuenta.isEmpty
                      ? null
                      : () {
                          DialogoConsumoActualLectura.mostrar(
                            context: context,
                            mesaNumero: widget.numeroMesa,
                            pedidos: cuenta,
                          );
                        },
                  onItemRemoved: (index) =>
                      mobileProvider.removeFromCart(widget.numeroMesa, index),
                  onAplicarOrdenPlato: (producto, result) {
                    final id = producto.id;
                    if (id == null || id <= 0) return;
                    mobileProvider.aplicarDistribucionOrdenPlato(
                      numeroMesa: widget.numeroMesa,
                      productoId: id,
                      total: result.total,
                      segundo: result.segundo,
                      tercero: result.tercero,
                      despues: result.despues,
                      variantes: result.variantes,
                    );
                  },
                  onEnviar: () async {
                    if (mobileProvider.enviando) return;
                    final itemsCarrito =
                        mobileProvider.carritoMesa(widget.numeroMesa);
                    // Validar con carta ya cargada (sin GET al tocar Enviar).
                    final result =
                        _validarStockCarrito(itemsCarrito, _productos);
                    if (result.ajustes.isNotEmpty ||
                        result.agotados.isNotEmpty) {
                      if (!context.mounted) return;
                      await showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: const Color(0xFF16213E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          title: const Text(
                            'No se puede enviar',
                            style: TextStyle(color: Colors.white),
                          ),
                          content: const Text(
                            'Hay productos sin stock suficiente o agotados. Revisa el carrito.',
                            style: TextStyle(color: Colors.white70),
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFE94560),
                              ),
                              child: const Text('ENTENDIDO'),
                            ),
                          ],
                        ),
                      );
                      return;
                    }
                    final ok =
                        await mobileProvider.sendOrder(widget.numeroMesa);
                    if (!context.mounted) return;
                    if (ok) {
                      Navigator.of(context).pop();
                      context.go(AppRoutes.mesas);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Pedido enviado'),
                          backgroundColor: Color(0xFF00D9A5),
                        ),
                      );
                    } else {
                      // Tras error de stock del servidor, refrescar carta.
                      final productos = await _obtenerProductos();
                      if (mounted) setState(() => _productos = productos);
                      if (!context.mounted) return;
                      final msg = mobileProvider.error ?? 'Error al enviar';
                      final lower = msg.toLowerCase();
                      final esAgotado = lower.contains('agotado') ||
                          lower.contains('disponible');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(msg),
                          backgroundColor:
                              esAgotado ? Colors.orange : Colors.red,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  enviando: mobileProvider.enviando,
                  productosAgotados: const {},
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _mostrarDialogoQrMesa() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFF16213E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(Icons.qr_code_2, color: Color(0xFF00D9A5), size: 28),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Escanee para pedir buffet',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.95),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Mesa ${widget.numeroMesa}',
                style: const TextStyle(
                  color: Color(0xFF00D9A5),
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              if (_qrCargando)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: CircularProgressIndicator(color: Color(0xFF00D9A5)),
                  ),
                )
              else if (_qrError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No disponible',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 16),
                  ),
                )
              else if (_qrUrl != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: QrImageView(
                    data: _qrUrl!,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF1A1A2E),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListaCategorias() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: _categorias.length,
      itemBuilder: (context, index) {
        final categoria = _categorias[index];
        final slug = categoria.replaceAll(' ', '_');
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => context.push('/mesas/${widget.numeroMesa}/platos/$slug'),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFF16213E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF0F3460), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE94560).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _iconoCategoria(categoria),
                        color: const Color(0xFFE94560),
                        size: 32,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        categoria,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white54, size: 28),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

}
