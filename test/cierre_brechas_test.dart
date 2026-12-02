import 'package:dulce_miel_flutter/local/registro_tecnico.dart';
import 'package:dulce_miel_flutter/models/contenido_tienda.dart';
import 'package:dulce_miel_flutter/models/pedido.dart';
import 'package:dulce_miel_flutter/models/preferencias_avisos.dart';
import 'package:dulce_miel_flutter/models/sesion_usuario.dart';
import 'package:dulce_miel_flutter/notificaciones/notificador_local.dart';
import 'package:dulce_miel_flutter/repositories/avisos_repository.dart';
import 'package:dulce_miel_flutter/repositories/preferencias_avisos_repository.dart';
import 'package:dulce_miel_flutter/util/formato_fecha.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pruebas de las brechas del backlog original: PB09, PB10, PB11 y PB12.

class _NotificadorFalso implements Notificador {
  final List<(CanalAviso, String, String)> mostrados = [];
  @override
  Future<void> inicializar() async {}
  @override
  Future<bool> solicitarPermiso() async => true;
  @override
  Future<void> mostrar({
    required int id,
    required CanalAviso canal,
    required String titulo,
    required String cuerpo,
  }) async => mostrados.add((canal, titulo, cuerpo));
}

const _sesion = SesionUsuario(
  tokenApi: 'token-de-prueba',
  id: 7,
  nombre: 'Cliente Demo',
  email: 'cliente@dulcemiel.test',
  rol: 'cliente',
);

Pedido _pedido(int id, String estado) => Pedido.fromJson({
  'id': id,
  'numero_pedido': 'PED-$id',
  'total': 98,
  'estado': estado,
});

void main() {
  group('PB09 fecha de datos guardados', () {
    test('el aviso offline muestra la fecha de la copia', () {
      expect(
        textoDatosGuardados(DateTime(2026, 11, 28, 18, 5)),
        'Mostrando datos guardados el 28/11/2026 18:05.',
      );
      expect(textoDatosGuardados(null), 'Mostrando datos guardados.');
    });
  });

  group('PB10 y PB11 avisos', () {
    late AlmacenEnMemoria almacen;
    late PreferenciasAvisosRepository preferencias;
    late _NotificadorFalso notificador;
    var pedidos = <Pedido>[];

    AvisosRepository crearAvisos() => AvisosRepository(
      cargarPedidos: () async => pedidos,
      preferencias: preferencias,
      almacen: almacen,
      notificador: notificador,
      registro: RegistroTecnico(RegistroEnMemoria()),
    );

    setUp(() {
      almacen = AlmacenEnMemoria();
      preferencias = PreferenciasAvisosRepository(almacen: almacen);
      notificador = _NotificadorFalso();
      pedidos = [_pedido(1, 'pendiente'), _pedido(2, 'pendiente')];
    });

    test('las promociones vienen desactivadas por defecto', () async {
      final prefs = await preferencias.cargar(_sesion.id);
      expect(prefs.promociones, isFalse);
      expect(prefs.avisosPedidos, isTrue);
    });

    test('la decisión del cliente se guarda y se recupera', () async {
      await preferencias.guardar(
        _sesion.id,
        const PreferenciasAvisos().copyWith(promociones: true),
      );
      expect((await preferencias.cargar(_sesion.id)).promociones, isTrue);
    });

    test('avisa solo cuando un pedido cambia de estado', () async {
      final avisos = crearAvisos();
      expect(await avisos.revisarPedidos(_sesion), 0); // referencia inicial

      pedidos = [_pedido(1, 'en_camino'), _pedido(2, 'pendiente')];
      expect(await avisos.revisarPedidos(_sesion), 1);
      expect(notificador.mostrados.single.$1, CanalAviso.pedidos);
      expect(notificador.mostrados.single.$2, contains('PED-1'));
      expect(notificador.mostrados.single.$3, contains('En camino'));

      // Sin cambios nuevos no se repite el aviso.
      expect(await avisos.revisarPedidos(_sesion), 0);
    });

    test('no avisa de pedidos si el cliente lo desactivó', () async {
      await preferencias.guardar(
        _sesion.id,
        const PreferenciasAvisos().copyWith(avisosPedidos: false),
      );
      final avisos = crearAvisos();
      await avisos.revisarPedidos(_sesion);
      pedidos = [_pedido(1, 'entregado'), _pedido(2, 'pendiente')];
      expect(await avisos.revisarPedidos(_sesion), 0);
      expect(notificador.mostrados, isEmpty);
    });

    test('promociones nuevas solo se avisan con consentimiento', () async {
      final avisos = crearAvisos();
      const base = [
        PromocionTienda(titulo: 'Miel 1 kg', descripcion: '', descuento: '10'),
      ];
      const conNueva = [
        ...base,
        PromocionTienda(titulo: 'Polen', descripcion: '', descuento: '15'),
      ];

      await avisos.revisarPromociones(_sesion, base);
      expect(await avisos.revisarPromociones(_sesion, conNueva), 0);
      expect(notificador.mostrados, isEmpty);

      await preferencias.guardar(
        _sesion.id,
        const PreferenciasAvisos().copyWith(promociones: true),
      );
      const otraNueva = [
        ...conNueva,
        PromocionTienda(titulo: 'Propóleo', descripcion: '', descuento: '5'),
      ];
      expect(await avisos.revisarPromociones(_sesion, otraNueva), 1);
      expect(notificador.mostrados.single.$1, CanalAviso.promociones);
      expect(notificador.mostrados.single.$3, contains('Propóleo'));
    });
  });

  group('PB12 registro técnico sin datos sensibles', () {
    test('sanear quita correos, tokens y números largos', () {
      final texto = RegistroTecnico.sanear(
        'Fallo para cliente@dulcemiel.test con Bearer abc.def.ghi '
        'y token eyJhbGciOi.eyJzdWIiOi.firma tel 987654321 en /api/pedidos?x=1',
      );
      expect(texto, isNot(contains('cliente@dulcemiel.test')));
      expect(texto, isNot(contains('abc.def.ghi')));
      expect(texto, isNot(contains('eyJhbGciOi')));
      expect(texto, isNot(contains('987654321')));
      expect(texto, isNot(contains('x=1')));
    });

    test('omite claves sensibles y generaliza la ruta', () {
      final detalle = RegistroTecnico.describir({
        'ruta': RegistroTecnico.rutaGenerica('pedidos/15'),
        'codigo': 401,
        'email': 'cliente@dulcemiel.test',
        'tokenApi': 'secreto',
        'direccionEntrega': 'Av. Larco 123',
      });
      expect(detalle, contains('ruta=pedidos/:id'));
      expect(detalle, contains('codigo=401'));
      expect(detalle, contains('email=[omitido]'));
      expect(detalle, contains('tokenApi=[omitido]'));
      expect(detalle, contains('direccionEntrega=[omitido]'));
      expect(detalle, isNot(contains('Larco')));
    });

    test('conserva solo los últimos eventos', () async {
      final almacen = RegistroEnMemoria();
      final registro = RegistroTecnico(almacen, maximo: 3);
      for (var i = 0; i < 5; i++) {
        await registro.error('api_sin_respuesta', {'intento': i});
      }
      final eventos = await registro.listar();
      expect(eventos, hasLength(3));
      expect(eventos.first.detalle, 'intento=4');
      expect(eventos.first.nivel, NivelEvento.error);
    });
  });
}
