import 'dart:math';

/// Genera códigos cortos y legibles a mano para el borde del bono.
///
/// Formato: `DQ-XXXX-XXXX` sin caracteres ambiguos (O/0, I/1/L).
class GeneradorCodigoBono {
  GeneradorCodigoBono({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  static const _alfabeto = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  String generar() {
    final a = _bloque(4);
    final b = _bloque(4);
    return 'DQ-$a-$b';
  }

  String _bloque(int longitud) {
    final buffer = StringBuffer();
    for (var i = 0; i < longitud; i++) {
      buffer.write(_alfabeto[_random.nextInt(_alfabeto.length)]);
    }
    return buffer.toString();
  }
}
