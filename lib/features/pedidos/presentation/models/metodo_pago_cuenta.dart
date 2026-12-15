/// Forma de pago elegida en el modal de cobro.
enum MetodoPagoCuenta {
  efectivo,
  tarjeta,
  otros,
}

extension MetodoPagoCuentaExt on MetodoPagoCuenta {
  String get etiquetaImpresion {
    switch (this) {
      case MetodoPagoCuenta.efectivo:
        return 'efectivo';
      case MetodoPagoCuenta.tarjeta:
        return 'tarjeta';
      case MetodoPagoCuenta.otros:
        return 'otros';
    }
  }

  String get nombreUI {
    switch (this) {
      case MetodoPagoCuenta.efectivo:
        return 'Efectivo';
      case MetodoPagoCuenta.tarjeta:
        return 'Tarjeta';
      case MetodoPagoCuenta.otros:
        return 'Otros';
    }
  }
}
