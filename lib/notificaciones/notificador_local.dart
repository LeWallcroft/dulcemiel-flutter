import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Canal por el que sale un aviso; cada uno se puede silenciar por separado
/// en los ajustes de Android.
enum CanalAviso {
  pedidos('pedidos', 'Estado de pedidos', 'Avisos cuando cambia el estado de tus pedidos'),
  promociones('promociones', 'Promociones', 'Promociones de Dulce Miel (solo si las aceptaste)');

  const CanalAviso(this.id, this.nombre, this.descripcion);
  final String id;
  final String nombre;
  final String descripcion;
}

/// Muestra avisos en el dispositivo (PB10 y PB11).
abstract interface class Notificador {
  Future<void> inicializar();

  /// Pide el permiso de notificaciones (Android 13+). Devuelve si quedó concedido.
  Future<bool> solicitarPermiso();

  Future<void> mostrar({
    required int id,
    required CanalAviso canal,
    required String titulo,
    required String cuerpo,
  });
}

/// Implementación con notificaciones locales del sistema.
class NotificadorLocal implements Notificador {
  NotificadorLocal({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _listo = false;

  @override
  Future<void> inicializar() async {
    if (_listo) return;
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _listo = true;
  }

  @override
  Future<bool> solicitarPermiso() async {
    await inicializar();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

  @override
  Future<void> mostrar({
    required int id,
    required CanalAviso canal,
    required String titulo,
    required String cuerpo,
  }) async {
    await inicializar();
    await _plugin.show(
      id,
      titulo,
      cuerpo,
      NotificationDetails(
        android: AndroidNotificationDetails(
          canal.id,
          canal.nombre,
          channelDescription: canal.descripcion,
          importance: canal == CanalAviso.pedidos
              ? Importance.high
              : Importance.defaultImportance,
          priority: canal == CanalAviso.pedidos
              ? Priority.high
              : Priority.defaultPriority,
        ),
      ),
    );
  }
}
