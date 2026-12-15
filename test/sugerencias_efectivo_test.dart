import 'package:flutter_test/flutter_test.dart';
import 'package:programa_caja/features/pedidos/domain/sugerencias_efectivo.dart';

void main() {
  group('SugerenciasEfectivo.importesRecibidosSugeridos', () {
    test('€22 → 25, 30 y 50 como en el mockup', () {
      expect(
        SugerenciasEfectivo.importesRecibidosSugeridos(22),
        [25.0, 30.0, 50.0],
      );
    });

    test('cobro exacto múltiplo de 5 ofrece techos superiores', () {
      final s = SugerenciasEfectivo.importesRecibidosSugeridos(20);
      expect(s.length, 3);
      expect(s.every((v) => v > 20.009), isTrue);
      expect(s, containsAllInOrder([25.0, 30.0]));
    });

    test('importes inválidos → lista vacía', () {
      expect(SugerenciasEfectivo.importesRecibidosSugeridos(0), isEmpty);
      expect(SugerenciasEfectivo.importesRecibidosSugeridos(-1), isEmpty);
      expect(
        SugerenciasEfectivo.importesRecibidosSugeridos(double.nan),
        isEmpty,
      );
    });

    test('respeta max', () {
      expect(
        SugerenciasEfectivo.importesRecibidosSugeridos(22, max: 1),
        hasLength(1),
      );
    });
  });

  group('SugerenciasEfectivo.vuelto', () {
    test('calcula cambio correctamente', () {
      expect(
        SugerenciasEfectivo.vuelto(aCobrar: 22, recibido: 50),
        28.0,
      );
      expect(
        SugerenciasEfectivo.vuelto(aCobrar: 22, recibido: 22),
        0.0,
      );
    });

    test('recibido insuficiente → null', () {
      expect(
        SugerenciasEfectivo.vuelto(aCobrar: 22, recibido: 20),
        isNull,
      );
    });
  });
}
