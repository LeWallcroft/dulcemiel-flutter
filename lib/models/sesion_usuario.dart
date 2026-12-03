class SesionUsuario {
  const SesionUsuario({
    required this.tokenApi,
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    this.firebaseUid,
  });

  final String tokenApi;
  final int id;
  final String nombre;
  final String email;
  final String rol;
  final String? firebaseUid;

  factory SesionUsuario.fromJson(Map<String, dynamic> json) {
    return SesionUsuario(
      tokenApi: json['tokenApi'] as String,
      firebaseUid: json['firebaseUid'] as String?,
      id: (json['id'] as num).toInt(),
      nombre: json['nombre']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      rol: json['rol']?.toString() ?? 'usuario',
    );
  }

  Map<String, dynamic> toJson() => {
    'tokenApi': tokenApi,
    'firebaseUid': firebaseUid,
    'id': id,
    'nombre': nombre,
    'email': email,
    'rol': rol,
  };

  factory SesionUsuario.fromApi({
    required String token,
    required Map<String, dynamic> usuario,
    String? firebaseUid,
  }) => SesionUsuario(
    tokenApi: token,
    firebaseUid: firebaseUid,
    id: (usuario['id'] as num).toInt(),
    nombre: usuario['nombre']?.toString() ?? '',
    email: usuario['email']?.toString() ?? '',
    rol: usuario['rol']?.toString() ?? 'usuario',
  );
}
