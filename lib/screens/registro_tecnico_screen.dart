import 'package:flutter/material.dart';

import '../local/registro_tecnico.dart';
import '../util/formato_fecha.dart';
import 'widgets/ui_components.dart';

/// Registro técnico de la app (PB12). Visible solo para administración.
/// Muestra eventos ya saneados: no contiene datos personales ni credenciales.
class RegistroTecnicoScreen extends StatefulWidget {
  const RegistroTecnicoScreen({super.key, this._registro});

  final RegistroTecnico? _registro;

  @override
  State<RegistroTecnicoScreen> createState() => _RegistroTecnicoScreenState();
}

class _RegistroTecnicoScreenState extends State<RegistroTecnicoScreen> {
  late final RegistroTecnico _registro =
      widget._registro ?? RegistroTecnico.instancia;
  late Future<List<EventoTecnico>> _eventos = _registro.listar();

  void _recargar() => setState(() => _eventos = _registro.listar());

  Future<void> _vaciar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vaciar registro técnico'),
        content: const Text(
          'Se eliminarán los eventos guardados en este dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    await _registro.vaciar();
    _recargar();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Registro técnico'),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _recargar,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Vaciar registro',
          onPressed: _vaciar,
          icon: const Icon(Icons.delete_sweep_outlined),
        ),
      ],
    ),
    body: FutureBuilder<List<EventoTecnico>>(
      future: _eventos,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final eventos = snapshot.data ?? const <EventoTecnico>[];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PageIntro(
              title: 'Eventos de funcionamiento',
              subtitle:
                  'Errores y avisos técnicos de este dispositivo. No incluye correos, nombres, teléfonos, direcciones ni tokens.',
              icon: Icons.fact_check_outlined,
            ),
            if (eventos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Sin eventos registrados.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final evento in eventos)
              Card(
                child: ListTile(
                  leading: Icon(switch (evento.nivel) {
                    NivelEvento.error => Icons.error_outline,
                    NivelEvento.advertencia => Icons.warning_amber_outlined,
                    NivelEvento.info => Icons.info_outline,
                  }),
                  title: Text(evento.evento),
                  subtitle: Text(
                    '${fechaHoraCorta(evento.fecha)}'
                    '${evento.detalle.isEmpty ? '' : '\n${evento.detalle}'}',
                  ),
                  isThreeLine: evento.detalle.isNotEmpty,
                ),
              ),
          ],
        );
      },
    ),
  );
}
