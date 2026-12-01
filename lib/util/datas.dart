/// Conversões de data e hora entre Dart e o texto ISO gravado no SQLite.
library;

/// `AAAA-MM-DD` de uma data local.
String dataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_dois(d.month)}-${_dois(d.day)}';

/// `AAAA-MM-DDTHH:MM:SS` de um instante local (sem fuso: o app é de uma unidade só).
String instanteIso(DateTime d) =>
    '${dataIso(d)}T${_dois(d.hour)}:${_dois(d.minute)}:${_dois(d.second)}';

/// Lê `AAAA-MM-DD` ou `AAAA-MM-DDTHH:MM:SS`. Lança [FormatException] se inválido.
DateTime lerIso(String texto) => DateTime.parse(texto);

/// Junta uma data `AAAA-MM-DD` e uma hora `HH:MM` num instante local.
DateTime combinar(String dataIsoTexto, String horaHHMM) {
  final partes = horaHHMM.split(':');
  if (partes.length != 2) {
    throw FormatException('hora fora do formato HH:MM', horaHHMM);
  }
  final d = lerIso(dataIsoTexto);
  return DateTime(d.year, d.month, d.day, int.parse(partes[0]), int.parse(partes[1]));
}

/// Data sem hora (meia-noite local).
DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

/// Segunda-feira da semana de [d] (a semana do limite RN-08 vai de segunda a domingo).
DateTime inicioDaSemana(DateTime d) => soData(d).subtract(Duration(days: d.weekday - DateTime.monday));

/// Soma [dias] dias úteis (segunda a sexta) a [d].
DateTime somarDiasUteis(DateTime d, int dias) {
  var atual = soData(d);
  var restantes = dias;
  while (restantes > 0) {
    atual = atual.add(const Duration(days: 1));
    if (atual.weekday <= DateTime.friday) restantes--;
  }
  return atual;
}

/// `DD/MM/AAAA` para exibir.
String dataBr(String dataIsoTexto) {
  final d = lerIso(dataIsoTexto);
  return '${_dois(d.day)}/${_dois(d.month)}/${d.year}';
}

/// `DD/MM HH:MM` para exibir um instante.
String instanteBr(String instanteIsoTexto) {
  final d = lerIso(instanteIsoTexto);
  return '${_dois(d.day)}/${_dois(d.month)} ${_dois(d.hour)}:${_dois(d.minute)}';
}

String _dois(int n) => n.toString().padLeft(2, '0');
