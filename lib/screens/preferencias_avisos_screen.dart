import 'package:flutter/material.dart';

import '../notificaciones/notificador_local.dart';
import '../repositories/preferencias_avisos_repository.dart';
import '../util/formato_fecha.dart';
import '../viewmodels/preferencias_avisos_view_model.dart';
import 'widgets/ui_components.dart';

/// Preferencias de avisos del cliente (PB10 promociones, PB11 pedidos).
class PreferenciasAvisosScreen extends StatefulWidget {
  const PreferenciasAvisosScreen({
    super.key,
    required this.usuarioId,
    required this.repositorio,
    required this.notificador,
  });

  final int usuarioId;
  final PreferenciasAvisosRepository repositorio;
  final Notificador notificador;

  @override
  State<PreferenciasAvisosScreen> createState() =>
      _PreferenciasAvisosScreenState();
}

class _PreferenciasAvisosScreenState extends State<PreferenciasAvisosScreen> {
  late final PreferenciasAvisosViewModel _vm = PreferenciasAvisosViewModel(
    usuarioId: widget.usuarioId,
    repositorio: widget.repositorio,
    notificador: widget.notificador,
  )..cargar();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Preferencias de avisos')),
    body: AnimatedBuilder(
      animation: _vm,
      builder: (context, _) {
        final prefs = _vm.preferencias;
        if (prefs == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const PageIntro(
              title: 'Tú decides qué avisos recibir',
              subtitle:
                  'Puedes cambiar estas opciones cuando quieras. Las promociones están desactivadas hasta que las aceptes.',
              icon: Icons.notifications_outlined,
            ),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.local_shipping_outlined),
                    title: const Text('Avisos de mis pedidos'),
                    subtitle: const Text(
                      'Te avisamos cuando un pedido cambia de estado (por ejemplo, enviado o entregado).',
                    ),
                    value: prefs.avisosPedidos,
                    onChanged: _vm.cambiarAvisosPedidos,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.local_offer_outlined),
                    title: const Text('Avisos de promociones'),
                    subtitle: const Text(
                      'Solo si lo activas. Sin mensajes de urgencia ni ofertas inventadas; puedes desactivarlo en cualquier momento.',
                    ),
                    value: prefs.promociones,
                    onChanged: _vm.cambiarPromociones,
                  ),
                ],
              ),
            ),
            if (prefs.actualizadoEn case final fecha?) ...[
              const SizedBox(height: 8),
              Text(
                'Última modificación: ${fechaHoraCorta(fecha)}',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            if (_vm.mensaje case final mensaje?) ...[
              const SizedBox(height: 12),
              Text(mensaje, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            Text(
              'Los avisos se revisan mientras usas la app y al volver a abrirla. '
              'Las promociones siguen visibles en la tienda aunque desactives sus avisos.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    ),
  );
}
