import '../models/linea_carrito.dart';
import '../network/api_service.dart';
import 'sesion_repository.dart';

class CarritoRepository {
  const CarritoRepository(this._api, {this._sesiones});
  final ApiService _api;

  final SesionRepository? _sesiones;

  Future<({List<LineaCarrito> lineas, double total})> cargar({
    void Function(bool)? indicarCopia,
  }) async {
    final sesiones = _sesiones;
    if (sesiones == null) return _decodificar(await _api.consultarCarrito());
    return sesiones.consultarConCopia(
      recurso: 'carrito',
      consultar: _api.consultarCarrito,
      decodificar: _decodificar,
      indicarCopia: indicarCopia,
    );
  }

  ({List<LineaCarrito> lineas, double total}) _decodificar(Object? datos) {
    final body = datos as Map<String, dynamic>;
    final raw = body['data'];
    if (raw is! List) {
      throw const ApiException('El servidor devolvió un carrito inválido.');
    }
    final lineas = raw
        .whereType<Map<String, dynamic>>()
        .map(LineaCarrito.fromJson)
        .toList(growable: false);
    final totalValue = body['total'];
    return (
      lineas: lineas,
      total:
          double.tryParse('$totalValue') ??
          lineas.fold<double>(
            0,
            (sum, line) => sum + line.producto.precio * line.cantidad,
          ),
    );
  }

  Future<void> agregar(
    int productId, {
    int cantidad = 1,
    int? opcionEnvaseId,
  }) => _modificar(
    () => _api.agregarAlCarrito(
      productId,
      cantidad: cantidad,
      opcionEnvaseId: opcionEnvaseId,
    ),
  );
  Future<void> actualizar(int cartId, int quantity) =>
      _modificar(() => _api.actualizarCarrito(cartId, quantity));
  Future<void> eliminar(int cartId) =>
      _modificar(() => _api.eliminarDelCarrito(cartId));
  Future<void> vaciar() => _modificar(_api.vaciarCarrito);
  Future<Map<String, dynamic>> crearPedido(Map<String, dynamic> entrega) =>
      _modificar(() => _api.crearPedido(entrega));

  Future<T> _modificar<T>(Future<T> Function() ejecutar) async {
    final sesion = await _sesiones?.leer();
    final resultado = await ejecutar();
    try {
      await _sesiones?.invalidarCopia('carrito', sesion);
    } catch (_) {
      // La API ya confirmó la operación.
    }
    return resultado;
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
