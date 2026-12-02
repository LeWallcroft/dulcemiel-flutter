import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Nivel de un evento técnico.
enum NivelEvento { info, advertencia, error }

/// Evento del registro técnico (PB12). Solo contiene datos técnicos:
/// nunca correos, nombres, teléfonos, direcciones, DNI ni tokens.
class EventoTecnico {
  const EventoTecnico({
    this.id,
    required this.fecha,
    required this.nivel,
    required this.evento,
    this.detalle = '',
  });

  final int? id;
  final DateTime fecha;
  final NivelEvento nivel;
  final String evento;
  final String detalle;

  Map<String, Object?> toRow() => {
    'fecha': fecha.millisecondsSinceEpoch,
    'nivel': nivel.name,
    'evento': evento,
    'detalle': detalle,
  };

  factory EventoTecnico.fromRow(Map<String, Object?> row) => EventoTecnico(
    id: row['id'] as int?,
    fecha: DateTime.fromMillisecondsSinceEpoch(row['fecha'] as int),
    nivel: NivelEvento.values.firstWhere(
      (n) => n.name == row['nivel'],
      orElse: () => NivelEvento.info,
    ),
    evento: row['evento']?.toString() ?? '',
    detalle: row['detalle']?.toString() ?? '',
  );
}

/// Dónde se guardan los eventos (SQLite en la app, memoria en las pruebas).
abstract interface class AlmacenRegistroTecnico {
  Future<void> agregar(EventoTecnico evento, {required int maximo});
  Future<List<EventoTecnico>> listar({int limite = 200});
  Future<void> vaciar();
}

class RegistroTecnicoDatabase implements AlmacenRegistroTecnico {
  RegistroTecnicoDatabase._();
  static final RegistroTecnicoDatabase instance = RegistroTecnicoDatabase._();

  Future<Database>? _opening;
  Future<Database> get _db => _opening ??= _abrir();

  Future<Database> _abrir() async => openDatabase(
    path.join(await getDatabasesPath(), 'dulce_miel_registro.db'),
    version: 1,
    onCreate: (db, _) => db.execute('''
      CREATE TABLE registro_tecnico (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        fecha INTEGER NOT NULL,
        nivel TEXT NOT NULL,
        evento TEXT NOT NULL,
        detalle TEXT NOT NULL
      )
    '''),
  );

  @override
  Future<void> agregar(EventoTecnico evento, {required int maximo}) async {
    final db = await _db;
    await db.insert('registro_tecnico', evento.toRow());
    // Retención: solo se conservan los últimos [maximo] eventos.
    await db.execute(
      'DELETE FROM registro_tecnico WHERE id NOT IN '
      '(SELECT id FROM registro_tecnico ORDER BY id DESC LIMIT ?)',
      [maximo],
    );
  }

  @override
  Future<List<EventoTecnico>> listar({int limite = 200}) async {
    final rows = await (await _db).query(
      'registro_tecnico',
      orderBy: 'id DESC',
      limit: limite,
    );
    return rows.map(EventoTecnico.fromRow).toList(growable: false);
  }

  @override
  Future<void> vaciar() async => (await _db).delete('registro_tecnico');
}

class RegistroEnMemoria implements AlmacenRegistroTecnico {
  final List<EventoTecnico> eventos = [];

  @override
  Future<void> agregar(EventoTecnico evento, {required int maximo}) async {
    eventos.insert(0, evento);
    if (eventos.length > maximo) eventos.removeRange(maximo, eventos.length);
  }

  @override
  Future<List<EventoTecnico>> listar({int limite = 200}) async =>
      eventos.take(limite).toList(growable: false);

  @override
  Future<void> vaciar() async => eventos.clear();
}

/// Registro técnico de la aplicación (PB12).
///
/// Guarda errores y eventos de funcionamiento (código HTTP, ruta sin datos,
/// duración, fallos de caché o de avisos) para diagnosticar problemas, aplicando
/// minimización de datos: todo texto pasa por [sanear] antes de guardarse.
class RegistroTecnico {
  RegistroTecnico(this._almacen, {this.maximo = 300});

  static RegistroTecnico instancia = RegistroTecnico(
    RegistroTecnicoDatabase.instance,
  );

  final AlmacenRegistroTecnico _almacen;
  final int maximo;

  static const _clavesSensibles = {
    'password',
    'contrasena',
    'clave',
    'token',
    'tokenapi',
    'idtoken',
    'authorization',
    'email',
    'correo',
    'nombre',
    'telefono',
    'direccion',
    'dni',
    'referencia',
    'contacto',
    'latitud',
    'longitud',
  };

  Future<void> info(String evento, [Map<String, Object?> datos = const {}]) =>
      registrar(NivelEvento.info, evento, datos);

  Future<void> advertencia(
    String evento, [
    Map<String, Object?> datos = const {},
  ]) => registrar(NivelEvento.advertencia, evento, datos);

  Future<void> error(String evento, [Map<String, Object?> datos = const {}]) =>
      registrar(NivelEvento.error, evento, datos);

  Future<void> registrar(
    NivelEvento nivel,
    String evento,
    Map<String, Object?> datos,
  ) async {
    try {
      await _almacen.agregar(
        EventoTecnico(
          fecha: DateTime.now(),
          nivel: nivel,
          evento: sanear(evento, maximo: 60),
          detalle: describir(datos),
        ),
        maximo: maximo,
      );
    } catch (e) {
      // El registro nunca debe romper la app.
      debugPrint('Registro técnico no disponible: ${e.runtimeType}');
    }
  }

  Future<List<EventoTecnico>> listar({int limite = 200}) =>
      _almacen.listar(limite: limite);

  Future<void> vaciar() => _almacen.vaciar();

  /// Convierte los datos en "clave=valor" omitiendo las claves sensibles.
  static String describir(Map<String, Object?> datos) {
    final partes = <String>[];
    datos.forEach((clave, valor) {
      final normalizada = clave.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      final esSensible = _clavesSensibles.any(normalizada.contains);
      partes.add(esSensible ? '$clave=[omitido]' : '$clave=${sanear('$valor')}');
    });
    return sanear(partes.join(' '), maximo: 300);
  }

  /// Quita datos personales y credenciales de un texto libre.
  static String sanear(String texto, {int maximo = 200}) {
    var limpio = texto
        .replaceAll(RegExp(r'Bearer\s+\S+', caseSensitive: false), 'Bearer [token]')
        .replaceAll(RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+'), '[token]')
        .replaceAll(RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'), '[correo]')
        .replaceAll(RegExp(r'\?\S*'), '')
        .replaceAll(RegExp(r'\b\d{8,}\b'), '[numero]')
        .replaceAll(RegExp(r'\b[A-Za-z0-9_\-/+=]{32,}\b'), '[token]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (limpio.length > maximo) limpio = '${limpio.substring(0, maximo)}…';
    return limpio;
  }

  /// Ruta de API sin identificadores: "pedidos/15" -> "pedidos/:id".
  static String rutaGenerica(String ruta) => ruta
      .split('?')
      .first
      .split('/')
      .map((s) => RegExp(r'^\d+$').hasMatch(s) ? ':id' : s)
      .join('/');
}
