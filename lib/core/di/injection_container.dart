import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:get_it/get_it.dart';

// Stub por defecto; implementación real cuando hay dart.library.io
import '../database/database_service_web.dart' if (dart.library.io) '../database/database_service.dart';
import '../network/local_server_web.dart' if (dart.library.io) '../network/local_server.dart';
import '../network/api_client.dart';
import '../../features/cocina/domain/repositories/cocina_repository.dart';
import '../../features/cocina/data/repositories/cocina_repository_impl.dart';
import '../../features/cocina/data/repositories/cocina_repository_api.dart';
import '../services/reserva_sync_service.dart';
import '../services/reserva_vps_polling_service.dart';
import '../utils/platform_utils.dart';
import '../../features/caja/data/caja_service.dart' if (dart.library.html) '../../features/caja/data/caja_service_stub.dart';
import '../../features/bonos_regalo/data/bonos_regalo_service.dart'
    if (dart.library.html) '../../features/bonos_regalo/data/bonos_regalo_service_stub.dart';

/// Contenedor de inyección de dependencias usando GetIt
/// 
/// Centraliza la creación y acceso a servicios en toda la aplicación
final GetIt sl = GetIt.instance;

/// Indica si esta instancia actúa como servidor (Windows/Linux) o cliente (Android)
bool _isServer = false;

/// Verifica si la app está configurada como servidor
bool get isServer => _isServer;

/// URL del servidor cuando actuamos como cliente
String? _serverUrl;

/// Obtiene la URL del servidor configurada
String? get serverUrl => _serverUrl;

/// Inicializa todas las dependencias de la aplicación
/// 
/// [asServer]: true si esta instancia será el servidor principal (Windows/Linux)
/// [remoteServerUrl]: URL del servidor si actuamos como cliente
Future<void> initializeDependencies({
  bool asServer = false,
  String? remoteServerUrl,
}) async {
  _isServer = asServer;
  _serverUrl = remoteServerUrl;

  // ==================== SERVICIOS CORE ====================

  // Registrar DatabaseService solo en VM (en Web no hay base de datos local)
  if (!kIsWeb) {
    sl.registerLazySingleton<DatabaseService>(() => DatabaseService.instance);
  }

  // ==================== SERVIDOR LOCAL ====================

  if (asServer) {
    // Si somos servidor, registrar el LocalServer
    sl.registerLazySingleton<LocalServer>(() => LocalServer.instance);
  }

  // ==================== CLIENTE API ====================

  if (!asServer && remoteServerUrl != null) {
    // Si somos cliente, registrar el ApiClient
    sl.registerLazySingleton<ApiClient>(() => ApiClient(remoteServerUrl));
  }

  // ==================== COCINA (repositorio según plataforma) ====================
  if (kIsWeb && sl.isRegistered<ApiClient>()) {
    sl.registerLazySingleton<CocinaRepository>(() => CocinaRepositoryApi(sl<ApiClient>()));
  } else if (sl.isRegistered<DatabaseService>()) {
    sl.registerLazySingleton<CocinaRepository>(() => CocinaRepositoryImpl(sl<DatabaseService>()));
  }
}

/// En móvil: true si el usuario aún no ha configurado la URL del servidor (primera vez o solo localhost).
bool needConfigurarConexion = false;

/// Registra de nuevo el ApiClient con la nueva URL (tras guardar en ConfigurarConexion).
/// Cierra el cliente anterior si existe.
Future<void> registerApiClientWithUrl(String url) async {
  if (sl.isRegistered<ApiClient>()) {
    sl<ApiClient>().dispose();
    sl.unregister<ApiClient>();
  }
  _serverUrl = url;
  sl.registerLazySingleton<ApiClient>(() => ApiClient(url));
  needConfigurarConexion = false;
}

/// Inicializa los servicios asíncronos
/// 
/// Debe llamarse después de initializeDependencies()
Future<void> initializeAsyncServices() async {
  // Inicializar base de datos (solo en VM; en Web no está registrado)
  if (sl.isRegistered<DatabaseService>()) {
    final db = sl<DatabaseService>();
    await db.initialize();
  }

  // Si somos servidor, iniciar el servidor HTTP
  if (_isServer) {
    final server = sl<LocalServer>();
    await server.start();
    if (!kIsWeb) {
      await CajaService.instance.obtenerSesionActiva();
    }
  }

  // Reservas: solo la caja (escritorio) hace pull por id. El móvil lista/edita en el VPS.
  if (sl.isRegistered<DatabaseService>() && !PlatformUtils.isMobile) {
    final sync = await ReservaSyncService.instance.sincronizarAlInicio();
    if (!sync.exito && sync.usoBackupLocal) {
      debugPrint(
        'Reservas: modo degradado (${sync.descargadas} en backup local).',
      );
    }
    if (_isServer) {
      ReservaVpsPollingService.instance.iniciarEnCaja();
    }
    // Bonos: migrar JSON local antiguo y comprobar el VPS (misma URL que reservas).
    try {
      await BonosRegaloService.instance.sincronizarAlInicio();
    } catch (e) {
      debugPrint('Bonos regalo: sync al inicio omitido: $e');
    }
  }
}

/// Limpia y cierra todos los servicios
Future<void> disposeDependencies() async {
  ReservaVpsPollingService.instance.detener();

  // Cerrar servidor si está corriendo
  if (_isServer && sl.isRegistered<LocalServer>()) {
    await sl<LocalServer>().stop();
  }

  // Cerrar cliente API si existe
  if (sl.isRegistered<ApiClient>()) {
    sl<ApiClient>().dispose();
  }

  // Cerrar base de datos
  if (sl.isRegistered<DatabaseService>()) {
    await sl<DatabaseService>().close();
  }

  // Resetear el contenedor
  await sl.reset();
}
