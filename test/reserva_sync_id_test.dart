import 'package:flutter_test/flutter_test.dart';
import 'package:programa_caja/core/models/reserva.dart';

void main() {
  test('el alta de reserva no envía id para que el VPS asigne uno global', () {
    final reserva = Reserva.crear(
      nombreCliente: 'Andrea',
      numeroPersonas: 0,
      fechaHoraLlegada: DateTime(2026, 12, 22, 19),
      itemsReservados: const [],
    );

    expect(reserva.id, isNull);
    expect(reserva.toJson().containsKey('id'), isFalse);
    expect(reserva.numeroPersonas, 0);
  });

  test('la edición sí envía el id global de la reserva', () {
    final reserva = Reserva.crear(
      nombreCliente: 'Andrea',
      numeroPersonas: 0,
      fechaHoraLlegada: DateTime(2026, 12, 22, 19),
    )..id = 903;

    expect(reserva.toJson()['id'], 903);
  });
}
