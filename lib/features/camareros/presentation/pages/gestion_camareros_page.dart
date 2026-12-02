import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/core.dart';
import '../../data/camareros_store_stub.dart'
    if (dart.library.io) '../../data/camareros_store.dart';
import '../../domain/camarero.dart';

/// Gestión de camareros: alta, PIN para ver QR personal, regeneración.
class GestionCamarerosPage extends StatefulWidget {
  const GestionCamarerosPage({super.key});

  @override
  State<GestionCamarerosPage> createState() => _GestionCamarerosPageState();
}

class _GestionCamarerosPageState extends State<GestionCamarerosPage> {
  final _store = CamarerosStore.instance;
  bool _cargando = true;
  List<Camarero> _lista = [];
  CamarerosRegenConfig _config = CamarerosRegenConfig.defaults;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    await _store.cargar();
    if (!mounted) return;
    setState(() {
      _lista = _store.camareros;
      _config = _store.config;
      _cargando = false;
    });
  }

  String get _baseUrl {
    final url = LocalServer.instance.serverUrl;
    if (url != null && url.isNotEmpty) return url;
    return serverUrl ?? 'http://localhost:8080';
  }

  String _urlQr(Camarero c) => '$_baseUrl/c/${c.token}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Row(
          children: [
            Icon(Icons.badge_outlined, color: Color(0xFF00D9A5)),
            SizedBox(width: 12),
            Text(
              'CAMAREROS',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _mostrarFormularioNuevo,
            icon: const Icon(Icons.person_add, color: Color(0xFF00D9A5)),
            tooltip: 'Añadir camarero',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _cargando
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF00D9A5)),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildPanelRegen(),
                const SizedBox(height: 20),
                if (_lista.isEmpty)
                  _buildVacio()
                else
                  ..._lista.map(_buildTarjetaCamarero),
              ],
            ),
    );
  }

  Widget _buildPanelRegen() {
    final last = _config.lastRegenAt;
    final lastTxt = last == null
        ? 'Nunca'
        : '${last.day.toString().padLeft(2, '0')}/'
            '${last.month.toString().padLeft(2, '0')}/'
            '${last.year} '
            '${last.hour.toString().padLeft(2, '0')}:'
            '${last.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF0F3460)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Códigos QR',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Última regeneración: $lastTxt',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _confirmarRegenerar,
            icon: const Icon(Icons.refresh),
            label: const Text('Regenerar todos los QR'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE94560),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Regenerar automáticamente',
              style: TextStyle(color: Colors.white, fontSize: 14),
            ),
            subtitle: Text(
              _config.autoEnabled
                  ? 'Cada día a ${_horaFmt(_config.hora, _config.minuto)}'
                  : 'Desactivado',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            value: _config.autoEnabled,
            activeThumbColor: const Color(0xFF00D9A5),
            onChanged: (v) async {
              await _store.guardarConfigRegen(
                _config.copyWith(autoEnabled: v),
              );
              await _cargar();
            },
          ),
          if (_config.autoEnabled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule, color: Color(0xFF4FC3F7)),
              title: const Text(
                'Hora de regeneración',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              trailing: Text(
                _horaFmt(_config.hora, _config.minuto),
                style: const TextStyle(
                  color: Color(0xFF00D9A5),
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              onTap: _elegirHoraAuto,
            ),
        ],
      ),
    );
  }

  String _horaFmt(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  Widget _buildVacio() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 64, color: Colors.white24),
          SizedBox(height: 16),
          Text(
            'No hay camareros',
            style: TextStyle(color: Colors.white54, fontSize: 16),
          ),
          SizedBox(height: 8),
          Text(
            'Añade uno y cada persona verá su QR con su PIN',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildTarjetaCamarero(Camarero c) {
    return Card(
      color: const Color(0xFF16213E),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF0F3460)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF00D9A5).withValues(alpha: 0.2),
          child: Text(
            c.nombre.isNotEmpty ? c.nombre[0].toUpperCase() : '?',
            style: const TextStyle(
              color: Color(0xFF00D9A5),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          c.nombre,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          c.activo ? 'Activo' : 'Inactivo',
          style: TextStyle(
            color: c.activo ? Colors.white54 : const Color(0xFFE94560),
            fontSize: 12,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Ver QR (pide PIN)',
              icon: const Icon(Icons.qr_code_2, color: Color(0xFF00D9A5)),
              onPressed: () => _verQrConPin(c),
            ),
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined, color: Colors.white70),
              onPressed: () => _mostrarFormularioEditar(c),
            ),
            IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline, color: Color(0xFFE94560)),
              onPressed: () => _confirmarEliminar(c),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmarRegenerar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text(
          'Regenerar todos los QR',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Se generarán nuevos códigos para todos los camareros. '
          'Los QR antiguos dejarán de funcionar de inmediato.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE94560),
              foregroundColor: Colors.white,
            ),
            child: const Text('Regenerar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _store.regenerarTodosLosTokens();
    await _cargar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('QR regenerados. Los enlaces antiguos ya no son válidos.'),
        backgroundColor: Color(0xFF00D9A5),
      ),
    );
  }

  Future<void> _elegirHoraAuto() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _config.hora, minute: _config.minuto),
    );
    if (picked == null || !mounted) return;
    await _store.guardarConfigRegen(
      _config.copyWith(hora: picked.hour, minuto: picked.minute),
    );
    await _cargar();
  }

  Future<void> _verQrConPin(Camarero c) async {
    final pin = await _pedirPin(titulo: 'PIN de ${c.nombre}');
    if (pin == null || !mounted) return;
    if (!_store.verificarPin(c.id, pin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PIN incorrecto'),
          backgroundColor: Color(0xFFE94560),
        ),
      );
      return;
    }
    if (!mounted) return;
    // Recargar por si se regeneraron tokens mientras tanto
    await _cargar();
    final actualizado = _store.porId(c.id);
    if (actualizado == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => _DialogoQrCamarero(
        nombre: actualizado.nombre,
        url: _urlQr(actualizado),
      ),
    );
  }

  Future<String?> _pedirPin({required String titulo}) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: Text(titulo, style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(color: Colors.white, letterSpacing: 4),
          decoration: const InputDecoration(
            labelText: 'PIN',
            labelStyle: TextStyle(color: Colors.white54),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF0F3460)),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF00D9A5)),
            ),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00D9A5),
              foregroundColor: const Color(0xFF1A1A2E),
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _mostrarFormularioNuevo() async {
    final datos = await _mostrarFormulario(
      titulo: 'Nuevo camarero',
      pedirPinObligatorio: true,
    );
    if (datos == null || !mounted) return;
    try {
      await _store.crear(nombre: datos.nombre, pin: datos.pin!);
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: const Color(0xFFE94560),
        ),
      );
    }
  }

  Future<void> _mostrarFormularioEditar(Camarero c) async {
    final datos = await _mostrarFormulario(
      titulo: 'Editar ${c.nombre}',
      nombreInicial: c.nombre,
      pedirPinObligatorio: false,
      pedirPinActualSiCambia: true,
      pinHint: 'Dejar vacío para no cambiar',
    );
    if (datos == null || !mounted) return;
    try {
      await _store.actualizar(
        id: c.id,
        nombre: datos.nombre,
        pinActual: datos.pinActual,
        pinNuevo: (datos.pin != null && datos.pin!.isNotEmpty) ? datos.pin : null,
      );
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: const Color(0xFFE94560),
        ),
      );
    }
  }

  Future<_FormCamarero?> _mostrarFormulario({
    required String titulo,
    String? nombreInicial,
    required bool pedirPinObligatorio,
    bool pedirPinActualSiCambia = false,
    String? pinHint,
  }) async {
    final nombreCtrl = TextEditingController(text: nombreInicial ?? '');
    final pinActualCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<_FormCamarero>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: Text(titulo, style: const TextStyle(color: Colors.white)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nombreCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  labelStyle: TextStyle(color: Colors.white54),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF0F3460)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D9A5)),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Obligatorio';
                  return null;
                },
              ),
              if (pedirPinActualSiCambia) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: pinActualCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: Colors.white, letterSpacing: 4),
                  decoration: const InputDecoration(
                    labelText: 'PIN actual',
                    hintText: 'Obligatorio si cambias el PIN',
                    hintStyle: TextStyle(color: Colors.white30),
                    labelStyle: TextStyle(color: Colors.white54),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF0F3460)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF00D9A5)),
                    ),
                  ),
                  validator: (v) {
                    final nuevo = pinCtrl.text.trim();
                    if (nuevo.isEmpty) return null;
                    final actual = v?.trim() ?? '';
                    if (actual.isEmpty) return 'Indica el PIN actual';
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(color: Colors.white, letterSpacing: 4),
                decoration: InputDecoration(
                  labelText: pedirPinObligatorio ? 'PIN (mín. 4)' : 'Nuevo PIN',
                  hintText: pinHint,
                  hintStyle: const TextStyle(color: Colors.white30),
                  labelStyle: const TextStyle(color: Colors.white54),
                  enabledBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF0F3460)),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D9A5)),
                  ),
                ),
                onChanged: (_) {
                  if (pedirPinActualSiCambia) {
                    formKey.currentState?.validate();
                  }
                },
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (pedirPinObligatorio && t.length < 4) {
                    return 'Mínimo 4 dígitos';
                  }
                  if (!pedirPinObligatorio && t.isNotEmpty && t.length < 4) {
                    return 'Mínimo 4 dígitos';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              final pinNuevo = pinCtrl.text.trim();
              Navigator.pop(
                ctx,
                _FormCamarero(
                  nombre: nombreCtrl.text.trim(),
                  pinActual: pinActualCtrl.text.trim().isEmpty
                      ? null
                      : pinActualCtrl.text.trim(),
                  pin: pinNuevo.isEmpty ? null : pinNuevo,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00D9A5),
              foregroundColor: const Color(0xFF1A1A2E),
            ),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    nombreCtrl.dispose();
    pinActualCtrl.dispose();
    pinCtrl.dispose();
    return result;
  }

  Future<void> _confirmarEliminar(Camarero c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Eliminar camarero', style: TextStyle(color: Colors.white)),
        content: Text(
          '¿Eliminar a ${c.nombre}? Su QR dejará de funcionar.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE94560),
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _store.eliminar(c.id);
    await _cargar();
  }
}

class _FormCamarero {
  _FormCamarero({required this.nombre, this.pinActual, this.pin});
  final String nombre;
  final String? pinActual;
  final String? pin;
}

class _DialogoQrCamarero extends StatelessWidget {
  const _DialogoQrCamarero({required this.nombre, required this.url});

  final String nombre;
  final String url;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF16213E),
      title: Text(
        'QR de $nombre',
        style: const TextStyle(color: Colors.white),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Escanea con el móvil para abrir la web de mesas',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: url,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              url,
              style: const TextStyle(color: Colors.white38, fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar', style: TextStyle(color: Color(0xFF00D9A5))),
        ),
      ],
    );
  }
}
