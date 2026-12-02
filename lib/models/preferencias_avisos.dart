/// Preferencias de avisos del cliente (PB10 y PB11).
///
/// Las promociones vienen DESACTIVADAS por defecto: el consentimiento
/// promocional nunca se preselecciona (criterio ético de OE03).
/// Los avisos de pedido informan sobre una compra ya hecha y vienen activos,
/// pero el cliente también puede apagarlos.
class PreferenciasAvisos {
  const PreferenciasAvisos({
    this.avisosPedidos = true,
    this.promociones = false,
    this.actualizadoEn,
  });

  final bool avisosPedidos;
  final bool promociones;
  final DateTime? actualizadoEn;

  PreferenciasAvisos copyWith({bool? avisosPedidos, bool? promociones}) =>
      PreferenciasAvisos(
        avisosPedidos: avisosPedidos ?? this.avisosPedidos,
        promociones: promociones ?? this.promociones,
        actualizadoEn: DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
    'avisosPedidos': avisosPedidos,
    'promociones': promociones,
    'actualizadoEn': actualizadoEn?.toIso8601String(),
  };

  factory PreferenciasAvisos.fromJson(Map<String, dynamic> json) =>
      PreferenciasAvisos(
        avisosPedidos: json['avisosPedidos'] != false,
        promociones: json['promociones'] == true,
        actualizadoEn: DateTime.tryParse('${json['actualizadoEn']}'),
      );
}
