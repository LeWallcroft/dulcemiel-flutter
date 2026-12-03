import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../firebase/firebase_auth_manager.dart';
import '../firebase/firestore_repository.dart';
import '../repositories/sugerencias_repository.dart';
import '../viewmodels/buzon_sugerencias_view_model.dart';
import 'widgets/ui_components.dart';

class BuzonSugerenciasScreen extends StatefulWidget {
  const BuzonSugerenciasScreen({super.key});

  @override
  State<BuzonSugerenciasScreen> createState() => _BuzonSugerenciasScreenState();
}

class _BuzonSugerenciasScreenState extends State<BuzonSugerenciasScreen> {
  final _mensajeController = TextEditingController();
  late final BuzonSugerenciasViewModel _viewModel;
  final _almacen = const FlutterSecureStorage();
  late final String _claveBorrador;
  bool _cargandoBorrador = true;
  bool _guardandoBorrador = false;
  String? _estadoBorrador;
  String _categoria = SugerenciasRepository.categorias.first;

  @override
  void initState() {
    super.initState();
    final autenticacion = FirebaseAuthManager();
    final usuario = autenticacion.usuario;
    final cuenta = usuario == null || usuario.isAnonymous
        ? 'invitado'
        : usuario.uid;
    _claveBorrador = 'dulce_miel_borrador_sugerencia_$cuenta';
    _viewModel = BuzonSugerenciasViewModel(
      SugerenciasRepository(
        autenticacion: autenticacion,
        firestore: FirestoreRepository(),
      ),
    );
    _recuperarBorrador();
  }

  bool get _ocupado =>
      _cargandoBorrador || _guardandoBorrador || _viewModel.enviando;

  Future<void> _recuperarBorrador() async {
    try {
      final contenido = await _almacen.read(key: _claveBorrador);
      if (contenido == null || !mounted) return;
      final datos = jsonDecode(contenido) as Map<String, dynamic>;
      final categoria = datos['categoria'];
      if (categoria is String &&
          SugerenciasRepository.categorias.contains(categoria)) {
        _categoria = categoria;
      }
      _mensajeController.text = datos['mensaje'] as String? ?? '';
    } catch (_) {
      _estadoBorrador = 'No se pudo recuperar el borrador.';
    } finally {
      if (mounted) setState(() => _cargandoBorrador = false);
    }
  }

  Future<void> _guardar({required bool enviar}) async {
    setState(() {
      _guardandoBorrador = true;
      _estadoBorrador = null;
    });
    final mensaje = _mensajeController.text;
    final categoria = _categoria;
    try {
      await _almacen.write(
        key: _claveBorrador,
        value: jsonEncode({'mensaje': mensaje, 'categoria': categoria}),
      );
      if (!mounted) return;
      if (!enviar) {
        _estadoBorrador = 'Borrador guardado en este dispositivo.';
        return;
      }
      await _viewModel.enviar(mensaje: mensaje, categoria: categoria);
      if (!mounted) return;
      if (_viewModel.confirmacion != null) {
        await _almacen.delete(key: _claveBorrador);
        if (mounted) _mensajeController.clear();
      } else {
        _estadoBorrador = 'El borrador sigue guardado en este dispositivo.';
      }
    } catch (_) {
      _estadoBorrador = 'No se pudo actualizar el borrador en el dispositivo.';
    } finally {
      if (mounted) setState(() => _guardandoBorrador = false);
    }
  }

  @override
  void dispose() {
    _mensajeController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buzón de sugerencias')),
      body: AnimatedBuilder(
        animation: _viewModel,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const PageIntro(
              title: 'Tu opinión importa',
              subtitle: 'Cuéntanos cómo mejorar tu experiencia con Dulce Miel.',
              icon: Icons.chat_bubble_outline,
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(_cargandoBorrador),
                      initialValue: _categoria,
                      decoration: const InputDecoration(
                        labelText: 'Categoría',
                        border: OutlineInputBorder(),
                      ),
                      items: SugerenciasRepository.categorias
                          .map(
                            (categoria) => DropdownMenuItem(
                              value: categoria,
                              child: Text(categoria),
                            ),
                          )
                          .toList(),
                      onChanged: _ocupado
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _categoria = value);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _mensajeController,
                      minLines: 5,
                      maxLines: 8,
                      maxLength: 1000,
                      enabled: !_ocupado,
                      decoration: const InputDecoration(
                        labelText: 'Tu sugerencia',
                        hintText: 'Escribe entre 10 y 1000 caracteres',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_viewModel.error case final error?) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_viewModel.confirmacion case final confirmacion?) ...[
              const SizedBox(height: 8),
              Text(
                confirmacion,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
            const SizedBox(height: 16),
            if (_estadoBorrador case final estado?) Text(estado),
            OutlinedButton(
              onPressed: _ocupado ? null : () => _guardar(enviar: false),
              child: const Text('Guardar borrador'),
            ),
            FilledButton.icon(
              onPressed: _ocupado ? null : () => _guardar(enviar: true),
              icon: _viewModel.enviando
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(
                _viewModel.enviando ? 'Enviando…' : 'Enviar sugerencia',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
