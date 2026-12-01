/// Fila de espera de horário ocupado (RN-09, ajustes 1 e 4).
library;

import 'package:sqflite/sqflite.dart';

import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum.dart';
import 'regras.dart';
import 'reservas.dart';

/// Situações em que o pedido ainda está vivo na fila.
const List<String> situacoesAtivasDaFila = ['AGUARDANDO', 'CHAMADO'];

class ServicoFila {
  ServicoFila(this._db, this._relogio, this._reservas);

  final Database _db;
  final DateTime Function() _relogio;
  final ServicoReservas _reservas;

  /// Entra na fila de um horário ocupado.
  Future<int> entrar({
    required Usuario usuario,
    required int idLab,
    required String data,
    required List<int> idsBlocos,
    int? idDisciplina,
  }) =>
      _db.transaction((tx) async {
        final agora = _relogio();
        final p = await Parametros.ler(tx);
        if (!usuario.ativo || !usuario.podeReservar) {
          throw const RegraViolada('RN-17', 'Só professor com acesso ativo entra na fila.');
        }
        final blocos = await validarBlocos(tx, p, idsBlocos);
        final inicio = combinar(data, blocos.first.horaInicio);
        final maxDias = p.inteiro(Chave.antecedenciaMaxDias);
        if (!inicio.isAfter(agora)) throw const RegraViolada('RN-05', 'Este horário já começou.');
        if (soData(inicio).isAfter(soData(agora).add(Duration(days: maxDias)))) {
          throw RegraViolada('RN-05', 'A fila aceita até $maxDias dias à frente.');
        }

        final ocupacao = await _reservas.ocupacao(idLab, data, executor: tx);
        final ocupados = [for (final id in idsBlocos) if (ocupacao.containsKey(id)) ocupacao[id]!];
        if (ocupados.isEmpty) {
          throw const RegraViolada('RN-09', 'Horário livre: faça a reserva direto.');
        }
        if (ocupados.any((o) => o.idProfessor == usuario.id)) {
          throw const RegraViolada('RN-09', 'Você já ocupa parte deste horário.');
        }
        final marcadores = List.filled(situacoesAtivasDaFila.length, '?').join(',');
        final repetido = await tx.query('fila_espera',
            where: 'id_professor = ? AND id_laboratorio = ? AND data_desejada = ? AND id_bloco_inicio = ? '
                'AND situacao IN ($marcadores)',
            whereArgs: [usuario.id, idLab, data, blocos.first.id, ...situacoesAtivasDaFila],
            limit: 1);
        if (repetido.isNotEmpty) throw const RegraViolada('RN-09', 'Você já está na fila deste horário.');

        return tx.insert('fila_espera', {
          'id_laboratorio': idLab,
          'id_professor': usuario.id,
          'id_disciplina': idDisciplina,
          'data_desejada': data,
          'id_bloco_inicio': blocos.first.id,
          'qtd_blocos': blocos.length,
          'pedida_em': instanteIso(agora),
        });
      });

  /// Chama o próximo da fila de um laboratório e data depois de uma liberação por cancelamento
  /// ou desistência. Liberação por ausência NÃO chama a fila (ajuste 4).
  ///
  /// RN-09: primeiro quem usou menos blocos extras na semana; empate, quem pediu antes.
  /// Só um chamado vivo por vez em cada laboratório e data.
  Future<void> chamarProximo(Transaction tx, {required int idLab, required String data}) async {
    final agora = _relogio();
    final p = await Parametros.ler(tx);

    final chamadoVivo = await tx.query('fila_espera',
        where: "id_laboratorio = ? AND data_desejada = ? AND situacao = 'CHAMADO' AND prazo_resposta > ?",
        whereArgs: [idLab, data, instanteIso(agora)],
        limit: 1);
    if (chamadoVivo.isNotEmpty) return;

    final candidatos = await tx.query('fila_espera',
        where: "id_laboratorio = ? AND data_desejada = ? AND situacao = 'AGUARDANDO'",
        whereArgs: [idLab, data]);
    final elegiveis = <(Map<String, Object?>, int, DateTime)>[];
    for (final c in candidatos) {
      final ids = await blocosAPartirDe(tx, c['id_bloco_inicio']! as int, c['qtd_blocos']! as int);
      if (ids.length != c['qtd_blocos']) continue;
      if ((await blocosOcupados(tx, idLab, data, ids)).isNotEmpty) continue;
      final bloco = await tx.query('bloco_horario',
          columns: ['hora_inicio'], where: 'id_bloco = ?', whereArgs: [c['id_bloco_inicio']]);
      final inicio = combinar(data, bloco.first['hora_inicio']! as String);
      if (!inicio.isAfter(agora)) continue;
      final usados = await blocosExtrasNaSemana(tx, c['id_professor']! as int, data);
      elegiveis.add((c, usados, inicio));
    }
    if (elegiveis.isEmpty) return;
    elegiveis.sort((a, b) {
      final porUso = a.$2.compareTo(b.$2);
      return porUso != 0 ? porUso : (a.$1['pedida_em']! as String).compareTo(b.$1['pedida_em']! as String);
    });
    final (escolhido, _, inicio) = elegiveis.first;

    final porMinutos = agora.add(Duration(minutes: p.inteiro(Chave.prazoRespostaFilaMin)));
    final prazo = porMinutos.isBefore(inicio) ? porMinutos : inicio; // ajuste 4: sempre antes da aula
    await tx.update(
        'fila_espera',
        {
          'situacao': 'CHAMADO',
          'chamado_em': instanteIso(agora),
          'prazo_resposta': instanteIso(prazo),
        },
        where: 'id_fila = ?',
        whereArgs: [escolhido['id_fila']]);
    await avisar(tx,
        idUsuario: escolhido['id_professor']! as int,
        tipo: 'CHAMADA_FILA',
        titulo: 'Sua vez: horário liberado em ${dataBr(data)}',
        mensagem: 'Aceite na aba Fila até ${instanteBr(instanteIso(prazo))}.',
        agora: agora);
  }

  /// Aceita a chamada: cria a reserva sem exigir a antecedência mínima (ajuste 1).
  Future<int> aceitar(Usuario usuario, int idFila) => _db.transaction((tx) async {
        final agora = _relogio();
        final f = await tx.query('fila_espera', where: 'id_fila = ?', whereArgs: [idFila]);
        if (f.isEmpty || f.first['id_professor'] != usuario.id) {
          throw const RegraViolada('RN-09', 'Pedido da fila não encontrado.');
        }
        final item = f.first;
        if (item['situacao'] != 'CHAMADO') throw const RegraViolada('RN-09', 'Este pedido não foi chamado.');
        final prazo = item['prazo_resposta'] as String?;
        if (prazo == null || lerIso(prazo).isBefore(agora)) {
          throw const RegraViolada('RN-09', 'O prazo para aceitar já passou.');
        }
        final ids = await blocosAPartirDe(tx, item['id_bloco_inicio']! as int, item['qtd_blocos']! as int);
        final idReserva = await _reservas.reservarEm(tx,
            usuario: usuario,
            idLab: item['id_laboratorio']! as int,
            data: item['data_desejada']! as String,
            idsBlocos: ids,
            idDisciplina: item['id_disciplina'] as int?,
            viaFila: true);
        await tx.update('fila_espera', {'situacao': 'ACEITO', 'id_reserva_gerada': idReserva},
            where: 'id_fila = ?', whereArgs: [idFila]);
        return idReserva;
      });

  /// Desiste do pedido. Se ele estava chamado, a vez passa para o próximo.
  Future<void> desistir(Usuario usuario, int idFila) => _db.transaction((tx) async {
        final f = await tx.query('fila_espera', where: 'id_fila = ?', whereArgs: [idFila]);
        if (f.isEmpty || f.first['id_professor'] != usuario.id) {
          throw const RegraViolada('RN-09', 'Pedido da fila não encontrado.');
        }
        if (!situacoesAtivasDaFila.contains(f.first['situacao'])) {
          throw const RegraViolada('RN-09', 'Este pedido já foi encerrado.');
        }
        await tx.update('fila_espera', {'situacao': 'CANCELADO'}, where: 'id_fila = ?', whereArgs: [idFila]);
        if (f.first['situacao'] == 'CHAMADO') {
          await chamarProximo(tx,
              idLab: f.first['id_laboratorio']! as int, data: f.first['data_desejada']! as String);
        }
      });

  /// Chamadas com prazo vencido viram EXPIRADO e a vez passa adiante. Pedidos de horário que
  /// já começou são encerrados como EXPIRADO.
  Future<void> expirarVencidos() => _db.transaction((tx) async {
        final agora = instanteIso(_relogio());
        final vencidos = await tx.query('fila_espera',
            where: "situacao = 'CHAMADO' AND prazo_resposta <= ?", whereArgs: [agora]);
        for (final v in vencidos) {
          await tx.update('fila_espera', {'situacao': 'EXPIRADO'}, where: 'id_fila = ?', whereArgs: [v['id_fila']]);
        }
        for (final v in vencidos) {
          await chamarProximo(tx, idLab: v['id_laboratorio']! as int, data: v['data_desejada']! as String);
        }
        await tx.update('fila_espera', {'situacao': 'EXPIRADO'},
            where: "situacao = 'AGUARDANDO' AND data_desejada < ?", whereArgs: [dataIso(_relogio())]);
      });

  Future<List<ItemFila>> listar(int idProfessor) async {
    final linhas = await _db.rawQuery('''
      SELECT f.id_fila, f.data_desejada, f.qtd_blocos, f.situacao, f.pedida_em, f.prazo_resposta,
             l.nome AS laboratorio, b.hora_inicio
        FROM fila_espera f
        JOIN laboratorio l ON l.id_laboratorio = f.id_laboratorio
        JOIN bloco_horario b ON b.id_bloco = f.id_bloco_inicio
       WHERE f.id_professor = ?
       ORDER BY f.pedida_em DESC''', [idProfessor]);
    return linhas.map(ItemFila.deLinha).toList();
  }
}
