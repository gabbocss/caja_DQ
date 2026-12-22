import '../domain/entities/bono_regalo.dart';

/// Stub de [BonosRegaloService] para compilación web.
class BonosRegaloService {
  static final BonosRegaloService instance = BonosRegaloService._();
  BonosRegaloService._();

  Future<void> sincronizarAlInicio() async {}

  Future<List<BonoRegalo>> listar() async {
    throw UnsupportedError('Bonos regalo solo disponibles en escritorio');
  }

  Future<BonoRegalo> crear({required String contenido}) async {
    throw UnsupportedError('Bonos regalo solo disponibles en escritorio');
  }

  Future<BonoRegalo?> buscarPorCodigo(String codigo) async => null;

  Future<BonoRegalo> marcarCanjeado({
    required String id,
    String? notas,
  }) async {
    throw UnsupportedError('Bonos regalo solo disponibles en escritorio');
  }

  Future<BonoRegalo> desmarcarCanje({required String id}) async {
    throw UnsupportedError('Bonos regalo solo disponibles en escritorio');
  }
}
