import '../models/pedido.dart';
import '../network/api_service.dart';
import 'sesion_repository.dart';

class PedidosRepository {
  const PedidosRepository(this._api, {this._sesiones});
  final ApiService _api;

  final SesionRepository? _sesiones;

  Future<List<Pedido>> cargarPedidos({
    void Function(bool)? indicarCopia,
  }) async {
    List<Pedido> decodificar(Object? datos) => (datos as List)
        .cast<Map<String, dynamic>>()
        .map(Pedido.fromJson)
        .toList(growable: false);
    final sesiones = _sesiones;
    if (sesiones == null) return decodificar(await _api.consultarPedidos());
    return sesiones.consultarConCopia(
      recurso: 'pedidos',
      consultar: _api.consultarPedidos,
      decodificar: decodificar,
      indicarCopia: indicarCopia,
    );
  }

  Future<DetallePedido> cargarDetalle(
    int id, {
    void Function(bool)? indicarCopia,
  }) async {
    final sesiones = _sesiones;
    if (sesiones == null) {
      return _decodificarDetalle(await _api.consultarDetallePedido(id));
    }
    return sesiones.consultarConCopia(
      recurso: 'pedido_$id',
      consultar: () => _api.consultarDetallePedido(id),
      decodificar: _decodificarDetalle,
      indicarCopia: indicarCopia,
    );
  }

  DetallePedido _decodificarDetalle(Object? datos) {
    final json = datos as Map<String, dynamic>;
    final pedido = json['pedido'];
    final detalles = json['detalles'];
    if (pedido is! Map<String, dynamic> || detalles is! List) {
      throw const ApiException(
        'El servidor devolvió un detalle de pedido inválido.',
      );
    }
    return DetallePedido(
      pedido: Pedido.fromJson(pedido),
      lineas: detalles
          .whereType<Map<String, dynamic>>()
          .map(LineaPedido.fromJson)
          .toList(growable: false),
    );
  }

  Future<void> enviarBoletaEnvase({
    required int pedidoId,
    required Map<String, String> fields,
    required String imagePath,
  }) => _api.enviarBoletaEnvase(
    pedidoId: pedidoId,
    fields: fields,
    imagePath: imagePath,
  );
}
