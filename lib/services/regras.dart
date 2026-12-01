/// Parâmetros editáveis das regras (tabela parametro_regra) e o erro de regra violada.
library;

import 'package:sqflite/sqflite.dart';

/// Pedido que fere uma regra de negócio. [regra] é o código RN-NN de origem.
class RegraViolada implements Exception {
  const RegraViolada(this.regra, this.mensagem);

  final String regra;
  final String mensagem;

  @override
  String toString() => '$mensagem ($regra)';
}

/// Chaves de parametro_regra usadas pelo app.
abstract final class Chave {
  static const antecedenciaMaxDias = 'ANTECEDENCIA_MAX_DIAS';
  static const antecedenciaMinHoras = 'ANTECEDENCIA_MIN_HORAS';
  static const maxBlocosSeguidos = 'MAX_BLOCOS_SEGUIDOS';
  static const limiteExtraSemana = 'LIMITE_EXTRA_SEMANA';
  static const prazoCancelamentoHoras = 'PRAZO_CANCELAMENTO_HORAS';
  static const toleranciaAusenciaMin = 'TOLERANCIA_AUSENCIA_MIN';
  static const prazoRespostaFilaMin = 'PRAZO_RESPOSTA_FILA_MIN';
  static const ausenciasParaPenalidade = 'AUSENCIAS_PARA_PENALIDADE';
  static const penalidadeFatorLimite = 'PENALIDADE_FATOR_LIMITE';
  static const penalidadeDuracaoDias = 'PENALIDADE_DURACAO_DIAS';
  static const penalidadeAtiva = 'PENALIDADE_ATIVA';
  static const prazoContestacaoDiasUteis = 'PRAZO_CONTESTACAO_DIAS_UTEIS';
}

/// Valores vigentes, lidos do banco a cada operação (a coordenação pode mudá-los).
class Parametros {
  const Parametros._(this._valores);

  final Map<String, String> _valores;

  static Future<Parametros> ler(DatabaseExecutor db) async {
    final linhas = await db.query('parametro_regra', columns: ['chave', 'valor']);
    return Parametros._({for (final l in linhas) l['chave']! as String: l['valor']! as String});
  }

  String _texto(String chave) {
    final v = _valores[chave];
    if (v == null) throw StateError('parâmetro $chave não cadastrado');
    return v;
  }

  int inteiro(String chave) {
    final v = int.tryParse(_texto(chave));
    if (v == null || v < 0) throw StateError('parâmetro $chave não é inteiro >= 0');
    return v;
  }

  double fator(String chave) {
    final v = double.tryParse(_texto(chave));
    if (v == null || v < 0 || v > 1) throw StateError('parâmetro $chave fora de 0 a 1');
    return v;
  }

  bool simNao(String chave) => switch (_texto(chave).toUpperCase()) {
        'SIM' => true,
        'NAO' || 'NÃO' => false,
        _ => throw StateError('parâmetro $chave não é SIM/NAO'),
      };
}
