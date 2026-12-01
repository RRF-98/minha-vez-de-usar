/// Agenda, reserva e cancelamento (RN-02, RN-05, RN-06, RN-07, RN-08, RN-12, RN-17).
library;

import 'package:sqflite/sqflite.dart';

import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum.dart';
import 'fila.dart';
import 'regras.dart';

class ServicoReservas {
  ServicoReservas(this._db, this._relogio);

  final Database _db;
  final DateTime Function() _relogio;
  late final ServicoFila fila;

  Future<List<Laboratorio>> laboratorios() async =>
      (await _db.query('laboratorio', orderBy: 'nome')).map(Laboratorio.deLinha).toList();

  Future<List<BlocoHorario>> blocos() async =>
      (await _db.query('bloco_horario', where: 'ativo = 1', orderBy: 'ordem')).map(BlocoHorario.deLinha).toList();

  Future<List<Disciplina>> disciplinas() async =>
      (await _db.query('disciplina', where: 'ativa = 1', orderBy: 'nome')).map(Disciplina.deLinha).toList();

  /// Bloco -> quem ocupa, no laboratório e data. Dentro de transação, passe [executor] = a
  /// transação: no sqflite, usar o banco por fora de uma transação aberta trava (impasse).
  Future<Map<int, OcupacaoBloco>> ocupacao(int idLab, String data, {DatabaseExecutor? executor}) async {
    final linhas = await (executor ?? _db).rawQuery('''
      SELECT rb.id_bloco, r.id_reserva, r.id_professor, u.nome
        FROM reserva_bloco rb
        JOIN reserva r ON r.id_reserva = rb.id_reserva
        JOIN usuario u ON u.id_usuario = r.id_professor
       WHERE rb.id_laboratorio = ? AND rb.data_reserva = ? AND rb.ocupa_horario = 1''', [idLab, data]);
    return {
      for (final l in linhas)
        l['id_bloco']! as int: OcupacaoBloco(
          idReserva: l['id_reserva']! as int,
          idProfessor: l['id_professor']! as int,
          professor: l['nome']! as String,
        ),
    };
  }

  /// Motivo do bloqueio do laboratório que cobre a data, ou null.
  Future<String?> bloqueioNoDia(int idLab, String data) async {
    final linhas = await _db.query('bloqueio',
        columns: ['motivo'],
        where: 'id_laboratorio = ? AND inicio < ? AND fim > ?',
        whereArgs: [idLab, '${data}T23:59:59', '${data}T00:00:00'],
        limit: 1);
    return linhas.isEmpty ? null : linhas.first['motivo']! as String;
  }

  /// Cria uma reserva EXTRA. Lança [RegraViolada] quando o pedido fere uma regra.
  Future<int> reservar({
    required Usuario usuario,
    required int idLab,
    required String data,
    required List<int> idsBlocos,
    int? idDisciplina,
  }) =>
      _db.transaction((tx) => reservarEm(tx,
          usuario: usuario, idLab: idLab, data: data, idsBlocos: idsBlocos, idDisciplina: idDisciplina));

  /// Mesma regra de [reservar], dentro de uma transação já aberta (usada pela fila).
  Future<int> reservarEm(
    Transaction tx, {
    required Usuario usuario,
    required int idLab,
    required String data,
    required List<int> idsBlocos,
    int? idDisciplina,
    bool viaFila = false,
  }) async {
    final agora = _relogio();
    final p = await Parametros.ler(tx);

    if (!usuario.ativo || !usuario.podeReservar) {
      throw const RegraViolada('RN-17', 'Só professor com acesso ativo pode reservar.');
    }
    final lab = await tx.query('laboratorio', where: 'id_laboratorio = ?', whereArgs: [idLab]);
    if (lab.isEmpty || !Laboratorio.deLinha(lab.first).ativo) {
      throw const RegraViolada('RN-03', 'Laboratório inexistente ou fora de uso.');
    }
    final blocos = await validarBlocos(tx, p, idsBlocos);

    final periodo = await tx.query('periodo_letivo',
        where: '? BETWEEN data_inicio AND data_fim AND reservas_abertas = 1', whereArgs: [data], limit: 1);
    if (periodo.isEmpty) {
      throw const RegraViolada('RN-07', 'Reservas extras fechadas para esta data.');
    }

    final inicio = combinar(data, blocos.first.horaInicio);
    final fim = combinar(data, blocos.last.horaFim);
    if (viaFila) {
      // Ajuste 1: a chamada da fila dispensa a antecedência mínima, mas não aceita horário passado.
      if (!inicio.isAfter(agora)) throw const RegraViolada('RN-05', 'Este horário já começou.');
    } else {
      final minHoras = p.inteiro(Chave.antecedenciaMinHoras);
      final maxDias = p.inteiro(Chave.antecedenciaMaxDias);
      if (inicio.isBefore(agora.add(Duration(hours: minHoras)))) {
        throw RegraViolada('RN-05', 'Reserve com pelo menos $minHoras h de antecedência.');
      }
      if (soData(inicio).isAfter(soData(agora).add(Duration(days: maxDias)))) {
        throw RegraViolada('RN-05', 'Reserve com no máximo $maxDias dias de antecedência.');
      }
    }

    final bloqueado = await tx.query('bloqueio',
        where: 'id_laboratorio = ? AND inicio < ? AND fim > ?',
        whereArgs: [idLab, instanteIso(fim), instanteIso(inicio)],
        limit: 1);
    if (bloqueado.isNotEmpty) {
      throw RegraViolada('RN-15', 'Laboratório bloqueado: ${bloqueado.first['motivo']}.');
    }

    if ((await blocosOcupados(tx, idLab, data, idsBlocos)).isNotEmpty) {
      throw const RegraViolada('RN-02', 'Horário ocupado. Você pode entrar na fila de espera.');
    }

    final usados = await blocosExtrasNaSemana(tx, usuario.id, data);
    final limite = await limiteSemanal(tx, p, usuario.id, data);
    if (usados + idsBlocos.length > limite) {
      throw RegraViolada('RN-08', 'Limite semanal de $limite blocos extras: você já usa $usados.');
    }

    final idReserva = await tx.insert('reserva', {
      'id_laboratorio': idLab,
      'id_professor': usuario.id,
      'id_disciplina': idDisciplina,
      'data_reserva': data,
      'tipo': 'EXTRA',
      'via_fila': viaFila ? 1 : 0,
      'situacao': 'CONFIRMADA',
      'criada_em': instanteIso(agora),
    });
    try {
      for (final b in blocos) {
        await tx.insert('reserva_bloco', {
          'id_reserva': idReserva,
          'id_bloco': b.id,
          'id_laboratorio': idLab,
          'data_reserva': data,
        });
      }
    } on DatabaseException catch (e) {
      // Outro pedido gravou o mesmo bloco entre a conferência e a gravação: o índice único segura.
      if (ehConflitoDeHorario(e)) {
        throw const RegraViolada('RN-02', 'Horário acabou de ser ocupado. Você pode entrar na fila.');
      }
      rethrow;
    }
    await registrarHistorico(tx,
        idReserva: idReserva, anterior: null, nova: 'CONFIRMADA', idUsuario: usuario.id, agora: agora);
    await avisar(tx,
        idUsuario: usuario.id,
        idReserva: idReserva,
        tipo: 'CONFIRMACAO',
        titulo: 'Reserva confirmada: ${dataBr(data)}',
        mensagem: '${lab.first['nome']}, ${blocos.first.horaInicio}–${blocos.last.horaFim}.',
        agora: agora);
    return idReserva;
  }

  /// Cancela a reserva do próprio professor. Depois do prazo vira CANCELADA_TARDIA (RN-12).
  Future<String> cancelar(Usuario usuario, int idReserva) => _db.transaction((tx) async {
        final agora = _relogio();
        final p = await Parametros.ler(tx);
        final r = await tx.query('reserva', where: 'id_reserva = ?', whereArgs: [idReserva]);
        if (r.isEmpty || r.first['id_professor'] != usuario.id) {
          throw const RegraViolada('RN-12', 'Reserva não encontrada.');
        }
        if (r.first['situacao'] != 'CONFIRMADA') {
          throw const RegraViolada('RN-12', 'Só reserva confirmada pode ser cancelada.');
        }
        final (inicio, _) = await horarioDaReserva(tx, idReserva);
        if (!inicio.isAfter(agora)) {
          throw const RegraViolada('RN-12', 'A aula já começou; não dá mais para cancelar.');
        }
        final prazo = p.inteiro(Chave.prazoCancelamentoHoras);
        final nova = inicio.difference(agora) < Duration(hours: prazo) ? 'CANCELADA_TARDIA' : 'CANCELADA';

        await tx.update('reserva', {'situacao': nova, 'cancelada_em': instanteIso(agora)},
            where: 'id_reserva = ?', whereArgs: [idReserva]);
        await tx.update('reserva_bloco', {'ocupa_horario': 0}, where: 'id_reserva = ?', whereArgs: [idReserva]);
        await registrarHistorico(tx,
            idReserva: idReserva, anterior: 'CONFIRMADA', nova: nova, idUsuario: usuario.id, agora: agora);
        await avisar(tx,
            idUsuario: usuario.id,
            idReserva: idReserva,
            tipo: 'CANCELAMENTO',
            titulo: nova == 'CANCELADA_TARDIA' ? 'Cancelamento tardio registrado' : 'Reserva cancelada',
            mensagem: nova == 'CANCELADA_TARDIA'
                ? 'Cancelada com menos de $prazo h de antecedência.'
                : 'O horário foi liberado.',
            agora: agora);
        await fila.chamarProximo(tx,
            idLab: r.first['id_laboratorio']! as int, data: r.first['data_reserva']! as String);
        return nova;
      });

  /// Reservas do professor (ou de todos, se [idProfessor] for null), mais recentes primeiro.
  Future<List<ReservaResumo>> listar({int? idProfessor, String? data}) async {
    final filtros = <String>[];
    final args = <Object?>[];
    if (idProfessor != null) {
      filtros.add('r.id_professor = ?');
      args.add(idProfessor);
    }
    if (data != null) {
      filtros.add('r.data_reserva = ?');
      args.add(data);
    }
    final where = filtros.isEmpty ? '' : 'WHERE ${filtros.join(' AND ')}';
    final linhas = await _db.rawQuery('''
      SELECT r.id_reserva, r.id_professor, r.data_reserva, r.situacao, r.tipo, r.via_fila,
             l.nome AS laboratorio, u.nome AS professor, d.nome AS disciplina,
             MIN(b.hora_inicio) AS hora_inicio, MAX(b.hora_fim) AS hora_fim, COUNT(*) AS qtd_blocos,
             p.status AS presenca, p.id_presenca,
             (SELECT c.situacao FROM contestacao_ausencia c WHERE c.id_presenca = p.id_presenca) AS contestacao
        FROM reserva r
        JOIN laboratorio l ON l.id_laboratorio = r.id_laboratorio
        JOIN usuario u ON u.id_usuario = r.id_professor
        LEFT JOIN disciplina d ON d.id_disciplina = r.id_disciplina
        JOIN reserva_bloco rb ON rb.id_reserva = r.id_reserva
        JOIN bloco_horario b ON b.id_bloco = rb.id_bloco
        LEFT JOIN registro_presenca p ON p.id_reserva = r.id_reserva
       $where
       GROUP BY r.id_reserva
       ORDER BY r.data_reserva DESC, hora_inicio''', args);
    return linhas.map(ReservaResumo.deLinha).toList();
  }
}
