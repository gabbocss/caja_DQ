import 'package:flutter_test/flutter_test.dart';
import 'package:programa_caja/features/pedidos/domain/sugerencias_redondeo.dart';

void main() {
  group('SugerenciasRedondeo.unicaPara', () {
    test('2.80 → 3 (más de .50)', () {
      expect(SugerenciasRedondeo.unicaPara(2.80), 3.0);
      expect(SugerenciasRedondeo.para(2.80), [3.0]);
    });

    test('2.20 → 2 (menos de .50)', () {
      expect(SugerenciasRedondeo.unicaPara(2.20), 2.0);
      expect(SugerenciasRedondeo.para(2.20), [2.0]);
    });

    test('2.50 justo → nada', () {
      expect(SugerenciasRedondeo.unicaPara(2.50), isNull);
      expect(SugerenciasRedondeo.para(2.50), isEmpty);
    });

    test('3.00 entero → nada', () {
      expect(SugerenciasRedondeo.unicaPara(3.0), isNull);
      expect(SugerenciasRedondeo.para(3.0), isEmpty);
    });

    test('19.80 → 20', () {
      expect(SugerenciasRedondeo.unicaPara(19.80), 20.0);
    });
  });

  group('SugerenciasRedondeo.mensajeAlertaAjuste', () {
    test('2.80 → 3.10 alerta por superar entero', () {
      expect(
        SugerenciasRedondeo.mensajeAlertaAjuste(base: 2.80, objetivo: 3.10),
        isNotNull,
      );
    });

    test('2.80 → 3.00 sin alerta', () {
      expect(
        SugerenciasRedondeo.mensajeAlertaAjuste(base: 2.80, objetivo: 3.0),
        isNull,
      );
    });

    test('2.80 → 2.20 alerta por descuento > 10%', () {
      expect(
        SugerenciasRedondeo.mensajeAlertaAjuste(base: 2.80, objetivo: 2.20),
        contains('10'),
      );
    });

    test('2.80 → 2.60 sin alerta (< 10%)', () {
      expect(
        SugerenciasRedondeo.mensajeAlertaAjuste(base: 2.80, objetivo: 2.60),
        isNull,
      );
    });
  });
}
