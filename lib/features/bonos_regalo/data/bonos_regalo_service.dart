import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import '../../../core/prefs/reservas_central_prefs.dart';
import '../domain/entities/bono_regalo.dart';

/// Bonos regalo en el VPS (misma URL que reservas).
///
/// Si hay un JSON local antiguo, lo sube una sola vez y lo archiva.
class BonosRegaloService {
  static final BonosRegaloService instance = BonosRegaloService._();
  BonosRegaloService._();

  static const _prefsMigracion = 'bonos_regalo_migrados_vps';

  /// Sube el JSON local pendiente (si existe) y deja los bonos en el VPS.
  ///
  /// Se llama al arrancar la caja para no depender de abrir la pantalla.
  Future<void> sincronizarAlInicio() async {
    try {
      await listar();
    } catch (e) {
      debugPrint('Bonos regalo: sync al inicio omitido: $e');
    }
  }

  Future<ApiClient> _cliente() async {
    final url = await getReservasCentralUrlEfectiva();
    if (url == null || url.isEmpty) {
      throw Exception(
        'Sin URL del servidor central (VPS). '
        'Configura el servidor central de reservas.',
      );
    }
    return ApiClient(url);
  }

  Future<String> _rutaArchivoLocal() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbDir = Directory('${dir.path}/programa_caja_db');
    if (!await dbDir.exists()) await dbDir.create(recursive: true);
    return '${dbDir.path}/bonos_regalo.json';
  }

  /// Sube bonos del JSON local que aún no existan en el VPS (por código).
  Future<void> _migrarLocalSiHaceFalta(ApiClient client) async {
    final prefs = await SharedPreferences.getInstance();
    final path = await _rutaArchivoLocal();
    final file = File(path);
    final hayLocal = await file.exists();
    // Si el JSON local sigue ahí, reintentar aunque el flag esté marcado.
    if (prefs.getBool(_prefsMigracion) == true && !hayLocal) return;

    try {
      if (!hayLocal) {
        await prefs.setBool(_prefsMigracion, true);
        return;
      }

      final raw = jsonDecode(await file.readAsString());
      if (raw is! List || raw.isEmpty) {
        final archivado = File('$path.migrated');
        await file.rename(archivado.path);
        await prefs.setBool(_prefsMigracion, true);
        return;
      }

      final remotos = await client.listarBonosRegalo();
      final codigosRemotos = remotos
          .map((e) => (e['codigo'] as String? ?? '').toUpperCase())
          .where((c) => c.isNotEmpty)
          .toSet();

      var subidos = 0;
      var fallos = 0;
      for (final item in raw.whereType<Map>()) {
        final map = Map<String, dynamic>.from(item);
        final codigo = (map['codigo'] as String? ?? '').trim().toUpperCase();
        if (codigo.isEmpty || codigosRemotos.contains(codigo)) continue;
        try {
          await client.crearBonoRegalo({
            'codigo': codigo,
            'contenido': map['contenido'] ?? '',
            'canjeado': map['canjeado'] == true,
            if (map['creadoEn'] != null) 'creadoEn': map['creadoEn'],
            if (map['canjeadoEn'] != null) 'canjeadoEn': map['canjeadoEn'],
            if (map['notasCanje'] != null) 'notasCanje': map['notasCanje'],
          });
          codigosRemotos.add(codigo);
          subidos++;
        } catch (e) {
          fallos++;
          debugPrint('Migración bono $codigo: $e');
        }
      }

      if (fallos > 0) {
        debugPrint(
          'Migración bonos incompleta: $fallos fallos; se reintentará.',
        );
        return;
      }

      final archivado = File('$path.migrated');
      await file.rename(archivado.path);
      await prefs.setBool(_prefsMigracion, true);
      debugPrint(
        'Bonos regalo: migrados $subidos al VPS; local → ${archivado.path}',
      );
    } catch (e) {
      debugPrint('Migración bonos regalo omitida: $e');
      // No marcar como migrado: se reintentará en la próxima carga.
    }
  }

  Future<List<BonoRegalo>> listar() async {
    final client = await _cliente();
    try {
      await _migrarLocalSiHaceFalta(client);
      final raw = await client.listarBonosRegalo();
      return raw.map(BonoRegalo.fromJson).toList();
    } finally {
      client.dispose();
    }
  }

  Future<BonoRegalo> crear({required String contenido}) async {
    final texto = contenido.trim();
    if (texto.isEmpty) {
      throw ArgumentError('El contenido del bono no puede estar vacío');
    }
    final client = await _cliente();
    try {
      await _migrarLocalSiHaceFalta(client);
      final raw = await client.crearBonoRegalo({'contenido': texto});
      return BonoRegalo.fromJson(raw);
    } finally {
      client.dispose();
    }
  }

  Future<BonoRegalo?> buscarPorCodigo(String codigo) async {
    final client = await _cliente();
    try {
      final raw = await client.buscarBonoRegaloPorCodigo(codigo);
      if (raw == null) return null;
      return BonoRegalo.fromJson(raw);
    } finally {
      client.dispose();
    }
  }

  Future<BonoRegalo> marcarCanjeado({
    required String id,
    String? notas,
  }) async {
    final client = await _cliente();
    try {
      final raw = await client.canjearBonoRegalo(id, notas: notas);
      return BonoRegalo.fromJson(raw);
    } finally {
      client.dispose();
    }
  }

  Future<BonoRegalo> desmarcarCanje({required String id}) async {
    final client = await _cliente();
    try {
      final raw = await client.reactivarBonoRegalo(id);
      return BonoRegalo.fromJson(raw);
    } finally {
      client.dispose();
    }
  }
}
