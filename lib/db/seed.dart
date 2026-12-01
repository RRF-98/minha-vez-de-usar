/// Dados de exemplo para a demonstração. Nomes e e-mails são fictícios.
///
/// As datas são relativas ao dia em que o banco é criado, para a agenda sempre ter
/// o que mostrar: um período letivo em andamento, uma reserva de amanhã (para testar
/// a fila) e uma ausência de ontem (para testar a contestação).
library;

import 'package:sqflite/sqflite.dart';

import '../util/datas.dart';

/// Domínio do e-mail institucional aceito no login (RN-01).
const String dominioInstitucional = 'faculdade.edu.br';

Future<void> semearDados(Transaction tx, DateTime agora) async {
  final hoje = soData(agora);
  final criado = instanteIso(agora);

  final idUnidade = await tx.insert('unidade', {
    'nome': 'Campus Centro',
    'endereco': 'Rua das Flores, 100',
  });

  final labs = <int>[];
  for (final (nome, sala, capacidade, situacao) in [
    ('Lab. Informática 1', 'Bloco B - 204', 40, 'ATIVO'),
    ('Lab. Informática 2', 'Bloco B - 206', 30, 'ATIVO'),
    ('Lab. Redes', 'Bloco C - 101', 24, 'ATIVO'),
    ('Lab. Hardware', 'Bloco C - 103', 20, 'MANUTENCAO'),
  ]) {
    labs.add(await tx.insert('laboratorio', {
      'id_unidade': idUnidade,
      'nome': nome,
      'sala': sala,
      'capacidade': capacidade,
      'situacao': situacao,
    }));
  }

  final idComputador = await tx.insert('recurso', {'nome': 'Computador', 'descricao': 'Estação de trabalho'});
  final idProjetor = await tx.insert('recurso', {'nome': 'Projetor', 'descricao': 'Projetor multimídia HDMI'});
  for (final (lab, recurso, qtd) in [
    (labs[0], idComputador, 40),
    (labs[0], idProjetor, 1),
    (labs[1], idComputador, 30),
    (labs[2], idComputador, 24),
  ]) {
    await tx.insert('laboratorio_recurso', {'id_laboratorio': lab, 'id_recurso': recurso, 'quantidade': qtd});
  }

  Future<int> usuario(String nome, String email, String? matricula, String perfil) => tx.insert('usuario', {
        'nome': nome,
        'email_institucional': '$email@$dominioInstitucional',
        'matricula': matricula,
        'perfil': perfil,
        'criado_em': criado,
      });
  final ana = await usuario('Ana Souza', 'ana.souza', 'PR20231', 'PROFESSOR');
  final carlos = await usuario('Carlos Lima', 'carlos.lima', 'PR20232', 'PROFESSOR');
  final beatriz = await usuario('Beatriz Ramos', 'beatriz.ramos', 'CO20201', 'COORDENACAO');
  await usuario('Diego Alves', 'diego.alves', 'TE20221', 'TECNICO');
  await usuario('Eduarda Melo', 'eduarda.melo', 'AL20241', 'ALUNO');

  final bd1 = await tx.insert('disciplina', {
    'codigo': 'ADS-BD1',
    'nome': 'Banco de Dados I',
    'curso': 'Análise e Desenv. de Sistemas',
  });
  await tx.insert('disciplina', {
    'codigo': 'ADS-PM1',
    'nome': 'Programação Mobile',
    'curso': 'Análise e Desenv. de Sistemas',
  });

  await tx.insert('periodo_letivo', {
    'descricao': '${hoje.year}.${hoje.month <= 6 ? 1 : 2}',
    'data_inicio': dataIso(hoje.subtract(const Duration(days: 60))),
    'data_fim': dataIso(hoje.add(const Duration(days: 120))),
    'reservas_abertas': 1,
  });

  final blocos = <int, int>{}; // ordem -> id_bloco
  for (final (turno, ordem, inicio, fim) in [
    ('MANHA', 1, '07:30', '08:20'),
    ('MANHA', 2, '08:20', '09:10'),
    ('MANHA', 3, '09:20', '10:10'),
    ('MANHA', 4, '10:10', '11:00'),
    ('TARDE', 5, '13:30', '14:20'),
    ('TARDE', 6, '14:20', '15:10'),
    ('TARDE', 7, '15:20', '16:10'),
    ('TARDE', 8, '16:10', '17:00'),
    ('NOITE', 9, '19:00', '19:50'),
    ('NOITE', 10, '19:50', '20:40'),
    ('NOITE', 11, '20:50', '21:40'),
    ('NOITE', 12, '21:40', '22:30'),
  ]) {
    blocos[ordem] = await tx.insert('bloco_horario', {
      'turno': turno,
      'ordem': ordem,
      'hora_inicio': inicio,
      'hora_fim': fim,
    });
  }

  for (final (chave, valor, unidade, descricao, regra) in [
    ('ANTECEDENCIA_MAX_DIAS', '30', 'dias', 'Antecedência máxima para reservar', 'RN-05'),
    ('ANTECEDENCIA_MIN_HORAS', '24', 'horas', 'Antecedência mínima; dispensada na chamada da fila', 'RN-05'),
    ('MAX_BLOCOS_SEGUIDOS', '4', 'blocos', 'Blocos seguidos por reserva', 'RN-06'),
    ('LIMITE_EXTRA_SEMANA', '6', 'blocos', 'Blocos extras por professor na semana', 'RN-08'),
    ('PRAZO_CANCELAMENTO_HORAS', '24', 'horas', 'Cancelar depois disso = cancelamento tardio', 'RN-12'),
    ('TOLERANCIA_AUSENCIA_MIN', '20', 'minutos', 'Tempo sem chegada até liberar o laboratório', 'RN-13'),
    ('PRAZO_RESPOSTA_FILA_MIN', '30', 'minutos', 'Prazo para aceitar a chamada, sempre antes do início da aula', 'RN-09'),
    ('AUSENCIAS_PARA_PENALIDADE', '2', 'ausências', 'Ausências no mês que geram penalidade', 'RN-13'),
    ('PENALIDADE_FATOR_LIMITE', '0.5', 'fator', 'Multiplicador do limite semanal', 'RN-13'),
    ('PENALIDADE_DURACAO_DIAS', '14', 'dias', 'Duração da penalidade', 'RN-13'),
    ('PENALIDADE_ATIVA', 'NAO', 'sim/não', 'Liga a penalidade só depois do piloto', 'RN-13'),
    ('PRAZO_CONTESTACAO_DIAS_UTEIS', '5', 'dias', 'Prazo para contestar uma ausência', 'RN-13'),
  ]) {
    await tx.insert('parametro_regra', {
      'chave': chave,
      'valor': valor,
      'unidade_medida': unidade,
      'descricao': descricao,
      'regra_ref': regra,
      'atualizado_em': criado,
      'atualizado_por': beatriz,
    });
  }

  // Carlos já reservou o Lab. Informática 1 amanhã às 19:00 (2 blocos): a Ana pode entrar na fila.
  await _reservaExemplo(tx,
      lab: labs[0],
      professor: carlos,
      disciplina: bd1,
      data: hoje.add(const Duration(days: 1)),
      blocosIds: [blocos[9]!, blocos[10]!],
      situacao: 'CONFIRMADA',
      criadaEm: criado);

  // Ana não apareceu ontem no Lab. Redes: ausência automática, que ela pode contestar.
  final idAusente = await _reservaExemplo(tx,
      lab: labs[2],
      professor: ana,
      disciplina: bd1,
      data: hoje.subtract(const Duration(days: 1)),
      blocosIds: [blocos[5]!],
      situacao: 'AUSENCIA',
      criadaEm: criado,
      ocupa: false);
  await tx.insert('registro_presenca', {
    'id_reserva': idAusente,
    'status': 'AUSENTE',
    'origem': 'AUTOMATICO',
    'registrado_em': instanteIso(hoje.subtract(const Duration(days: 1)).add(const Duration(hours: 13, minutes: 50))),
  });
}

Future<int> _reservaExemplo(
  Transaction tx, {
  required int lab,
  required int professor,
  required int disciplina,
  required DateTime data,
  required List<int> blocosIds,
  required String situacao,
  required String criadaEm,
  bool ocupa = true,
}) async {
  final id = await tx.insert('reserva', {
    'id_laboratorio': lab,
    'id_professor': professor,
    'id_disciplina': disciplina,
    'data_reserva': dataIso(data),
    'tipo': 'EXTRA',
    'situacao': situacao,
    'criada_em': criadaEm,
  });
  for (final b in blocosIds) {
    await tx.insert('reserva_bloco', {
      'id_reserva': id,
      'id_bloco': b,
      'id_laboratorio': lab,
      'data_reserva': dataIso(data),
      'ocupa_horario': ocupa ? 1 : 0,
    });
  }
  await tx.insert('historico_reserva', {
    'id_reserva': id,
    'situacao_nova': situacao,
    'justificativa': 'Dado de exemplo',
    'registrado_em': criadaEm,
  });
  return id;
}
