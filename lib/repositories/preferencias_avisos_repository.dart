import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../local/registro_tecnico.dart';
import '../models/preferencias_avisos.dart';

/// Almacén clave-valor simple (cifrado en la app, en memoria en las pruebas).
abstract interface class AlmacenClaveValor {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
}

class AlmacenSeguro implements AlmacenClaveValor {
  const AlmacenSeguro(this._storage);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> leer(String clave) => _storage.read(key: clave);

  @override
  Future<void> escribir(String clave, String valor) =>
      _storage.write(key: clave, value: valor);
}

class AlmacenEnMemoria implements AlmacenClaveValor {
  final Map<String, String> datos = {};

  @override
  Future<String?> leer(String clave) async => datos[clave];

  @override
  Future<void> escribir(String clave, String valor) async =>
      datos[clave] = valor;
}

/// Copia de las preferencias en el perfil de Firestore (usuarios/{uid}),
/// para que la decisión del cliente quede registrada en su cuenta.
abstract interface class SincronizadorPreferencias {
  Future<PreferenciasAvisos?> leer();
  Future<void> guardar(PreferenciasAvisos preferencias);
}

class PreferenciasFirestore implements SincronizadorPreferencias {
  PreferenciasFirestore({this._firestore, this._auth});

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;

  DocumentReference<Map<String, dynamic>>? _documento() {
    final usuario = (_auth ?? FirebaseAuth.instance).currentUser;
    // Solo cuentas con correo: el uid anónimo del buzón no es el perfil del cliente.
    if (usuario == null || usuario.isAnonymous) return null;
    return (_firestore ?? FirebaseFirestore.instance)
        .collection('usuarios')
        .doc(usuario.uid);
  }

  @override
  Future<PreferenciasAvisos?> leer() async {
    final ref = _documento();
    if (ref == null) return null;
    final datos = (await ref.get(const GetOptions(source: Source.server)))
        .data()?['preferenciasAvisos'];
    if (datos is! Map<String, dynamic>) return null;
    final mapa = Map<String, dynamic>.from(datos);
    // Firestore devuelve la fecha como Timestamp; se convierte a texto ISO.
    final fecha = mapa['actualizadoEn'];
    if (fecha is Timestamp) {
      mapa['actualizadoEn'] = fecha.toDate().toIso8601String();
    }
    return PreferenciasAvisos.fromJson(mapa);
  }

  @override
  Future<void> guardar(PreferenciasAvisos preferencias) async {
    final ref = _documento();
    if (ref == null) {
      throw StateError('Inicia sesión para sincronizar las preferencias.');
    }
    await ref.set({
      'preferenciasAvisos': {
        'avisosPedidos': preferencias.avisosPedidos,
        'promociones': preferencias.promociones,
        'actualizadoEn': FieldValue.serverTimestamp(),
      },
      'fechaActualizacion': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

/// Preferencias de avisos por usuario: se guardan cifradas en el dispositivo
/// y se copian en Firestore cuando hay sesión de Firebase.
class PreferenciasAvisosRepository {
  PreferenciasAvisosRepository({
    required this._almacen,
    this._nube,
    this._registro,
  });

  final AlmacenClaveValor _almacen;
  final SincronizadorPreferencias? _nube;
  final RegistroTecnico? _registro;

  /// PB12: deja constancia técnica (sin datos personales) de por qué falló la nube.
  Future<void> _registrarFalloNube(String operacion, Object error) async {
    await _registro?.advertencia('firestore_preferencias_fallo', {
      'operacion': operacion,
      'tipo': error.runtimeType,
      'codigo': error is FirebaseException ? error.code : '-',
    });
  }

  String _clave(int usuarioId) => 'preferencias_avisos_$usuarioId';

  Future<PreferenciasAvisos> cargar(int usuarioId) async {
    final local = await _leerLocal(usuarioId);
    try {
      final remotas = await _nube?.leer().timeout(const Duration(seconds: 5));
      if (remotas != null) {
        final localActual = await _leerLocal(usuarioId);
        final fechaLocal = localActual?.actualizadoEn;
        final fechaRemota = remotas.actualizadoEn;
        if (fechaLocal != null &&
            (fechaRemota == null || fechaLocal.isAfter(fechaRemota))) {
          return localActual!;
        }
        await _almacen.escribir(
          _clave(usuarioId),
          jsonEncode(remotas.toJson()),
        );
        return remotas;
      }
    } catch (e) {
      await _registrarFalloNube('leer', e);
    }
    return await _leerLocal(usuarioId) ?? local ?? const PreferenciasAvisos();
  }

  Future<PreferenciasAvisos?> _leerLocal(int usuarioId) async {
    final local = await _almacen.leer(_clave(usuarioId));
    if (local == null) return null;
    try {
      return PreferenciasAvisos.fromJson(
        jsonDecode(local) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  /// Guarda localmente y devuelve true si también quedó registrada en Firestore.
  Future<bool> guardar(int usuarioId, PreferenciasAvisos preferencias) async {
    await _almacen.escribir(
      _clave(usuarioId),
      jsonEncode(preferencias.toJson()),
    );
    if (_nube == null) return false;
    try {
      await _nube.guardar(preferencias).timeout(const Duration(seconds: 5));
      return true;
    } catch (e) {
      await _registrarFalloNube('guardar', e);
      return false;
    }
  }
}
