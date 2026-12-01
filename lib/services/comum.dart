/// Operações usadas por mais de um serviço: blocos, histórico, avisos e limite semanal.
library;

import 'package:sqflite/sqflite.dart';

import '../models/modelos.dart';
import '../util/datas.dart';
import 'regras.dart';

/// Situações que contam como uso no limite semanal (RN-08). Só o cancelamento dentro do prazo
/// devolve os blocos; o tardio continua contando.
const List<String> situacoesQueConsomemLimite = [
  'AGUARDANDO_APROVACAO',
  'CONFIRMADA',
  'REALIZADA',
  'AUSENCIA',
  'CANCELADA_TARDIA',
];

/// Tipos de reserva que consomem o limite semanal (RN-08). GRADE não consome.
const List<String> tiposQueConsomemLimite = ['EXTRA', 'RECORRENTE'];

/// Confere a lista de blocos de um pedido (RN-06) e devolve os blocos em ordem.
Future<List<BlocoHorario>> validarBlocos(DatabaseExecutor db, Parametros p, List<int> idsBlocos) async {
  final maximo = p.inteiro(Chave.maxBlocosSeguidos);
  if (idsBlocos.isEmpty || idsBlocos.length > maximo) {
    throw RegraViolada('RN-06', 'Escolha de 1 a $maximo blocos seguidos.');
  }
  if (idsBlocos.toSet().length != idsBlocos.length) {
    throw const RegraViolada('RN-06', 'Bloco repetido no pedido.');
  }
  final marcadores = List.filled(idsBlocos.length, '?').join(',');
  final linhas = await db.query('bloco_horario',
      where: 'id_bloco IN ($marcadores) AND ativo = 1', whereArgs: idsBlocos, orderBy: 'ordem');
  if (linhas.length != idsBlocos.length) {
    throw const RegraViolada('RN-06', 'Bloco inexistente ou fora de uso.');
  }
  final blocos = linhas.map(BlocoHorario.deLinha).toList();
  for (var i = 1; i < blocos.length; i++) {
    if (blocos[i].ordem != blocos[i - 1].ordem + 1 || blocos[i].turno != blocos[0].turno) {
      throw const RegraViolada('RN-06', 'Os blocos precisam ser seguidos e do mesmo turno.');
    }
  }
  return blocos;
}

/// Blocos seguidos a partir de [idBlocoInicio] (para fila e recorrência).
Future<List<int>> blocosAPartirDe(DatabaseExecutor db, int idBlocoInicio, int quantidade) async {
  final inicio = await db.query('bloco_horario', where: 'id_bloco = ?', whereArgs: [idBlocoInicio]);
  if (inicio.isEmpty) throw const RegraViolada('RN-06', 'Bloco inicial inexistente.');
  final ordem = inicio.first['ordem']! as int;
  final linhas = await db.query('bloco_horario',
      columns: ['id_bloco'],
      where: 'ordem >= ? AND ordem < ? AND ativo = 1',
      whereArgs: [ordem, ordem + quantidade],
      orderBy: 'ordem');
  return [for (final l in linhas) l['id_bloco']! as int];
}

/// Blocos já ocupados no laboratório e data, dentre [idsBlocos].
Future<List<int>> blocosOcupados(DatabaseExecutor db, int idLab, String data, List<int> idsBlocos) async {
  final marcadores = List.filled(idsBlocos.length, '?').join(',');
  final linhas = await db.query('reserva_bloco',
      columns: ['id_bloco'],
      where: 'id_laboratorio = ? AND data_reserva = ? AND ocupa_horario = 1 AND id_bloco IN ($marcadores)',
      whereArgs: [idLab, data, ...idsBlocos]);
  return [for (final l in linhas) l['id_bloco']! as int];
}

/// Blocos extras que o professor já usa na semana de [data] (RN-08).
Future<int> blocosExtrasNaSemana(DatabaseExecutor db, int idProfessor, String data) {
  final segunda = inicioDaSemana(lerIso(data));
  return _blocosExtrasEntre(db, idProfessor, segunda, segunda.add(const Duration(days: 6)));
}

/// Blocos extras que o professor já usa no mês de [data] (ordem da fila, RN-09).
Future<int> blocosExtrasNoMes(DatabaseExecutor db, int idProfessor, String data) {
  final d = lerIso(data);
  return _blocosExtrasEntre(db, idProfessor, DateTime(d.year, d.month), DateTime(d.year, d.month + 1, 0));
}

Future<int> _blocosExtrasEntre(DatabaseExecutor db, int idProfessor, DateTime primeiroDia, DateTime ultimoDia) async {
  final tipos = List.filled(tiposQueConsomemLimite.length, '?').join(',');
  final situacoes = List.filled(situacoesQueConsomemLimite.length, '?').join(',');
  final r = await db.rawQuery('''
    SELECT COUNT(*) AS n
      FROM reserva_bloco rb
      JOIN reserva r ON r.id_reserva = rb.id_reserva
     WHERE r.id_professor = ?
       AND r.data_reserva BETWEEN ? AND ?
       AND r.tipo IN ($tipos)
       AND r.situacao IN ($situacoes)''',
      [idProfessor, dataIso(primeiroDia), dataIso(ultimoDia), ...tiposQueConsomemLimite, ...situacoesQueConsomemLimite]);
  return r.first['n']! as int;
}

/// Limite semanal vigente do professor, já com a penalidade quando ela estiver ligada (RN-08, RN-13).
Future<int> limiteSemanal(DatabaseExecutor db, Parametros p, int idProfessor, String data) async {
  final base = p.inteiro(Chave.limiteExtraSemana);
  if (!p.simNao(Chave.penalidadeAtiva)) return base;
  final pen = await db.query('penalidade',
      columns: ['fator_limite'],
      where: 'id_professor = ? AND ? BETWEEN data_inicio AND data_fim',
      whereArgs: [idProfessor, data],
      orderBy: 'fator_limite',
      limit: 1);
  if (pen.isEmpty) return base;
  return (base * (pen.first['fator_limite']! as num)).floor();
}

Future<void> registrarHistorico(
  DatabaseExecutor db, {
  required int idReserva,
  required String? anterior,
  required String nova,
  required int? idUsuario,
  required DateTime agora,
  String? justificativa,
}) =>
    db.insert('historico_reserva', {
      'id_reserva': idReserva,
      'situacao_anterior': anterior,
      'situacao_nova': nova,
      'id_usuario': idUsuario,
      'justificativa': justificativa,
      'registrado_em': instanteIso(agora),
    });

/// Aviso no app (canal APP). O canal de e-mail fica para a próxima versão.
Future<void> avisar(
  DatabaseExecutor db, {
  required int idUsuario,
  required String tipo,
  required String titulo,
  required String mensagem,
  required DateTime agora,
  int? idReserva,
}) =>
    db.insert('notificacao', {
      'id_usuario': idUsuario,
      'id_reserva': idReserva,
      'canal': 'APP',
      'tipo': tipo,
      'titulo': titulo.length > 120 ? titulo.substring(0, 120) : titulo,
      'mensagem': mensagem,
      'situacao_envio': 'ENVIADA',
      'criada_em': instanteIso(agora),
      'enviada_em': instanteIso(agora),
    });

/// Início e fim de uma reserva (primeiro e último bloco).
Future<(DateTime, DateTime)> horarioDaReserva(DatabaseExecutor db, int idReserva) async {
  final r = await db.rawQuery('''
    SELECT r.data_reserva, MIN(b.hora_inicio) AS inicio, MAX(b.hora_fim) AS fim
      FROM reserva r
      JOIN reserva_bloco rb ON rb.id_reserva = r.id_reserva
      JOIN bloco_horario b ON b.id_bloco = rb.id_bloco
     WHERE r.id_reserva = ?
     GROUP BY r.id_reserva''', [idReserva]);
  if (r.isEmpty) throw StateError('reserva $idReserva sem blocos');
  final data = r.first['data_reserva']! as String;
  return (combinar(data, r.first['inicio']! as String), combinar(data, r.first['fim']! as String));
}

/// Erro de chave única do SQLite (RN-02 garantida pelo índice ux_reserva_bloco_ocupado).
bool ehConflitoDeHorario(Object erro) =>
    erro is DatabaseException && erro.isUniqueConstraintError();
