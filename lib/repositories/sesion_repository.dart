import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/sesion_usuario.dart';
import '../network/api_service.dart';

class SesionRepository {
  SesionRepository(this._secureStorage, {this._uidActivo});

  static const _key = 'dulce_miel_api_session';
  final FlutterSecureStorage _secureStorage;
  final String? Function()? _uidActivo;

  Future<SesionUsuario?> leer() async {
    final encoded = await _secureStorage.read(key: _key);
    if (encoded == null) return null;
    try {
      final json = jsonDecode(encoded);
      if (json is! Map<String, dynamic>) throw const FormatException();
      final sesion = SesionUsuario.fromJson(json);
      if (_uidActivo != null &&
          (sesion.firebaseUid == null || sesion.firebaseUid != _uidActivo())) {
        return null;
      }
      return sesion;
    } on FormatException {
      await borrar();
      return null;
    } on TypeError {
      await borrar();
      return null;
    }
  }

  Future<void> guardar(SesionUsuario sesion) =>
      _secureStorage.write(key: _key, value: jsonEncode(sesion.toJson()));

  Future<void> borrar() => _secureStorage.delete(key: _key);

  String _claveCopia(SesionUsuario sesion, String recurso) =>
      'dulce_miel_copia_${sesion.firebaseUid}_${sesion.id}_$recurso';

  bool _mismaCuenta(SesionUsuario? a, SesionUsuario? b) =>
      a?.firebaseUid != null &&
      a?.firebaseUid == b?.firebaseUid &&
      a?.id == b?.id;

  Future<void> invalidarCopia(String recurso, SesionUsuario? sesion) async {
    if (sesion?.firebaseUid == null) return;
    await _secureStorage.delete(key: _claveCopia(sesion!, recurso));
  }

  Future<T> consultarConCopia<T>({
    required String recurso,
    required Future<Object> Function() consultar,
    required T Function(Object?) decodificar,
    void Function(bool)? indicarCopia,
  }) async {
    final sesion = await leer();
    late final Object datos;
    try {
      datos = await consultar();
    } catch (error) {
      if (!apiNoDisponible(error) || !_mismaCuenta(sesion, await leer())) {
        rethrow;
      }
      try {
        final copia = await _secureStorage.read(
          key: _claveCopia(sesion!, recurso),
        );
        if (copia != null && _mismaCuenta(sesion, await leer())) {
          final resultado = decodificar(jsonDecode(copia));
          indicarCopia?.call(true);
          return resultado;
        }
      } catch (_) {
        // Se conserva el error de la API si falta una copia utilizable.
      }
      rethrow;
    }
    final resultado = decodificar(datos);
    if (_mismaCuenta(sesion, await leer())) {
      try {
        await _secureStorage.write(
          key: _claveCopia(sesion!, recurso),
          value: jsonEncode(datos),
        );
      } catch (_) {
        // La respuesta de la API sigue disponible si el dispositivo no la guarda.
      }
    } else if (sesion?.firebaseUid != null) {
      throw const ApiException('La cuenta cambió durante la consulta.');
    }
    indicarCopia?.call(false);
    return resultado;
  }
}
