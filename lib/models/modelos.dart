/// Classes de leitura das tabelas que as telas usam.
library;

enum Perfil { professor, coordenacao, tecnico, aluno }

Perfil perfilDe(String texto) => switch (texto) {
      'PROFESSOR' => Perfil.professor,
      'COORDENACAO' => Perfil.coordenacao,
      'TECNICO' => Perfil.tecnico,
      'ALUNO' => Perfil.aluno,
      _ => throw FormatException('perfil desconhecido', texto),
    };

class Usuario {
  const Usuario({
    required this.id,
    required this.nome,
    required this.email,
    required this.perfil,
    required this.ativo,
  });

  factory Usuario.deLinha(Map<String, Object?> l) => Usuario(
        id: l['id_usuario']! as int,
        nome: l['nome']! as String,
        email: l['email_institucional']! as String,
        perfil: perfilDe(l['perfil']! as String),
        ativo: l['ativo'] == 1,
      );

  final int id;
  final String nome;
  final String email;
  final Perfil perfil;
  final bool ativo;

  /// RN-17: aluno só consulta.
  bool get podeReservar => perfil == Perfil.professor;
}

class Laboratorio {
  const Laboratorio({
    required this.id,
    required this.nome,
    required this.sala,
    required this.capacidade,
    required this.situacao,
  });

  factory Laboratorio.deLinha(Map<String, Object?> l) => Laboratorio(
        id: l['id_laboratorio']! as int,
        nome: l['nome']! as String,
        sala: l['sala'] as String?,
        capacidade: l['capacidade']! as int,
        situacao: l['situacao']! as String,
      );

  final int id;
  final String nome;
  final String? sala;
  final int capacidade;
  final String situacao;

  bool get ativo => situacao == 'ATIVO';
}

class BlocoHorario {
  const BlocoHorario({
    required this.id,
    required this.turno,
    required this.ordem,
    required this.horaInicio,
    required this.horaFim,
  });

  factory BlocoHorario.deLinha(Map<String, Object?> l) => BlocoHorario(
        id: l['id_bloco']! as int,
        turno: l['turno']! as String,
        ordem: l['ordem']! as int,
        horaInicio: l['hora_inicio']! as String,
        horaFim: l['hora_fim']! as String,
      );

  final int id;
  final String turno;
  final int ordem;
  final String horaInicio;
  final String horaFim;

  String get rotulo => '$horaInicio–$horaFim';
}

class Disciplina {
  const Disciplina({required this.id, required this.codigo, required this.nome});

  factory Disciplina.deLinha(Map<String, Object?> l) => Disciplina(
        id: l['id_disciplina']! as int,
        codigo: l['codigo']! as String,
        nome: l['nome']! as String,
      );

  final int id;
  final String codigo;
  final String nome;
}

/// Ocupação de um bloco na agenda de um laboratório numa data.
class OcupacaoBloco {
  const OcupacaoBloco({required this.idReserva, required this.idProfessor, required this.professor});

  final int idReserva;
  final int idProfessor;
  final String professor;
}

/// Reserva com os dados que as listas mostram.
class ReservaResumo {
  const ReservaResumo({
    required this.id,
    required this.laboratorio,
    required this.professor,
    required this.idProfessor,
    required this.data,
    required this.situacao,
    required this.tipo,
    required this.viaFila,
    required this.horaInicio,
    required this.horaFim,
    required this.qtdBlocos,
    this.disciplina,
    this.presenca,
    this.idPresenca,
    this.contestacao,
  });

  factory ReservaResumo.deLinha(Map<String, Object?> l) => ReservaResumo(
        id: l['id_reserva']! as int,
        laboratorio: l['laboratorio']! as String,
        professor: l['professor']! as String,
        idProfessor: l['id_professor']! as int,
        data: l['data_reserva']! as String,
        situacao: l['situacao']! as String,
        tipo: l['tipo']! as String,
        viaFila: l['via_fila'] == 1,
        horaInicio: l['hora_inicio']! as String,
        horaFim: l['hora_fim']! as String,
        qtdBlocos: l['qtd_blocos']! as int,
        disciplina: l['disciplina'] as String?,
        presenca: l['presenca'] as String?,
        idPresenca: l['id_presenca'] as int?,
        contestacao: l['contestacao'] as String?,
      );

  final int id;
  final String laboratorio;
  final String professor;
  final int idProfessor;
  final String data;
  final String situacao;
  final String tipo;
  final bool viaFila;
  final String horaInicio;
  final String horaFim;
  final int qtdBlocos;
  final String? disciplina;
  final String? presenca;
  final int? idPresenca;
  final String? contestacao;
}

class ItemFila {
  const ItemFila({
    required this.id,
    required this.laboratorio,
    required this.data,
    required this.horaInicio,
    required this.qtdBlocos,
    required this.situacao,
    required this.pedidaEm,
    this.prazoResposta,
  });

  factory ItemFila.deLinha(Map<String, Object?> l) => ItemFila(
        id: l['id_fila']! as int,
        laboratorio: l['laboratorio']! as String,
        data: l['data_desejada']! as String,
        horaInicio: l['hora_inicio']! as String,
        qtdBlocos: l['qtd_blocos']! as int,
        situacao: l['situacao']! as String,
        pedidaEm: l['pedida_em']! as String,
        prazoResposta: l['prazo_resposta'] as String?,
      );

  final int id;
  final String laboratorio;
  final String data;
  final String horaInicio;
  final int qtdBlocos;
  final String situacao;
  final String pedidaEm;
  final String? prazoResposta;
}

class Aviso {
  const Aviso({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.mensagem,
    required this.criadaEm,
    this.lidaEm,
  });

  factory Aviso.deLinha(Map<String, Object?> l) => Aviso(
        id: l['id_notificacao']! as int,
        tipo: l['tipo']! as String,
        titulo: l['titulo']! as String,
        mensagem: l['mensagem']! as String,
        criadaEm: l['criada_em']! as String,
        lidaEm: l['lida_em'] as String?,
      );

  final int id;
  final String tipo;
  final String titulo;
  final String mensagem;
  final String criadaEm;
  final String? lidaEm;

  bool get lido => lidaEm != null;
}
