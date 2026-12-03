import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app.dart';
import 'firebase/firebase_auth_manager.dart';
import 'firebase/perfil_firestore_repository.dart';
import 'firebase_options.dart';
import 'local/registro_tecnico.dart';
import 'network/api_service.dart';
import 'notificaciones/notificador_local.dart';
import 'repositories/autenticacion_repository.dart';
import 'repositories/avisos_repository.dart';
import 'repositories/pedidos_repository.dart';
import 'repositories/preferencias_avisos_repository.dart';
import 'repositories/sesion_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final registro = RegistroTecnico.instancia;
  _capturarErroresNoControlados(registro);

  const apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  final baseUrl = apiBaseUrl.isNotEmpty
      ? apiBaseUrl
      : kDebugMode
      ? 'http://10.0.2.2:5000/api/'
      : '';
  final apiUri = Uri.tryParse(baseUrl);
  if (apiUri == null ||
      !apiUri.hasAuthority ||
      (kReleaseMode && apiUri.scheme != 'https')) {
    runApp(const _ApiConfigurationErrorApp());
    return;
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  const secureStorage = FlutterSecureStorage();
  final firebaseAuth = FirebaseAuthManager();
  final sesiones = SesionRepository(
    secureStorage,
    uidActivo: () {
      final usuario = firebaseAuth.usuario;
      return usuario == null || usuario.isAnonymous ? null : usuario.uid;
    },
  );
  final apiService = ApiService(
    baseUrl: baseUrl,
    tokenProvider: () async => (await sesiones.leer())?.tokenApi,
    observador: (metodo, ruta, codigo, duracion) =>
        _registrarSolicitud(registro, metodo, ruta, codigo, duracion),
  );
  final autenticacion = AutenticacionRepository(
    autenticacion: firebaseAuth,
    perfiles: PerfilFirestoreRepository(),
    api: apiService,
    sesiones: sesiones,
  );
  const almacen = AlmacenSeguro(secureStorage);
  final notificador = NotificadorLocal();
  final avisos = AvisosRepository(
    cargarPedidos: PedidosRepository(apiService).cargarPedidos,
    preferencias: PreferenciasAvisosRepository(
      almacen: almacen,
      nube: PreferenciasFirestore(),
      registro: registro,
    ),
    almacen: almacen,
    notificador: notificador,
    registro: registro,
  );
  unawaited(
    notificador.inicializar().catchError(
      (Object e) => registro.advertencia('notificaciones_no_disponibles', {
        'tipo': e.runtimeType,
      }),
    ),
  );
  unawaited(registro.info('app_iniciada'));

  runApp(
    DulceMielApp(
      apiService: apiService,
      autenticacionRepository: autenticacion,
      sesionRepository: sesiones,
      avisosRepository: avisos,
    ),
  );
}

class _ApiConfigurationErrorApp extends StatelessWidget {
  const _ApiConfigurationErrorApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Esta versión necesita una dirección HTTPS válida para el servidor. '
              'Configura API_BASE_URL y vuelve a generar la aplicación.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}

/// PB12: guarda en el registro técnico los errores no controlados (solo tipo y
/// mensaje saneado; nunca datos del usuario).
void _capturarErroresNoControlados(RegistroTecnico registro) {
  final anterior = FlutterError.onError;
  FlutterError.onError = (details) {
    registro.error('error_flutter', {
      'tipo': details.exception.runtimeType,
      'mensaje': details.exceptionAsString(),
    });
    anterior?.call(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    registro.error('error_no_controlado', {
      'tipo': error.runtimeType,
      'mensaje': '$error',
    });
    return false;
  };
}

/// PB12: registra fallos, errores HTTP y solicitudes lentas (no cada solicitud).
void _registrarSolicitud(
  RegistroTecnico registro,
  String metodo,
  String ruta,
  int? codigo,
  Duration duracion,
) {
  final datos = {
    'metodo': metodo,
    'ruta': RegistroTecnico.rutaGenerica(ruta),
    'codigo': codigo ?? 'sin_respuesta',
    'ms': duracion.inMilliseconds,
  };
  if (codigo == null) {
    registro.error('api_sin_respuesta', datos);
  } else if (codigo >= 500) {
    registro.error('api_error_servidor', datos);
  } else if (codigo >= 400) {
    registro.advertencia('api_rechazo', datos);
  } else if (duracion.inMilliseconds > 3000) {
    registro.advertencia('api_lenta', datos);
  }
}
