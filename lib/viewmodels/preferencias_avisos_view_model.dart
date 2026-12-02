import 'package:flutter/foundation.dart';

import '../models/preferencias_avisos.dart';
import '../models/ui_state.dart';
import '../notificaciones/notificador_local.dart';
import '../repositories/preferencias_avisos_repository.dart';

/// Lógica de la pantalla de preferencias de avisos (PB10 y PB11).
class PreferenciasAvisosViewModel extends ChangeNotifier {
  PreferenciasAvisosViewModel({
    required this.usuarioId,
    required this._repositorio,
    required this._notificador,
  });

  final int usuarioId;
  final PreferenciasAvisosRepository _repositorio;
  final Notificador _notificador;

  UiState<PreferenciasAvisos> state = UiState.initial();
  String? mensaje;

  PreferenciasAvisos? get preferencias => state.data;
  bool get cargando => state.isLoading;

  Future<void> cargar() async {
    state = UiState.loading(previous: preferencias);
    notifyListeners();
    try {
      state = UiState.success(await _repositorio.cargar(usuarioId));
    } catch (_) {
      state = UiState.error(
        'No se pudieron cargar tus preferencias.',
        previous: preferencias,
      );
    } finally {
      notifyListeners();
    }
  }

  Future<void> cambiarAvisosPedidos(bool valor) =>
      _guardar((p) => p.copyWith(avisosPedidos: valor), activa: valor);

  Future<void> cambiarPromociones(bool valor) =>
      _guardar((p) => p.copyWith(promociones: valor), activa: valor);

  Future<void> _guardar(
    PreferenciasAvisos Function(PreferenciasAvisos) cambio, {
    required bool activa,
  }) async {
    final actual = preferencias ?? const PreferenciasAvisos();
    var permisoConcedido = true;
    if (activa) {
      try {
        permisoConcedido = await _notificador.solicitarPermiso();
      } catch (_) {
        permisoConcedido = false;
      }
    }
    final nuevas = cambio(actual);
    state = UiState.success(nuevas);
    notifyListeners();
    final enNube = await _repositorio.guardar(usuarioId, nuevas);
    mensaje = !permisoConcedido
        ? 'Preferencia guardada, pero Android no permite notificaciones. Actívalas en Ajustes > Aplicaciones > Dulce Miel.'
        : enNube
        ? 'Preferencia guardada en tu cuenta.'
        : 'Preferencia guardada en este dispositivo.';
    notifyListeners();
  }
}
