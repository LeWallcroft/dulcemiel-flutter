import 'dart:convert';

import '../local/registro_tecnico.dart';
import '../models/contenido_tienda.dart';
import '../models/pedido.dart';
import '../models/sesion_usuario.dart';
import '../notificaciones/notificador_local.dart';
import 'preferencias_avisos_repository.dart';

/// Detecta novedades y avisa al cliente (PB11 pedidos, PB10 promociones).
///
/// Compara el estado actual de los pedidos con el último estado conocido en
/// este dispositivo. La primera revisión solo guarda la referencia, para no
/// avisar de cambios antiguos. Funciona mientras la app está abierta o al
/// volver a ella; no es una notificación push con la app cerrada.
class AvisosRepository {
  AvisosRepository({
    required this._cargarPedidos,
    required this.preferencias,
    required this._almacen,
    required this.notificador,
    this._registro,
  });

  final Future<List<Pedido>> Function() _cargarPedidos;
  final PreferenciasAvisosRepository preferencias;
  final AlmacenClaveValor _almacen;
  final Notificador notificador;
  final RegistroTecnico? _registro;

  static const _idBasePromociones = 900000;

  /// Devuelve cuántos avisos de pedido se mostraron.
  Future<int> revisarPedidos(SesionUsuario sesion) async {
    final prefs = await preferencias.cargar(sesion.id);
    final pedidos = await _cargarPedidos();
    final clave = 'estados_pedidos_${sesion.id}';
    final anterior = await _leerMapa(clave);
    final actual = {for (final p in pedidos) '${p.id}': p.estado};
    await _almacen.escribir(clave, jsonEncode(actual));

    if (anterior == null || !prefs.avisosPedidos) return 0;
    var avisos = 0;
    for (final pedido in pedidos) {
      final estadoPrevio = anterior['${pedido.id}'];
      if (estadoPrevio == null || estadoPrevio == pedido.estado) continue;
      await notificador.mostrar(
        id: pedido.id,
        canal: CanalAviso.pedidos,
        titulo: 'Tu pedido ${pedido.numero} cambió de estado',
        cuerpo: 'Ahora está: ${estadoLegible(pedido.estado)}.',
      );
      avisos++;
    }
    if (avisos > 0) {
      await _registro?.info('aviso_pedido_mostrado', {'cantidad': avisos});
    }
    return avisos;
  }

  /// Avisa de promociones nuevas solo si el cliente lo aceptó (PB10).
  Future<int> revisarPromociones(
    SesionUsuario sesion,
    List<PromocionTienda> promociones,
  ) async {
    final prefs = await preferencias.cargar(sesion.id);
    final clave = 'promociones_vistas_${sesion.id}';
    final anterior = await _leerLista(clave);
    final actual = promociones
        .map((p) => '${p.titulo}|${p.descuento}')
        .toList(growable: false);
    // La referencia se guarda siempre: al activar el permiso no llegan
    // avisos de promociones que ya existían.
    await _almacen.escribir(clave, jsonEncode(actual));

    if (anterior == null || !prefs.promociones) return 0;
    final nuevas = promociones
        .where((p) => !anterior.contains('${p.titulo}|${p.descuento}'))
        .toList();
    if (nuevas.isEmpty) return 0;
    final primera = nuevas.first;
    await notificador.mostrar(
      id: _idBasePromociones,
      canal: CanalAviso.promociones,
      titulo: nuevas.length == 1
          ? 'Nueva promoción en Dulce Miel'
          : '${nuevas.length} promociones nuevas en Dulce Miel',
      cuerpo: '${primera.titulo}: ${primera.descuento}% de descuento. '
          'Puedes desactivar estos avisos en tu cuenta.',
    );
    await _registro?.info('aviso_promocion_mostrado', {
      'cantidad': nuevas.length,
    });
    return 1;
  }

  static String estadoLegible(String estado) {
    final texto = estado.replaceAll('_', ' ').trim().toLowerCase();
    return texto.isEmpty
        ? 'actualizado'
        : '${texto[0].toUpperCase()}${texto.substring(1)}';
  }

  Future<Map<String, String>?> _leerMapa(String clave) async {
    final texto = await _almacen.leer(clave);
    if (texto == null) return null;
    try {
      return (jsonDecode(texto) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, '$v'),
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<String>?> _leerLista(String clave) async {
    final texto = await _almacen.leer(clave);
    if (texto == null) return null;
    try {
      return (jsonDecode(texto) as List).map((e) => '$e').toList();
    } catch (_) {
      return null;
    }
  }
}
