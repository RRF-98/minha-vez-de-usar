/// Presença, ausência automática, correção pelo técnico e contestação (RN-13, ajustes 4 e 6).
library;

import 'package:sqflite/sqflite.dart';

import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum.dart';
import 'regras.dart';

/// Quanto antes do início o professor já pode confirmar a chegada.
const Duration antecedenciaConfirmacao = Duration(minutes: 15);

class ServicoPresenca {
  ServicoPresenca(this._db, this._relogio);

  final Database _db;
  final DateTime Function() _relogio;

  /// O professor confirma que chegou (de 15 min antes do início até o fim da tolerância).
  Future<void> confirmar(Usuario usuario, int idReserva) => _db.transaction((tx) async {
        final agora = _relogio();
        final p = await Parametros.ler(tx);
        final r = await tx.query('reserva', where: 'id_reserva = ?', whereArgs: [idReserva]);
        if (r.isEmpty || r.first['id_professor'] != usuario.id) {
          throw const RegraViolada('RN-13', 'Reserva não encontrada.');
        }
        if (r.first['situacao'] != 'CONFIRMADA') {
          throw const RegraViolada('RN-13', 'Só reserva confirmada recebe presença.');
        }
        final (inicio, _) = await horarioDaReserva(tx, idReserva);
        final limite = inicio.add(Duration(minutes: p.inteiro(Chave.toleranciaAusenciaMin)));
        if (agora.isBefore(inicio.subtract(antecedenciaConfirmacao)) || agora.isAfter(limite)) {
          throw const RegraViolada('RN-13', 'A confirmação abre 15 min antes da aula e fecha no fim da tolerância.');
        }
        await tx.insert('registro_presenca', {
          'id_reserva': idReserva,
          'status': 'PRESENTE',
          'origem': 'PROFESSOR',
          'registrado_por': usuario.id,
          'registrado_em': instanteIso(agora),
        });
        await _mudarSituacao(tx, idReserva, 'CONFIRMADA', 'REALIZADA', usuario.id, agora);
      });

  /// O técnico registra ou corrige a presença. Correção exige motivo.
  Future<void> registrarPeloTecnico(Usuario tecnico, int idReserva, {required bool presente, String? motivo}) =>
      _db.transaction((tx) async {
        final agora = _relogio();
        if (!tecnico.ativo || tecnico.perfil != Perfil.tecnico) {
          throw const RegraViolada('RN-13', 'Só o técnico registra presença por outra pessoa.');
        }
        final r = await tx.query('reserva', where: 'id_reserva = ?', whereArgs: [idReserva]);
        if (r.isEmpty) throw const RegraViolada('RN-13', 'Reserva não encontrada.');
        final situacao = r.first['situacao']! as String;
        if (!['CONFIRMADA', 'REALIZADA', 'AUSENCIA'].contains(situacao)) {
          throw const RegraViolada('RN-13', 'Esta reserva não recebe presença.');
        }
        final (inicio, _) = await horarioDaReserva(tx, idReserva);
        if (agora.isBefore(inicio.subtract(antecedenciaConfirmacao))) {
          throw const RegraViolada('RN-13', 'A aula ainda não começou.');
        }
        final status = presente ? 'PRESENTE' : 'AUSENTE';
        final nova = presente ? 'REALIZADA' : 'AUSENCIA';
        final existente = await tx.query('registro_presenca', where: 'id_reserva = ?', whereArgs: [idReserva]);

        if (existente.isEmpty) {
          await tx.insert('registro_presenca', {
            'id_reserva': idReserva,
            'status': status,
            'origem': 'TECNICO',
            'registrado_por': tecnico.id,
            'registrado_em': instanteIso(agora),
          });
        } else {
          if (existente.first['status'] == status) {
            throw RegraViolada('RN-13', 'A presença já está como $status.');
          }
          final texto = motivo?.trim() ?? '';
          if (texto.isEmpty || texto.length > 200) {
            throw const RegraViolada('RN-13', 'Informe o motivo da correção (até 200 caracteres).');
          }
          await tx.update(
              'registro_presenca',
              {
                'status': status,
                'corrigido_por': tecnico.id,
                'corrigido_em': instanteIso(agora),
                'motivo_correcao': texto,
              },
              where: 'id_reserva = ?',
              whereArgs: [idReserva]);
        }
        await _mudarSituacao(tx, idReserva, situacao, nova, tecnico.id, agora, justificativa: motivo);
        if (!presente) {
          await _liberarPorAusencia(tx, r.first, agora);
        }
      });

  /// Reservas confirmadas sem chegada até o fim da tolerância viram ausência automática.
  /// Devolve quantas foram marcadas.
  Future<int> marcarAusenciasAutomaticas() => _db.transaction((tx) async {
        final agora = _relogio();
        final p = await Parametros.ler(tx);
        final tolerancia = Duration(minutes: p.inteiro(Chave.toleranciaAusenciaMin));
        final candidatas = await tx.rawQuery('''
          SELECT r.* FROM reserva r
           WHERE r.situacao = 'CONFIRMADA' AND r.data_reserva <= ?
             AND NOT EXISTS (SELECT 1 FROM registro_presenca p WHERE p.id_reserva = r.id_reserva)''',
            [dataIso(agora)]);
        var marcadas = 0;
        for (final r in candidatas) {
          final id = r['id_reserva']! as int;
          final (inicio, _) = await horarioDaReserva(tx, id);
          if (agora.isBefore(inicio.add(tolerancia))) continue;
          await tx.insert('registro_presenca', {
            'id_reserva': id,
            'status': 'AUSENTE',
            'origem': 'AUTOMATICO',
            'registrado_em': instanteIso(agora),
          });
          await _mudarSituacao(tx, id, 'CONFIRMADA', 'AUSENCIA', null, agora);
          await _liberarPorAusencia(tx, r, agora);
          marcadas++;
        }
        return marcadas;
      });

  /// Contesta uma ausência em até N dias úteis depois da aula (ajuste 6).
  Future<int> contestar(Usuario usuario, int idPresenca, String motivo) => _db.transaction((tx) async {
        final agora = _relogio();
        final p = await Parametros.ler(tx);
        final texto = motivo.trim();
        if (texto.isEmpty) throw const RegraViolada('RN-13', 'Explique o motivo da contestação.');
        final linhas = await tx.rawQuery('''
          SELECT p.status, r.id_professor, r.data_reserva
            FROM registro_presenca p JOIN reserva r ON r.id_reserva = p.id_reserva
           WHERE p.id_presenca = ?''', [idPresenca]);
        if (linhas.isEmpty || linhas.first['id_professor'] != usuario.id) {
          throw const RegraViolada('RN-13', 'Registro não encontrado.');
        }
        if (linhas.first['status'] != 'AUSENTE') {
          throw const RegraViolada('RN-13', 'Só ausência pode ser contestada.');
        }
        final dias = p.inteiro(Chave.prazoContestacaoDiasUteis);
        final limite = somarDiasUteis(lerIso(linhas.first['data_reserva']! as String), dias)
            .add(const Duration(days: 1)); // vale o dia inteiro do último dia útil
        if (!agora.isBefore(limite)) {
          throw RegraViolada('RN-13', 'O prazo de $dias dias úteis para contestar já passou.');
        }
        final existe = await tx.query('contestacao_ausencia', where: 'id_presenca = ?', whereArgs: [idPresenca]);
        if (existe.isNotEmpty) throw const RegraViolada('RN-13', 'Esta ausência já foi contestada.');
        return tx.insert('contestacao_ausencia', {
          'id_presenca': idPresenca,
          'id_professor': usuario.id,
          'motivo': texto,
          'aberta_em': instanteIso(agora),
        });
      });

  Future<void> _mudarSituacao(
    Transaction tx,
    int idReserva,
    String anterior,
    String nova,
    int? idUsuario,
    DateTime agora, {
    String? justificativa,
  }) async {
    if (anterior == nova) return;
    await tx.update('reserva', {'situacao': nova}, where: 'id_reserva = ?', whereArgs: [idReserva]);
    await registrarHistorico(tx,
        idReserva: idReserva,
        anterior: anterior,
        nova: nova,
        idUsuario: idUsuario,
        agora: agora,
        justificativa: justificativa);
  }

  /// Libera o laboratório depois de ausência. Não chama a fila (ajuste 4).
  Future<void> _liberarPorAusencia(Transaction tx, Map<String, Object?> reserva, DateTime agora) async {
    final id = reserva['id_reserva']! as int;
    await tx.update('reserva_bloco', {'ocupa_horario': 0}, where: 'id_reserva = ?', whereArgs: [id]);
    await avisar(tx,
        idUsuario: reserva['id_professor']! as int,
        idReserva: id,
        tipo: 'AUSENCIA',
        titulo: 'Ausência registrada em ${dataBr(reserva['data_reserva']! as String)}',
        mensagem: 'O laboratório foi liberado. Se a aula aconteceu, conteste na aba Reservas.',
        agora: agora);
    await _aplicarPenalidadeSeCouber(tx, reserva['id_professor']! as int, agora);
  }

  /// RN-13: ausências repetidas no mês reduzem o limite semanal (só com PENALIDADE_ATIVA = SIM).
  Future<void> _aplicarPenalidadeSeCouber(Transaction tx, int idProfessor, DateTime agora) async {
    final p = await Parametros.ler(tx);
    if (!p.simNao(Chave.penalidadeAtiva)) return;
    final hoje = dataIso(agora);
    final vigente = await tx.query('penalidade',
        where: 'id_professor = ? AND ? BETWEEN data_inicio AND data_fim', whereArgs: [idProfessor, hoje], limit: 1);
    if (vigente.isNotEmpty) return;
    final mes = hoje.substring(0, 7);
    final r = await tx.rawQuery('''
      SELECT COUNT(*) AS n FROM registro_presenca p JOIN reserva r ON r.id_reserva = p.id_reserva
       WHERE r.id_professor = ? AND p.status = 'AUSENTE' AND substr(r.data_reserva, 1, 7) = ?''',
        [idProfessor, mes]);
    final ausencias = r.first['n']! as int;
    if (ausencias < p.inteiro(Chave.ausenciasParaPenalidade)) return;
    final fim = soData(agora).add(Duration(days: p.inteiro(Chave.penalidadeDuracaoDias)));
    await tx.insert('penalidade', {
      'id_professor': idProfessor,
      'qtd_ausencias': ausencias,
      'fator_limite': p.fator(Chave.penalidadeFatorLimite),
      'data_inicio': hoje,
      'data_fim': dataIso(fim),
      'criada_em': instanteIso(agora),
    });
    await avisar(tx,
        idUsuario: idProfessor,
        tipo: 'PENALIDADE',
        titulo: 'Limite semanal reduzido',
        mensagem: '$ausencias ausências neste mês: limite reduzido até ${dataBr(dataIso(fim))}.',
        agora: agora);
  }
}
