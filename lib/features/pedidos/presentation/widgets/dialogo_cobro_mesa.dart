import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/division_cuenta.dart';
import '../../domain/sugerencias_efectivo.dart';
import '../models/metodo_pago_cuenta.dart';

/// Resultado al confirmar cobro desde el modal rediseñado.
class ResultadoDialogoCobro {
  final MetodoPagoCuenta metodo;
  final double importeACobrar;
  final double? importeRecibidoEfectivo;

  /// Nº de cuotas que se saldan de golpe (0 = cobro total/personalizado sin cuotas).
  final int cuotasCobradas;

  /// `true` si el importe viene de la columna de división.
  final bool esCobroCuotas;

  const ResultadoDialogoCobro({
    required this.metodo,
    required this.importeACobrar,
    this.importeRecibidoEfectivo,
    this.cuotasCobradas = 0,
    this.esCobroCuotas = false,
  });
}

/// Modal de cobro en dos columnas (desktop): pagos a la izquierda, cuotas a la derecha.
class DialogoCobroMesa extends StatefulWidget {
  final int mesaNumero;
  final double pendienteInicial;
  final int personasIniciales;
  final double? cuotaAcordadaInicial;

  /// Aplica descuento con el nº de personas actual del diálogo.
  final Future<({double pendiente, double? importeSugerido, double? cuotaAcordada})?>
      Function(int personas) onAbrirDescuento;

  /// Confirma el cobro. `true` = total, `false` = parcial, `null` = error.
  final Future<bool?> Function(ResultadoDialogoCobro resultado) onConfirmar;

  final double Function() leerPendienteActual;
  final int Function() leerPersonasActual;
  final double? Function() leerCuotaAcordadaActual;
  final void Function(int personas) onPersonasChanged;

  const DialogoCobroMesa({
    super.key,
    required this.mesaNumero,
    required this.pendienteInicial,
    required this.personasIniciales,
    this.cuotaAcordadaInicial,
    required this.onAbrirDescuento,
    required this.onConfirmar,
    required this.leerPendienteActual,
    required this.leerPersonasActual,
    required this.leerCuotaAcordadaActual,
    required this.onPersonasChanged,
  });

  static Future<void> mostrar({
    required BuildContext context,
    required int mesaNumero,
    required double pendienteInicial,
    required int personasIniciales,
    double? cuotaAcordadaInicial,
    required Future<
            ({double pendiente, double? importeSugerido, double? cuotaAcordada})?>
        Function(int personas) onAbrirDescuento,
    required Future<bool?> Function(ResultadoDialogoCobro resultado) onConfirmar,
    required double Function() leerPendienteActual,
    required int Function() leerPersonasActual,
    required double? Function() leerCuotaAcordadaActual,
    required void Function(int personas) onPersonasChanged,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DialogoCobroMesa(
        mesaNumero: mesaNumero,
        pendienteInicial: pendienteInicial,
        personasIniciales: personasIniciales,
        cuotaAcordadaInicial: cuotaAcordadaInicial,
        onAbrirDescuento: onAbrirDescuento,
        onConfirmar: onConfirmar,
        leerPendienteActual: leerPendienteActual,
        leerPersonasActual: leerPersonasActual,
        leerCuotaAcordadaActual: leerCuotaAcordadaActual,
        onPersonasChanged: onPersonasChanged,
      ),
    );
  }

  @override
  State<DialogoCobroMesa> createState() => _DialogoCobroMesaState();
}

class _DialogoCobroMesaState extends State<DialogoCobroMesa> {
  static const _bg = Color(0xFF16213E);
  static const _card = Color(0xFF0F3460);
  static const _accent = Color(0xFF00D9A5);
  static const _danger = Color(0xFFE57373);

  late double _pendiente;
  late double _pendienteAlAbrir;
  late int _personas;
  double? _cuotaAcordada;

  late TextEditingController _importeController;
  late TextEditingController _recibidoController;

  MetodoPagoCuenta? _metodo;
  bool _importePersonalizado = false;
  bool _procesando = false;

  /// Cuotas a cobrar de golpe (contador de la derecha).
  int _numCuotas = 1;

  /// Cuotas enviadas al lado izquierdo (0 = cobro total / no por cuotas).
  int _cuotasEnviadas = 0;

  @override
  void initState() {
    super.initState();
    _pendiente = widget.pendienteInicial;
    _pendienteAlAbrir = widget.pendienteInicial;
    _personas = widget.personasIniciales.clamp(1, 99);
    _cuotaAcordada = widget.cuotaAcordadaInicial;
    _numCuotas = 1;
    _importeController = TextEditingController(
      text: _pendiente > 0.009 ? _pendiente.toStringAsFixed(2) : '',
    );
    _recibidoController = TextEditingController();
  }

  @override
  void dispose() {
    _importeController.dispose();
    _recibidoController.dispose();
    super.dispose();
  }

  double get _parteTeorica =>
      DivisionCuenta.partePorPersona(_pendiente, _personas);

  double get _cuotaUnitaria => DivisionCuenta.importeSugerido(
        pendiente: _pendiente,
        personas: _personas,
        cuotaAcordada: _cuotaAcordada,
      );

  double _importeDeNCuotas(int n) {
    if (n <= 0) return 0;
    final bruto = _cuotaUnitaria * n;
    if (n >= _personas) {
      // Últimas cuotas: con cuota fijada puede quedar resto a condonar.
      return bruto < _pendiente ? bruto : _pendiente;
    }
    return bruto < _pendiente ? bruto : _pendiente;
  }

  double get _aCobrar {
    if (_importePersonalizado) {
      final v = _parseImporte(_importeController) ?? 0;
      // Redondeo al alza del total: a caja solo el pendiente; el resto es vuelto.
      if (_cuotasEnviadas <= 0 && v > _pendiente + 0.009) {
        return _pendiente;
      }
      return v;
    }
    return _pendiente;
  }

  /// Importe del campo (puede ser redondeo > pendiente para calcular vuelto).
  double get _importeCampo =>
      _parseImporte(_importeController) ?? _aCobrar;

  double get _cobradoSesion {
    final v = _pendienteAlAbrir - _pendiente;
    return v > 0.009 ? v : 0.0;
  }

  double? _parseImporte(TextEditingController c) {
    final t = c.text.replaceAll(',', '.').trim().toLowerCase();
    if (t.isEmpty || t == 'infinity' || t == 'nan') return null;
    final v = double.tryParse(t);
    if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
    return v;
  }

  double? get _recibido => _parseImporte(_recibidoController);

  double? get _vuelto {
    final r = _recibido;
    if (r == null) return null;
    return SugerenciasEfectivo.vuelto(aCobrar: _aCobrar, recibido: r);
  }

  List<double> get _sugerencias =>
      SugerenciasEfectivo.importesRecibidosSugeridos(_aCobrar);

  void _sincronizarRecibidoSiEfectivo() {
    if (_metodo != MetodoPagoCuenta.efectivo) return;
    // Si el ajuste redondeó al alza, el recibido es ese importe (vuelto = diferencia).
    final recibido = _importePersonalizado && _cuotasEnviadas <= 0
        ? _importeCampo
        : _aCobrar;
    if (recibido > 0.009) {
      _recibidoController.text = recibido.toStringAsFixed(2);
    }
  }

  void _seleccionarMetodo(MetodoPagoCuenta metodo) {
    setState(() {
      _metodo = metodo;
      if (!_importePersonalizado) {
        _importeController.text = _pendiente.toStringAsFixed(2);
        _cuotasEnviadas = 0;
      }
      _sincronizarRecibidoSiEfectivo();
    });
  }

  void _activarImportePersonalizado() {
    setState(() {
      _importePersonalizado = true;
      _cuotasEnviadas = 0;
      if (_importeController.text.trim().isEmpty && _pendiente > 0.009) {
        _importeController.text = _pendiente.toStringAsFixed(2);
      }
      _sincronizarRecibidoSiEfectivo();
    });
  }

  /// Envía (cuota × N) al importe del lado izquierdo para cobrar.
  void _enviarCuotasAIzquierda() {
    final n = _numCuotas.clamp(1, _personas);
    final importe = _importeDeNCuotas(n);
    if (importe <= 0.009) return;
    setState(() {
      _importePersonalizado = true;
      _cuotasEnviadas = n;
      _importeController.text = importe.toStringAsFixed(2);
      _sincronizarRecibidoSiEfectivo();
    });
  }

  void _aplicarSugerenciaRecibido(double importe) {
    setState(() {
      _metodo = MetodoPagoCuenta.efectivo;
      _recibidoController.text = importe.toStringAsFixed(2);
    });
  }

  void _cambiarPersonas(int nuevo) {
    final n = nuevo.clamp(1, 99);
    setState(() {
      _personas = n;
      // Cambiar personas invalida la cuota fija (misma regla que antes).
      _cuotaAcordada = null;
      _numCuotas = _numCuotas.clamp(1, n);
      _cuotasEnviadas = 0;
      _importePersonalizado = false;
      _sincronizarRecibidoSiEfectivo();
    });
    widget.onPersonasChanged(n);
  }

  void _cambiarNumCuotas(int nuevo) {
    setState(() {
      _numCuotas = nuevo.clamp(1, _personas);
    });
  }

  Future<void> _abrirDescuento() async {
    if (_procesando) return;
    setState(() => _procesando = true);
    final resultado = await widget.onAbrirDescuento(_personas);
    if (!mounted) return;
    if (resultado == null) {
      setState(() => _procesando = false);
      return;
    }
    if (resultado.pendiente <= 0.009) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _procesando = false;
      _pendiente = resultado.pendiente;
      _metodo = null;
      _recibidoController.clear();
      if (resultado.cuotaAcordada != null) {
        // Ajuste por cuota: fija la cuota y deja lista para enviar al cobro.
        _cuotaAcordada = resultado.cuotaAcordada;
        _importePersonalizado = false;
        _cuotasEnviadas = 0;
        _numCuotas = 1;
      } else if (resultado.importeSugerido != null &&
          resultado.importeSugerido! > 0.009) {
        // Ajuste del total: importe a cobrar en la izquierda.
        _importePersonalizado = true;
        _cuotasEnviadas = 0;
        _importeController.text =
            resultado.importeSugerido!.toStringAsFixed(2);
        _sincronizarRecibidoSiEfectivo();
      } else {
        _cuotaAcordada = widget.leerCuotaAcordadaActual();
        _importePersonalizado = false;
        _cuotasEnviadas = 0;
        _numCuotas = 1;
        _importeController.text = resultado.pendiente.toStringAsFixed(2);
      }
    });
  }

  Future<void> _finalizar() async {
    if (_procesando) return;
    if (_pendiente <= 0.009) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay importe pendiente válido en la mesa'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final metodo = _metodo;
    if (metodo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Elija tarjeta o efectivo'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final aCobrar = _aCobrar;
    if (aCobrar <= 0.009) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Seleccione cuotas o introduzca un importe válido',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    double? recibido;
    if (metodo == MetodoPagoCuenta.efectivo) {
      recibido = _recibido;
      if (recibido == null || recibido + 0.009 < aCobrar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Importe recibido insuficiente'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }

    final esCuotas = _cuotasEnviadas >= 1;
    final nCuotas = esCuotas ? _cuotasEnviadas : 0;

    setState(() => _procesando = true);
    final resultado = await widget.onConfirmar(
      ResultadoDialogoCobro(
        metodo: metodo,
        importeACobrar: aCobrar,
        importeRecibidoEfectivo: recibido,
        cuotasCobradas: nCuotas,
        esCobroCuotas: esCuotas,
      ),
    );
    if (!mounted) return;

    if (resultado == true) {
      Navigator.of(context).pop();
      return;
    }
    if (resultado == false) {
      final nuevo = widget.leerPendienteActual();
      if (nuevo <= 0.009) {
        Navigator.of(context).pop();
        return;
      }
      final personasNuevas = widget.leerPersonasActual().clamp(1, 99);
      setState(() {
        _procesando = false;
        _pendiente = nuevo;
        _personas = personasNuevas;
        _cuotaAcordada = widget.leerCuotaAcordadaActual();
        _metodo = null;
        _importePersonalizado = false;
        _cuotasEnviadas = 0;
        _numCuotas = 1;
        _importeController.text = nuevo.toStringAsFixed(2);
        _recibidoController.clear();
      });
      return;
    }
    setState(() => _procesando = false);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    // ~5 % más pequeña que la versión anterior (0.78 / 0.88).
    final ancho = (media.width * 0.74).clamp(700.0, 960.0);
    final alto = (media.height * 0.84).clamp(520.0, 760.0);

    return Dialog(
      backgroundColor: _bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: ancho,
        height: alto,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cabecera(),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 11, child: _columnaIzquierda()),
                    const SizedBox(width: 12),
                    Expanded(flex: 10, child: _columnaDerecha()),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cabecera() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            'Cobro — Mesa ${widget.mesaNumero}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          'Pendiente: €${_pendiente.toStringAsFixed(2)}',
          style: const TextStyle(
            color: _accent,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _columnaIzquierda() {
    final aCobrar = _aCobrar;
    final etiquetaImporte = aCobrar > 0.009
        ? '€${aCobrar.toStringAsFixed(2)}'
        : '€${_pendiente.toStringAsFixed(2)}';

    return Container(
      clipBehavior: Clip.hardEdge,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: _card.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '¿Cómo pagan?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _cardMetodo(
                    metodo: MetodoPagoCuenta.tarjeta,
                    titulo: 'TARJETA',
                    icon: Icons.credit_card,
                    importeLabel: etiquetaImporte,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _cardMetodo(
                    metodo: MetodoPagoCuenta.efectivo,
                    titulo: 'EFECTIVO',
                    icon: Icons.payments_outlined,
                    importeLabel: etiquetaImporte,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _botonSecundario(
                    icon: Icons.receipt_long_outlined,
                    label: 'Importe Personalizado',
                    seleccionado: _importePersonalizado,
                    onTap: _procesando ? null : _activarImportePersonalizado,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _botonSecundario(
                    icon: Icons.sell_outlined,
                    label: 'Ajuste',
                    onTap: _procesando ? null : _abrirDescuento,
                  ),
                ),
              ],
            ),
            if (_importePersonalizado) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _importeController,
                enabled: !_procesando,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  labelText: 'Importe a cobrar',
                  labelStyle: const TextStyle(color: Colors.white54, fontSize: 13),
                  prefixText: '€ ',
                  prefixStyle: const TextStyle(color: _accent, fontSize: 20),
                  filled: true,
                  fillColor: _card,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _accent, width: 1.5),
                  ),
                ),
                onChanged: (_) {
                  setState(() {
                    _cuotasEnviadas = 0;
                    _sincronizarRecibidoSiEfectivo();
                  });
                },
              ),
            ],
            if (_metodo == MetodoPagoCuenta.efectivo) ...[
              const SizedBox(height: 10),
              _bloqueVuelto(),
            ],
            if (_metodo == MetodoPagoCuenta.tarjeta) ...[
              const SizedBox(height: 10),
              Text(
                'Cobre €${aCobrar.toStringAsFixed(2)} en el datáfono',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.orange.shade200, fontSize: 13),
              ),
            ],
            if (_procesando) ...[
              const SizedBox(height: 12),
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    color: _accent,
                    strokeWidth: 2.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bloqueVuelto() {
    final sugerencias = _sugerencias;
    final vuelto = _vuelto;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Cálculo rápido de efectivo',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in sugerencias)
              OutlinedButton(
                onPressed:
                    _procesando ? null : () => _aplicarSugerenciaRecibido(s),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accent,
                  side: const BorderSide(color: _accent),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                ),
                child: Text(
                  '+ €${s == s.roundToDouble() ? s.toStringAsFixed(0) : s.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _recibidoController,
                enabled: !_procesando,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: InputDecoration(
                  labelText: 'Recibido',
                  labelStyle: const TextStyle(color: Colors.white54, fontSize: 13),
                  prefixText: '€ ',
                  prefixStyle:
                      const TextStyle(color: Colors.white70, fontSize: 16),
                  filled: true,
                  fillColor: _card,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Cambio',
                  labelStyle: const TextStyle(color: Colors.white54, fontSize: 13),
                  filled: true,
                  fillColor: _card,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  vuelto == null ? '...' : '€${vuelto.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: vuelto == null ? Colors.white38 : _accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _cardMetodo({
    required MetodoPagoCuenta metodo,
    required String titulo,
    required IconData icon,
    required String importeLabel,
  }) {
    final sel = _metodo == metodo;
    return Material(
      color: sel ? _accent.withValues(alpha: 0.18) : _card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: _procesando ? null : () => _seleccionarMetodo(metodo),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: sel ? _accent : Colors.white24,
              width: sel ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: sel ? _accent : Colors.white70, size: 26),
              const SizedBox(height: 6),
              Text(
                titulo,
                style: TextStyle(
                  color: sel ? _accent : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                importeLabel,
                style: TextStyle(
                  color: sel ? _accent : Colors.white70,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botonSecundario({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool seleccionado = false,
  }) {
    return Material(
      color: seleccionado ? _accent.withValues(alpha: 0.12) : _card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: seleccionado ? _accent : Colors.white24,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: Colors.white70, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _columnaDerecha() {
    final cuota = _cuotaUnitaria;
    final teorica = _parteTeorica;
    final importeCuotas = _importeDeNCuotas(_numCuotas);

    return Container(
      clipBehavior: Clip.hardEdge,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _card.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Dividir de forma rápida',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          // Personas + / −
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: _procesando || _personas <= 1
                    ? null
                    : () => _cambiarPersonas(_personas - 1),
                icon: const Icon(Icons.remove_circle_outline),
                color: Colors.white70,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    Text(
                      '$_personas',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _personas == 1 ? 'persona' : 'personas',
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _procesando || _personas >= 99
                    ? null
                    : () => _cambiarPersonas(_personas + 1),
                icon: const Icon(Icons.add_circle_outline),
                color: Colors.white70,
              ),
            ],
          ),
          Text(
            _cuotaAcordada != null
                ? 'Cuota fijada: €${cuota.toStringAsFixed(2)}'
                    ' (teórica €${teorica.toStringAsFixed(2)})'
                : '€${cuota.toStringAsFixed(2)} por persona',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _accent,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_cuotaAcordada != null)
            TextButton(
              onPressed: _procesando
                  ? null
                  : () {
                      widget.onPersonasChanged(_personas);
                      setState(() => _cuotaAcordada = null);
                    },
              child: const Text(
                'Quitar cuota fija',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          // Cuotas a cobrar de golpe + / −
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: _procesando || _numCuotas <= 1
                      ? null
                      : () => _cambiarNumCuotas(_numCuotas - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                  color: Colors.white70,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    children: [
                      Text(
                        'Cuotas: $_numCuotas',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '€${importeCuotas.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: _accent,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _procesando || _numCuotas >= _personas
                      ? null
                      : () => _cambiarNumCuotas(_numCuotas + 1),
                  icon: const Icon(Icons.add_circle_outline),
                  color: Colors.white70,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: _cuotasEnviadas > 0 ? 0.4 : 1,
            child: FilledButton.icon(
              onPressed: _procesando || importeCuotas <= 0.009
                  ? null
                  : _enviarCuotasAIzquierda,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.black87,
                disabledBackgroundColor: _accent.withValues(alpha: 0.5),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.arrow_back, size: 20),
              label: Text(
                'Usar €${importeCuotas.toStringAsFixed(2)} en el cobro',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _procesando
                ? null
                : () => setState(() {
                      _cuotasEnviadas = 0;
                      _importePersonalizado = false;
                      _importeController.text = _pendiente.toStringAsFixed(2);
                      _sincronizarRecibidoSiEfectivo();
                    }),
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  _cuotasEnviadas > 0 ? _danger : Colors.white54,
              side: BorderSide(
                color: _cuotasEnviadas > 0 ? _danger : Colors.transparent,
                width: _cuotasEnviadas > 0 ? 1.5 : 0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Cobrar pendiente total (sin cuotas)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const Spacer(),
          Row(
            children: [
              const Text(
                'Cobrado:',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const Spacer(),
              Text(
                '€${_cobradoSesion.toStringAsFixed(2)} / €${_pendienteAlAbrir.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    return Row(
      children: [
        TextButton(
          onPressed: _procesando ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: _danger),
          child: const Text(
            'Cancelar',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
        const Spacer(),
        FilledButton(
          onPressed: _procesando || _metodo == null ? null : _finalizar,
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            foregroundColor: Colors.black87,
            disabledBackgroundColor: _accent.withValues(alpha: 0.35),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Finalizar y Cobrar',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        ),
      ],
    );
  }
}
