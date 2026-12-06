import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/producto.dart';

/// Caché local de la carta de productos para reservas en móvil (sin Isar).
///
/// En web no hay ficheros (`dart:io`); se usa solo memoria. Además, si el
/// remoto responde bien pero fallara el guardado, se devuelve igual la carta
/// (antes un fallo de caché vaciaba los platos en camareros web).
class ReservaCartaCacheService {
  static final ReservaCartaCacheService instance = ReservaCartaCacheService._();
  ReservaCartaCacheService._();

  static const _archivo = 'reservas_carta_cache.json';

  /// Caché en memoria (web y respaldo tras un guardado fallido).
  List<Producto>? _memoria;

  /// Snapshot síncrono de la carta en memoria (vacío si aún no se ha cargado).
  List<Producto> productosEnMemoria() =>
      List<Producto>.from(_memoria ?? const []);

  Future<String> _rutaArchivo() async {
    final dir = await getApplicationDocumentsDirectory();
    final carpeta = Directory('${dir.path}/programa_caja_db');
    if (!await carpeta.exists()) {
      await carpeta.create(recursive: true);
    }
    return '${carpeta.path}/$_archivo';
  }

  Future<List<Producto>> cargar() async {
    if (kIsWeb) {
      return List<Producto>.from(_memoria ?? const []);
    }
    try {
      final path = await _rutaArchivo();
      final file = File(path);
      if (!await file.exists()) {
        return List<Producto>.from(_memoria ?? const []);
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! List) {
        return List<Producto>.from(_memoria ?? const []);
      }
      final productos = raw
          .whereType<Map<String, dynamic>>()
          .map(Producto.fromJson)
          .toList();
      _memoria = productos;
      return productos;
    } catch (e) {
      debugPrint('ReservaCartaCache: error leyendo: $e');
      return List<Producto>.from(_memoria ?? const []);
    }
  }

  Future<void> guardar(List<Producto> productos) async {
    _memoria = List<Producto>.from(productos);
    if (kIsWeb) {
      debugPrint('ReservaCartaCache: ${productos.length} productos (memoria web)');
      return;
    }
    try {
      final path = await _rutaArchivo();
      final payload = productos.map((p) => p.toJson()).toList();
      await File(path).writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
      );
      debugPrint('ReservaCartaCache: ${productos.length} productos ($path)');
    } catch (e) {
      debugPrint('ReservaCartaCache: error guardando: $e');
      rethrow;
    }
  }

  /// Carga la carta con disponibilidad actualizada desde [obtenerRemotos]
  /// (p. ej. API del servidor). Si falla la red, usa la caché local/memoria.
  Future<List<Producto>> cargarPreferiendoRemoto(
    Future<List<Producto>> Function() obtenerRemotos,
  ) async {
    try {
      final productos = await obtenerRemotos();
      try {
        await guardar(productos);
      } catch (e) {
        // No descartar la carta remota si solo falla persistir la caché.
        debugPrint('ReservaCartaCache: no se pudo persistir caché: $e');
        _memoria = List<Producto>.from(productos);
      }
      return productos;
    } catch (e) {
      debugPrint('ReservaCartaCache: remoto falló, usando caché: $e');
      return cargar();
    }
  }

  /// Cache-first: si hay carta en memoria/disco la devuelve al instante.
  /// Si [refrescarEnSegundoPlano] es true y hay caché, actualiza desde remoto
  /// sin bloquear y notifica con [onActualizado].
  /// Sin caché, espera al remoto (igual que [cargarPreferiendoRemoto]).
  Future<List<Producto>> cargarPreferiendoCache(
    Future<List<Producto>> Function() obtenerRemotos, {
    bool refrescarEnSegundoPlano = true,
    void Function(List<Producto> productos)? onActualizado,
  }) async {
    final cached = await cargar();
    if (cached.isEmpty) {
      return cargarPreferiendoRemoto(obtenerRemotos);
    }
    if (refrescarEnSegundoPlano) {
      unawaited(() async {
        try {
          final productos = await cargarPreferiendoRemoto(obtenerRemotos);
          onActualizado?.call(productos);
        } catch (e) {
          debugPrint('ReservaCartaCache: refresco en segundo plano falló: $e');
        }
      }());
    }
    return cached;
  }
}
