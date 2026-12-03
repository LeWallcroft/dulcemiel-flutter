import '../models/perfil_usuario.dart';
import 'autenticacion_repository.dart';

class PerfilRepository {
  const PerfilRepository(this._autenticacionRepository);
  final AutenticacionRepository _autenticacionRepository;

  Future<PerfilUsuario> cargar({void Function(bool)? indicarCopia}) async =>
      PerfilUsuario.fromJson(
        await _autenticacionRepository.consultarPerfil(
          indicarCopia: indicarCopia,
        ),
      );
}
