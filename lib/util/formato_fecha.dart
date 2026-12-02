/// Formatos de fecha legibles para la interfaz (sin dependencias externas).
String _dos(int n) => n.toString().padLeft(2, '0');

/// 2026-11-28 18:40 -> "28/11/2026 18:40".
String fechaHoraCorta(DateTime fecha) {
  final f = fecha.toLocal();
  return '${_dos(f.day)}/${_dos(f.month)}/${f.year} ${_dos(f.hour)}:${_dos(f.minute)}';
}

/// Texto del aviso de datos guardados (PB09).
String textoDatosGuardados(DateTime? fecha) => fecha == null
    ? 'Mostrando datos guardados.'
    : 'Mostrando datos guardados el ${fechaHoraCorta(fecha)}.';
