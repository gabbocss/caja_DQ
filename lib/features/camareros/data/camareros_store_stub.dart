import '../domain/camarero.dart';

/// Stub para Web: la gestión de camareros solo corre en la caja (desktop).
class CamarerosStore {
  CamarerosStore._();
  static final CamarerosStore instance = CamarerosStore._();

  void Function()? onTokensRegenerados;

  List<Camarero> get camareros => const [];
  CamarerosRegenConfig get config => CamarerosRegenConfig.defaults;

  Future<void> cargar() async {}

  Future<Camarero> crear({required String nombre, required String pin}) async {
    throw UnsupportedError('Camareros solo en la caja');
  }

  Future<Camarero> actualizar({
    required String id,
    String? nombre,
    String? pinActual,
    String? pinNuevo,
    bool? activo,
  }) async {
    throw UnsupportedError('Camareros solo en la caja');
  }

  Future<void> eliminar(String id) async {
    throw UnsupportedError('Camareros solo en la caja');
  }

  Future<void> regenerarTodosLosTokens() async {
    throw UnsupportedError('Camareros solo en la caja');
  }

  Future<void> guardarConfigRegen(CamarerosRegenConfig config) async {
    throw UnsupportedError('Camareros solo en la caja');
  }

  Camarero? porToken(String token) => null;
  Camarero? porId(String id) => null;
  bool verificarPin(String id, String pin) => false;
  void detenerTimer() {}
}
