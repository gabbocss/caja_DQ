import '../../../core/models/reserva.dart';
import '../../../core/prefs/horarios_reservas_prefs.dart';
import 'franja_reserva.dart';

/// True si [fecha] cae en el mismo día civil que [ahora] (hora local).
bool esMismoDiaCivil(DateTime fecha, DateTime ahora) {
  final local = fecha.isUtc ? fecha.toLocal() : fecha;
  return local.year == ahora.year &&
      local.month == ahora.month &&
      local.day == ahora.day;
}

/// El sentado real (cuenta, cocina, mesa ocupada) solo aplica el día de llegada.
bool reservaEsDelDiaActual(Reserva reserva, [DateTime? ahora]) {
  return esMismoDiaCivil(reserva.fechaHoraLlegada, ahora ?? DateTime.now());
}

/// Mesas ya tomadas por otras reservas del mismo día y franja (comida/cena).
///
/// Incluye pendientes preasignadas y sentadas. Comida y cena pueden reutilizar
/// la misma mesa porque son servicios distintos.
Set<int> mesasOcupadasEnMismaFranja({
  required Reserva reserva,
  required List<Reserva> delDia,
  required HorariosReservas horarios,
}) {
  final franja = clasificarReserva(reserva, horarios);
  if (franja != FranjaReserva.comida && franja != FranjaReserva.cena) {
    return {};
  }

  final ocupadas = <int>{};
  for (final otra in delDia) {
    if (otra.id != null && otra.id == reserva.id) continue;
    if (otra.estado == EstadoReserva.cancelada ||
        otra.estado == EstadoReserva.cobrada) {
      continue;
    }
    if (otra.mesaAsignada == null || otra.numeroPersonas <= 0) continue;
    if (clasificarReserva(otra, horarios) != franja) continue;
    if (otra.estado == EstadoReserva.pendiente ||
        otra.estado == EstadoReserva.sentada) {
      ocupadas.add(otra.mesaAsignada!);
    }
  }
  return ocupadas;
}

/// True si otra reserva activa de la misma franja ya tiene esa mesa.
bool hayConflictoMesaEnFranja({
  required Reserva reserva,
  required int mesaNumero,
  required List<Reserva> delDia,
  required HorariosReservas horarios,
}) {
  return mesasOcupadasEnMismaFranja(
    reserva: reserva,
    delDia: delDia,
    horarios: horarios,
  ).contains(mesaNumero);
}
