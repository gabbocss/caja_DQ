import 'package:flutter_test/flutter_test.dart';
import 'package:programa_caja/features/bonos_regalo/domain/generador_codigo_bono.dart';

void main() {
  test('genera formato DQ-XXXX-XXXX sin caracteres ambiguos', () {
    final gen = GeneradorCodigoBono();
    final codigo = gen.generar();
    expect(codigo, matches(RegExp(r'^DQ-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(codigo.contains('O'), isFalse);
    expect(codigo.contains('I'), isFalse);
    expect(codigo.contains('L'), isFalse);
    expect(codigo.contains('0'), isFalse);
    expect(codigo.contains('1'), isFalse);
  });
}
