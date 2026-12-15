/// Sugerencia única de redondeo a euro entero (puro).
class SugerenciasRedondeo {
  SugerenciasRedondeo._();

  /// Descuento máximo sin alerta (10 %).
  static const umbralDescuentoAlerta = 0.10;

  /// Una sola sugerencia según la parte decimal:
  /// - más de 0,50 → siguiente entero
  /// - menos de 0,50 → entero inferior
  /// - justo 0,50 o ya entero → ninguna
  static List<double> para(double importe, {int max = 1}) {
    final unica = unicaPara(importe);
    if (unica == null) return const [];
    return List.unmodifiable([unica]);
  }

  /// Euro entero sugerido, o `null` si no aplica redondeo.
  static double? unicaPara(double importe) {
    if (!importe.isFinite || importe <= 0.009) return null;

    final entero = importe.floorToDouble();
    final fraccion = importe - entero;

    // Ya es entero exacto → no sugerir.
    if (fraccion.abs() < 0.009) return null;
    // Justo .50 → no sugerir.
    if ((fraccion - 0.5).abs() < 0.009) return null;

    if (fraccion > 0.5) {
      return entero + 1;
    }
    // fraccion < 0.5
    if (entero <= 0.009) return null;
    return entero;
  }

  /// Tope de redondeo al alza “normal”: siguiente entero (≥ base).
  ///
  /// P. ej. 2,80 → 3; 2,20 → 3; 3,00 → 3. Por encima de esto = alerta.
  static double techoRedondeoSuperior(double base) {
    if (!base.isFinite || base <= 0) return 0;
    final entero = base.floorToDouble();
    final fraccion = base - entero;
    if (fraccion.abs() < 0.009) return base;
    return entero + 1;
  }

  /// Mensaje de alerta si el ajuste es excesivo; `null` si es razonable.
  ///
  /// - Subida por encima del entero superior (p. ej. 2,80 → 3,10).
  /// - Bajada de más del 10 % (p. ej. 2,80 → 2,20).
  static String? mensajeAlertaAjuste({
    required double base,
    required double objetivo,
  }) {
    if (!base.isFinite ||
        !objetivo.isFinite ||
        base <= 0.009 ||
        objetivo <= 0.009) {
      return null;
    }
    if ((objetivo - base).abs() < 0.009) return null;

    final techo = techoRedondeoSuperior(base);
    if (objetivo > techo + 0.009) {
      return 'El importe (€${objetivo.toStringAsFixed(2)}) supera el '
          'redondeo al entero (€${techo.toStringAsFixed(2)}).';
    }

    final descuentoPct = (base - objetivo) / base;
    if (descuentoPct > umbralDescuentoAlerta + 1e-9) {
      final pct = (descuentoPct * 100).toStringAsFixed(0);
      return 'El descuento es del $pct % '
          '(más del ${(umbralDescuentoAlerta * 100).toStringAsFixed(0)} %).';
    }

    return null;
  }
}
