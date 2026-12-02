import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../domain/camarero.dart';
import '../domain/pin_camarero.dart';

/// Persistencia local de camareros y regeneración de tokens QR.
///
/// No forma parte del flujo de pedidos Android/desktop: solo identidad web.
class CamarerosStore {
  CamarerosStore._();
  static final CamarerosStore instance = CamarerosStore._();

  static const _uuid = Uuid();
  static const _tokenChars =
      'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _tokenLength = 24;

  List<Camarero> _camareros = [];
  CamarerosRegenConfig _config = CamarerosRegenConfig.defaults;
  Timer? _autoRegenTimer;
  bool _cargado = false;

  /// Callback opcional tras regenerar (p. ej. invalidar sesiones web).
  void Function()? onTokensRegenerados;

  List<Camarero> get camareros => List.unmodifiable(_camareros);
  CamarerosRegenConfig get config => _config;

  Future<String> _rutaArchivo() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbDir = Directory('${dir.path}/programa_caja_db');
    if (!await dbDir.exists()) await dbDir.create(recursive: true);
    return '${dbDir.path}/camareros.json';
  }

  Future<void> cargar() async {
    if (_cargado) return;
    try {
      final path = await _rutaArchivo();
      final file = File(path);
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final list = json['camareros'] as List<dynamic>? ?? [];
        _camareros = list
            .map((e) => Camarero.fromJson(e as Map<String, dynamic>))
            .toList();
        _config = CamarerosRegenConfig.fromJson(
          json['regen'] as Map<String, dynamic>?,
        );
      }
    } catch (e) {
      debugPrint('Error cargando camareros: $e');
      _camareros = [];
      _config = CamarerosRegenConfig.defaults;
    }
    _cargado = true;
    _arrancarTimerAutoRegen();
  }

  Future<void> _guardar() async {
    final path = await _rutaArchivo();
    final file = File(path);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'camareros': _camareros.map((c) => c.toJson()).toList(),
        'regen': _config.toJson(),
      }),
    );
  }

  String _generarToken() {
    final rnd = Random.secure();
    return List.generate(
      _tokenLength,
      (_) => _tokenChars[rnd.nextInt(_tokenChars.length)],
    ).join();
  }

  Future<Camarero> crear({
    required String nombre,
    required String pin,
  }) async {
    await cargar();
    final nombreTrim = nombre.trim();
    if (nombreTrim.isEmpty) {
      throw ArgumentError('El nombre no puede estar vacío');
    }
    if (pin.trim().length < 4) {
      throw ArgumentError('El PIN debe tener al menos 4 dígitos');
    }
    final c = Camarero(
      id: _uuid.v4(),
      nombre: nombreTrim,
      pinHash: hashPinCamarero(pin),
      token: _generarToken(),
    );
    _camareros = [..._camareros, c];
    await _guardar();
    return c;
  }

  Future<Camarero> actualizar({
    required String id,
    String? nombre,
    String? pinActual,
    String? pinNuevo,
    bool? activo,
  }) async {
    await cargar();
    final idx = _camareros.indexWhere((c) => c.id == id);
    if (idx < 0) throw StateError('Camarero no encontrado');
    var c = _camareros[idx];
    if (nombre != null) {
      final n = nombre.trim();
      if (n.isEmpty) throw ArgumentError('El nombre no puede estar vacío');
      c = c.copyWith(nombre: n);
    }
    if (pinNuevo != null && pinNuevo.trim().isNotEmpty) {
      if (pinNuevo.trim().length < 4) {
        throw ArgumentError('El PIN debe tener al menos 4 dígitos');
      }
      final actual = pinActual?.trim() ?? '';
      if (actual.isEmpty) {
        throw ArgumentError('Debes indicar el PIN actual para cambiarlo');
      }
      if (!verificarPinCamarero(actual, c.pinHash)) {
        throw ArgumentError('PIN actual incorrecto');
      }
      c = c.copyWith(pinHash: hashPinCamarero(pinNuevo));
    }
    if (activo != null) c = c.copyWith(activo: activo);
    _camareros = [..._camareros]..[idx] = c;
    await _guardar();
    return c;
  }

  Future<void> eliminar(String id) async {
    await cargar();
    _camareros = _camareros.where((c) => c.id != id).toList();
    await _guardar();
  }

  /// Regenera todos los tokens. Los QR antiguos dejan de ser válidos.
  Future<void> regenerarTodosLosTokens() async {
    await cargar();
    _camareros = _camareros
        .map((c) => c.copyWith(token: _generarToken()))
        .toList();
    _config = _config.copyWith(lastRegenAt: DateTime.now());
    await _guardar();
    debugPrint('Tokens QR de camareros regenerados (${_camareros.length})');
    onTokensRegenerados?.call();
  }

  Future<void> guardarConfigRegen(CamarerosRegenConfig config) async {
    await cargar();
    _config = config;
    await _guardar();
    _arrancarTimerAutoRegen();
  }

  Camarero? porToken(String token) {
    if (token.isEmpty) return null;
    try {
      return _camareros.firstWhere(
        (c) => c.activo && c.token == token,
      );
    } catch (_) {
      return null;
    }
  }

  Camarero? porId(String id) {
    try {
      return _camareros.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  bool verificarPin(String id, String pin) {
    final c = porId(id);
    if (c == null) return false;
    return verificarPinCamarero(pin, c.pinHash);
  }

  void _arrancarTimerAutoRegen() {
    _autoRegenTimer?.cancel();
    _autoRegenTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _intentarAutoRegen();
    });
  }

  Future<void> _intentarAutoRegen() async {
    if (!_config.autoEnabled) return;
    final ahora = DateTime.now();
    if (ahora.hour != _config.hora || ahora.minute != _config.minuto) return;
    final last = _config.lastRegenAt;
    if (last != null &&
        last.year == ahora.year &&
        last.month == ahora.month &&
        last.day == ahora.day) {
      return;
    }
    try {
      await regenerarTodosLosTokens();
      debugPrint(
        'Auto-regeneración QR camareros a '
        '${_config.hora.toString().padLeft(2, '0')}:'
        '${_config.minuto.toString().padLeft(2, '0')}',
      );
    } catch (e) {
      debugPrint('Error en auto-regeneración QR camareros: $e');
    }
  }

  void detenerTimer() {
    _autoRegenTimer?.cancel();
    _autoRegenTimer = null;
  }
}
