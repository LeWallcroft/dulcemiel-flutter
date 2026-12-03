import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Conserva imágenes públicas que ya se mostraron. Las URL versionadas de la
/// API permiten descargar una nueva copia al cambiar la imagen en el servidor.
class ImagenPublica extends StatefulWidget {
  const ImagenPublica(
    this.url, {
    super.key,
    this.fit,
    this.frameBuilder,
    required this.errorBuilder,
  });

  final String url;
  final BoxFit? fit;
  final ImageFrameBuilder? frameBuilder;
  final ImageErrorWidgetBuilder errorBuilder;

  @override
  State<ImagenPublica> createState() => _ImagenPublicaState();
}

class _ImagenPublicaState extends State<ImagenPublica> {
  late Future<Uint8List?> _bytes = _ImagenesLocales.cargar(widget.url);

  @override
  void didUpdateWidget(covariant ImagenPublica oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = _ImagenesLocales.cargar(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    key: ValueKey(widget.url),
    future: _bytes,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (bytes == null) {
        return widget.errorBuilder(
          context,
          snapshot.error ?? StateError('Imagen no disponible'),
          snapshot.stackTrace,
        );
      }
      return Image.memory(
        bytes,
        fit: widget.fit,
        frameBuilder: widget.frameBuilder,
        errorBuilder: widget.errorBuilder,
      );
    },
  );
}

class _ImagenesLocales {
  static const _maxBytes = 5 * 1024 * 1024;
  static const _tamanoBloque = 512 * 1024;
  static const _maxTotalBytes = 40 * 1024 * 1024;
  static final _enCurso = <String, Future<Uint8List?>>{};
  static Future<Database>? _db;

  static Future<Database> _abrir() async => openDatabase(
    path.join(await getDatabasesPath(), 'dulce_miel_imagenes.db'),
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE imagen (url TEXT PRIMARY KEY, tamano INTEGER NOT NULL, guardada INTEGER NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE imagen_bloque (url TEXT NOT NULL REFERENCES imagen(url) ON DELETE CASCADE, '
        'posicion INTEGER NOT NULL, bytes BLOB NOT NULL, PRIMARY KEY (url, posicion))',
      );
    },
  );

  static Future<Uint8List?> cargar(String url) => _enCurso.putIfAbsent(
    url,
    () => _cargar(url).whenComplete(() => _enCurso.remove(url)),
  );

  static Future<Uint8List?> _cargar(String url) async {
    Database? db;
    try {
      db = await (_db ??= _abrir());
      final filas = await db.query(
        'imagen_bloque',
        columns: ['bytes'],
        where: 'url = ?',
        whereArgs: [url],
        orderBy: 'posicion',
      );
      if (filas.isNotEmpty) {
        final buffer = BytesBuilder(copy: false);
        for (final fila in filas) {
          buffer.add(fila['bytes'] as Uint8List);
        }
        return buffer.takeBytes();
      }
    } catch (_) {
      _db = null;
    }

    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    final client = http.Client();
    try {
      final bytes = await _descargar(
        client,
        uri,
      ).timeout(const Duration(seconds: 10));
      if (bytes == null) return null;
      try {
        await db?.transaction((txn) async {
          final batch = txn.batch();
          batch.insert('imagen', {
            'url': url,
            'tamano': bytes.length,
            'guardada': DateTime.now().millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          for (var inicio = 0; inicio < bytes.length; inicio += _tamanoBloque) {
            final fin = (inicio + _tamanoBloque).clamp(0, bytes.length);
            batch.insert('imagen_bloque', {
              'url': url,
              'posicion': inicio,
              'bytes': Uint8List.sublistView(bytes, inicio, fin),
            });
          }
          await batch.commit(noResult: true);
          final filas = await txn.query(
            'imagen',
            columns: ['url', 'tamano'],
            orderBy: 'guardada DESC, rowid DESC',
          );
          var total = 0;
          for (final fila in filas) {
            total += fila['tamano'] as int;
            if (total > _maxTotalBytes) {
              await txn.delete(
                'imagen',
                where: 'url = ?',
                whereArgs: [fila['url']],
              );
            }
          }
        });
      } catch (_) {
        // La imagen descargada todavía se puede mostrar.
      }
      return bytes;
    } finally {
      client.close();
    }
  }

  static Future<Uint8List?> _descargar(http.Client client, Uri uri) async {
    final response = await client.send(http.Request('GET', uri));
    if (response.statusCode != 200 ||
        response.headers['content-type']?.startsWith('image/') != true ||
        (response.contentLength ?? 0) > _maxBytes) {
      return null;
    }
    final buffer = BytesBuilder(copy: false);
    await for (final bloque in response.stream) {
      if (buffer.length + bloque.length > _maxBytes) return null;
      buffer.add(bloque);
    }
    return buffer.takeBytes();
  }
}
