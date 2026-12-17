/// Bono regalo vendido: código único + contenido libre (importe, platos, etc.).
class BonoRegalo {
  final String id;
  /// Código legible para escribir en el borde del papel (ej. DQ-7K2M-9XP4).
  final String codigo;
  /// Texto libre: pack, importe, dedicación, lo que se quiera.
  final String contenido;
  final DateTime creadoEn;
  final bool canjeado;
  final DateTime? canjeadoEn;
  final String? notasCanje;

  const BonoRegalo({
    required this.id,
    required this.codigo,
    required this.contenido,
    required this.creadoEn,
    this.canjeado = false,
    this.canjeadoEn,
    this.notasCanje,
  });

  BonoRegalo copyWith({
    String? contenido,
    bool? canjeado,
    DateTime? canjeadoEn,
    String? notasCanje,
    bool limpiarCanje = false,
  }) {
    return BonoRegalo(
      id: id,
      codigo: codigo,
      contenido: contenido ?? this.contenido,
      creadoEn: creadoEn,
      canjeado: canjeado ?? this.canjeado,
      canjeadoEn: limpiarCanje ? null : (canjeadoEn ?? this.canjeadoEn),
      notasCanje: limpiarCanje ? null : (notasCanje ?? this.notasCanje),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'codigo': codigo,
        'contenido': contenido,
        'creadoEn': creadoEn.toIso8601String(),
        'canjeado': canjeado,
        if (canjeadoEn != null) 'canjeadoEn': canjeadoEn!.toIso8601String(),
        if (notasCanje != null && notasCanje!.isNotEmpty)
          'notasCanje': notasCanje,
      };

  factory BonoRegalo.fromJson(Map<String, dynamic> json) => BonoRegalo(
        id: '${json['id'] ?? ''}',
        codigo: json['codigo'] as String? ?? '',
        contenido: json['contenido'] as String? ?? '',
        creadoEn: DateTime.tryParse(json['creadoEn'] as String? ?? '') ??
            DateTime.now(),
        canjeado: json['canjeado'] as bool? ?? false,
        canjeadoEn: json['canjeadoEn'] != null
            ? DateTime.tryParse(json['canjeadoEn'] as String)
            : null,
        notasCanje: json['notasCanje'] as String?,
      );
}
