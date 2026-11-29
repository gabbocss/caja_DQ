/// Camarero con token QR personal y PIN para ver su código.
class Camarero {
  Camarero({
    required this.id,
    required this.nombre,
    required this.pinHash,
    required this.token,
    this.activo = true,
  });

  final String id;
  final String nombre;
  final String pinHash;
  final String token;
  final bool activo;

  Camarero copyWith({
    String? id,
    String? nombre,
    String? pinHash,
    String? token,
    bool? activo,
  }) {
    return Camarero(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      pinHash: pinHash ?? this.pinHash,
      token: token ?? this.token,
      activo: activo ?? this.activo,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'pinHash': pinHash,
        'token': token,
        'activo': activo,
      };

  factory Camarero.fromJson(Map<String, dynamic> json) {
    return Camarero(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      pinHash: json['pinHash'] as String,
      token: json['token'] as String,
      activo: json['activo'] as bool? ?? true,
    );
  }
}

/// Configuración de regeneración automática de tokens QR de camareros.
class CamarerosRegenConfig {
  const CamarerosRegenConfig({
    this.autoEnabled = false,
    this.hora = 6,
    this.minuto = 0,
    this.lastRegenAt,
  });

  final bool autoEnabled;
  final int hora;
  final int minuto;
  final DateTime? lastRegenAt;

  static const defaults = CamarerosRegenConfig();

  CamarerosRegenConfig copyWith({
    bool? autoEnabled,
    int? hora,
    int? minuto,
    DateTime? lastRegenAt,
    bool clearLastRegen = false,
  }) {
    return CamarerosRegenConfig(
      autoEnabled: autoEnabled ?? this.autoEnabled,
      hora: hora ?? this.hora,
      minuto: minuto ?? this.minuto,
      lastRegenAt: clearLastRegen ? null : (lastRegenAt ?? this.lastRegenAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'autoEnabled': autoEnabled,
        'hora': hora,
        'minuto': minuto,
        'lastRegenAt': lastRegenAt?.toIso8601String(),
      };

  factory CamarerosRegenConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    return CamarerosRegenConfig(
      autoEnabled: json['autoEnabled'] as bool? ?? false,
      hora: (json['hora'] as num?)?.toInt() ?? 6,
      minuto: (json['minuto'] as num?)?.toInt() ?? 0,
      lastRegenAt: json['lastRegenAt'] != null
          ? DateTime.tryParse(json['lastRegenAt'] as String)
          : null,
    );
  }
}
