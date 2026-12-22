import 'package:flutter_test/flutter_test.dart';
import 'package:programa_caja/core/models/reserva.dart';
import 'package:programa_caja/core/prefs/horarios_reservas_prefs.dart';
import 'package:programa_caja/features/reservas/domain/preasignacion_mesa.dart';

Reserva _reserva({
  required int id,
  required DateTime llegada,
  int personas = 2,
  int? mesa,
  EstadoReserva estado = EstadoReserva.pendiente,
}) {
  return Reserva.crear(
    nombreCliente: 'Cliente $id',
    numeroPersonas: personas,
    fechaHoraLlegada: llegada,
    mesaAsignada: mesa,
    estado: estado,
  )..id = id;
}

void main() {
  const horarios = HorariosReservas.defaults;
  final miercolesComida = DateTime(2026, 12, 23, 14, 0);
  final miercolesCena = DateTime(2026, 12, 23, 21, 0);

  test('reservaEsDelDiaActual distingue hoy de otro día', () {
    final hoy = DateTime(2026, 12, 22, 13, 0);
    final rHoy = _reserva(id: 1, llegada: DateTime(2026, 12, 22, 21, 0));
    final rOtro = _reserva(id: 2, llegada: miercolesComida);
    expect(reservaEsDelDiaActual(rHoy, hoy), isTrue);
    expect(reservaEsDelDiaActual(rOtro, hoy), isFalse);
  });

  test('comida y cena pueden compartir mesa el mismo día', () {
    final comida = _reserva(id: 1, llegada: miercolesComida, mesa: 7);
    final cena = _reserva(id: 2, llegada: miercolesCena);
    final ocupadas = mesasOcupadasEnMismaFranja(
      reserva: cena,
      delDia: [comida, cena],
      horarios: horarios,
    );
    expect(ocupadas.contains(7), isFalse);
  });

  test('otra reserva de la misma franja bloquea la mesa', () {
    final a = _reserva(id: 1, llegada: miercolesComida, mesa: 7);
    final b = _reserva(id: 2, llegada: DateTime(2026, 12, 23, 14, 30));
    expect(
      hayConflictoMesaEnFranja(
        reserva: b,
        mesaNumero: 7,
        delDia: [a, b],
        horarios: horarios,
      ),
      isTrue,
    );
  });

  test('la propia mesa preasignada no cuenta como conflicto', () {
    final a = _reserva(id: 1, llegada: miercolesComida, mesa: 7);
    final ocupadas = mesasOcupadasEnMismaFranja(
      reserva: a,
      delDia: [a],
      horarios: horarios,
    );
    expect(ocupadas.contains(7), isFalse);
  });

  test('cancelada o asporto no bloquean mesa', () {
    final cancelada = _reserva(
      id: 1,
      llegada: miercolesComida,
      mesa: 4,
      estado: EstadoReserva.cancelada,
    );
    final asporto = _reserva(
      id: 2,
      llegada: miercolesComida,
      personas: 0,
      mesa: 5,
    );
    final actual = _reserva(id: 3, llegada: miercolesComida);
    final ocupadas = mesasOcupadasEnMismaFranja(
      reserva: actual,
      delDia: [cancelada, asporto, actual],
      horarios: horarios,
    );
    expect(ocupadas, isEmpty);
  });
}
