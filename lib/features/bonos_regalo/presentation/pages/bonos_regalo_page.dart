import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../data/bonos_regalo_service.dart'
    if (dart.library.html) '../../data/bonos_regalo_service_stub.dart';
import '../../domain/entities/bono_regalo.dart';

/// Gestión de bonos regalo: generar código, texto libre y canje (solo desktop).
class BonosRegaloPage extends StatefulWidget {
  const BonosRegaloPage({super.key});

  @override
  State<BonosRegaloPage> createState() => _BonosRegaloPageState();
}

enum _FiltroBonos { todos, disponibles, canjeados }

class _BonosRegaloPageState extends State<BonosRegaloPage> {
  final _contenidoCtrl = TextEditingController();
  final _busquedaCtrl = TextEditingController();
  final _fmt = DateFormat('dd/MM/yyyy HH:mm');

  List<BonoRegalo> _bonos = [];
  bool _cargando = true;
  bool _creando = false;
  String? _error;
  _FiltroBonos _filtro = _FiltroBonos.todos;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _contenidoCtrl.dispose();
    _busquedaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final lista = await BonosRegaloService.instance.listar();
      if (!mounted) return;
      setState(() {
        _bonos = lista;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  List<BonoRegalo> get _filtrados {
    final q = _busquedaCtrl.text.trim().toUpperCase();
    return _bonos.where((b) {
      switch (_filtro) {
        case _FiltroBonos.disponibles:
          if (b.canjeado) return false;
        case _FiltroBonos.canjeados:
          if (!b.canjeado) return false;
        case _FiltroBonos.todos:
          break;
      }
      if (q.isEmpty) return true;
      return b.codigo.contains(q) ||
          b.contenido.toUpperCase().contains(q);
    }).toList();
  }

  Future<void> _crearBono() async {
    final texto = _contenidoCtrl.text.trim();
    if (texto.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escribe qué incluye el bono (importe, platos, etc.)'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _creando = true);
    try {
      final bono = await BonosRegaloService.instance.crear(contenido: texto);
      _contenidoCtrl.clear();
      await _cargar();
      if (!mounted) return;
      await _mostrarCodigoCreado(bono);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _creando = false);
    }
  }

  Future<void> _mostrarCodigoCreado(BonoRegalo bono) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text(
          'Bono creado',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Escribe este código en el borde del papel:',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            SelectableText(
              bono.codigo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF00D9A5),
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              bono.contenido,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: bono.codigo));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Código copiado'),
                  backgroundColor: Color(0xFF00D9A5),
                ),
              );
            },
            icon: const Icon(Icons.copy, color: Color(0xFF00D9A5)),
            label: const Text(
              'Copiar',
              style: TextStyle(color: Color(0xFF00D9A5)),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE94560),
            ),
            child: const Text('Hecho'),
          ),
        ],
      ),
    );
  }

  Future<void> _canjear(BonoRegalo bono) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text(
          '¿Marcar como canjeado?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Código ${bono.codigo}\n\n${bono.contenido}',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFB347),
            ),
            child: const Text('Canjear', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await BonosRegaloService.instance.marcarCanjeado(id: bono.id);
      await _cargar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Bono ${bono.codigo} canjeado'),
          backgroundColor: const Color(0xFF00D9A5),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _desmarcar(BonoRegalo bono) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text(
          '¿Reactivar bono?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'El código ${bono.codigo} volverá a estar disponible.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white54)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF00D9A5),
            ),
            child: const Text('Reactivar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await BonosRegaloService.instance.desmarcarCanje(id: bono.id);
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _copiarCodigo(String codigo) async {
    await Clipboard.setData(ClipboardData(text: codigo));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copiado: $codigo'),
        backgroundColor: const Color(0xFF00D9A5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _filtrados;
    final disponibles =
        _bonos.where((b) => !b.canjeado).length;
    final canjeados = _bonos.where((b) => b.canjeado).length;

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Row(
          children: [
            Icon(Icons.card_giftcard, color: Color(0xFFE94560)),
            SizedBox(width: 12),
            Text(
              'BONOS REGALO',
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
            onPressed: _cargando ? null : _cargar,
            icon: const Icon(Icons.refresh, color: Color(0xFF00D9A5)),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: _cargando
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFE94560)),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off,
                          color: Color(0xFFE94560),
                          size: 48,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          style: const TextStyle(color: Colors.white70),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _cargar,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFE94560),
                          ),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _formularioCrear(),
                    const SizedBox(height: 8),
                    const Text(
                      'Los bonos se guardan en el servidor central (VPS).',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                    const SizedBox(height: 20),
                    _resumen(disponibles, canjeados),
                    const SizedBox(height: 16),
                    _barraFiltros(),
                    const SizedBox(height: 12),
                    if (filtrados.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No hay bonos con este filtro.',
                          style: TextStyle(color: Colors.white38),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ...filtrados.map(_tarjetaBono),
                  ],
                ),
    );
  }

  Widget _formularioCrear() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE94560).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nuevo bono (ya pagado)',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Escribe lo que quieras: un importe, platos, dedicación… '
            'Al crear se genera el código para el borde del papel.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contenidoCtrl,
            maxLines: 5,
            minLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText:
                  'Ej.: Due porzioni di paella, 1 L sangria, 2 dolci…\n'
                  'o: Buono da 50 €',
              hintStyle: const TextStyle(color: Colors.white30),
              filled: true,
              fillColor: const Color(0xFF1A1A2E),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _creando ? null : _crearBono,
              icon: _creando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.qr_code_2),
              label: Text(_creando ? 'Generando…' : 'Generar código'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE94560),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resumen(int disponibles, int canjeados) {
    return Row(
      children: [
        Expanded(
          child: _chipResumen(
            'Disponibles',
            '$disponibles',
            const Color(0xFF00D9A5),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _chipResumen(
            'Canjeados',
            '$canjeados',
            const Color(0xFFFFB347),
          ),
        ),
      ],
    );
  }

  Widget _chipResumen(String etiqueta, String valor, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(etiqueta, style: const TextStyle(color: Colors.white54)),
          Text(
            valor,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _barraFiltros() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _busquedaCtrl,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, color: Colors.white38),
            hintText: 'Buscar por código o contenido',
            hintStyle: const TextStyle(color: Colors.white30),
            filled: true,
            fillColor: const Color(0xFF16213E),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            _chipFiltro('Todos', _FiltroBonos.todos),
            _chipFiltro('Disponibles', _FiltroBonos.disponibles),
            _chipFiltro('Canjeados', _FiltroBonos.canjeados),
          ],
        ),
      ],
    );
  }

  Widget _chipFiltro(String label, _FiltroBonos valor) {
    final seleccionado = _filtro == valor;
    return ChoiceChip(
      label: Text(label),
      selected: seleccionado,
      onSelected: (_) => setState(() => _filtro = valor),
      selectedColor: const Color(0xFFE94560),
      backgroundColor: const Color(0xFF16213E),
      labelStyle: TextStyle(
        color: seleccionado ? Colors.white : Colors.white54,
      ),
      side: BorderSide(
        color: seleccionado
            ? const Color(0xFFE94560)
            : Colors.white12,
      ),
    );
  }

  Widget _tarjetaBono(BonoRegalo bono) {
    final colorEstado =
        bono.canjeado ? const Color(0xFFFFB347) : const Color(0xFF00D9A5);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorEstado.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  bono.codigo,
                  style: TextStyle(
                    color: colorEstado,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copiar código',
                onPressed: () => _copiarCodigo(bono.codigo),
                icon: const Icon(Icons.copy, color: Colors.white38, size: 20),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colorEstado.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  bono.canjeado ? 'Canjeado' : 'Disponible',
                  style: TextStyle(
                    color: colorEstado,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            bono.contenido,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            'Creado: ${_fmt.format(bono.creadoEn)}'
            '${bono.canjeadoEn != null ? ' · Canje: ${_fmt.format(bono.canjeadoEn!)}' : ''}',
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: bono.canjeado
                ? TextButton(
                    onPressed: () => _desmarcar(bono),
                    child: const Text(
                      'Reactivar',
                      style: TextStyle(color: Color(0xFF00D9A5)),
                    ),
                  )
                : FilledButton(
                    onPressed: () => _canjear(bono),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFFB347),
                      foregroundColor: Colors.black,
                    ),
                    child: const Text('Marcar canjeado'),
                  ),
          ),
        ],
      ),
    );
  }
}
