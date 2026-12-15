/// Sugerencias de importe recibido en efectivo para calcular el vuelto (puro).
///
/// No afecta al arqueo: a caja solo entra el [importe a cobrar]; el recibido
/// y el vuelto son informativos para el camarero.
class SugerenciasEfectivo {
  SugerenciasEfectivo._();

  /// Techos habituales de billete/redondeo en caja (euros).
  static const List<double> _pasos = [5, 10, 20, 50, 100];

  /// Hasta [max] importes ≥ [aCobrar], p. ej. €22 → 25, 30, 50.
  static List<double> importesRecibidosSugeridos(
    double aCobrar, {
    int max = 3,
  }) {
    if (!aCobrar.isFinite || aCobrar <= 0.009 || max <= 0) {
      return const [];
    }

    final candidatos = <double>[];

    void tryAdd(double valor) {
      final r = _redondearCentimos(valor);
      if (r + 0.009 < aCobrar) return;
      if (candidatos.any((c) => (c - r).abs() < 0.009)) return;
      candidatos.add(r);
    }

    for (final paso in _pasos) {
      var techo = (aCobrar / paso).ceilToDouble() * paso;
      // Si el cobro ya es múltiplo exacto, ofrecer el siguiente techo.
      if ((techo - aCobrar).abs() < 0.009) {
        techo += paso;
      }
      tryAdd(techo);
    }

    candidatos.sort();
    if (candidatos.length <= max) return List.unmodifiable(candidatos);

    // Dos techos bajos + un billete grande (50/100) como en el mockup.
    final bajos = candidatos.take(2).toList();
    final resto = candidatos.skip(2).toList();
    double? billete;
    for (final pref in [50.0, 100.0, 200.0]) {
      for (final c in resto) {
        if (c + 0.009 >= pref) {
          billete = c;
          break;
        }
      }
      if (billete != null) break;
    }
    billete ??= resto.first;

    final elegidos = <double>[...bajos, billete];
    elegidos.sort();
    // Por si el billete coincidía con un bajo.
    final unicos = <double>[];
    for (final v in elegidos) {
      if (unicos.any((u) => (u - v).abs() < 0.009)) continue;
      unicos.add(v);
      if (unicos.length >= max) break;
    }
    // Completar si faltan tras deduplicar.
    for (final c in candidatos) {
      if (unicos.length >= max) break;
      if (unicos.any((u) => (u - c).abs() < 0.009)) continue;
      unicos.add(c);
    }
    unicos.sort();
    return List.unmodifiable(unicos.take(max));
  }

  /// Vuelto: recibido − a cobrar (0 si insuficiente o inválido).
  static double? vuelto({
    required double aCobrar,
    required double recibido,
  }) {
    if (!aCobrar.isFinite ||
        !recibido.isFinite ||
        aCobrar < 0 ||
        recibido < 0) {
      return null;
    }
    if (recibido + 0.009 < aCobrar) return null;
    final v = _redondearCentimos(recibido - aCobrar);
    return v < 0 ? 0.0 : v;
  }

  static double _redondearCentimos(double v) =>
      double.parse(v.toStringAsFixed(2));
}
