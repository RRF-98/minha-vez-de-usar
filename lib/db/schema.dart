/// Esquema SQLite das 19 tabelas do Modelo Lógico "Minha vez de usar".
///
/// Tradução de tipos PostgreSQL -> SQLite:
/// - INTEGER / SMALLINT / BIGINT -> INTEGER
/// - VARCHAR / TEXT              -> TEXT (tamanho conferido por CHECK)
/// - BOOLEAN                     -> INTEGER 0/1
/// - DATE / TIME / TIMESTAMP     -> TEXT ISO-8601 (AAAA-MM-DD, HH:MM, AAAA-MM-DDTHH:MM:SS)
/// - NUMERIC(3,2)                -> REAL
library;

const int versaoEsquema = 1;

const List<String> comandosEsquema = [
  '''
  CREATE TABLE unidade (
    id_unidade INTEGER PRIMARY KEY AUTOINCREMENT,
    nome       TEXT NOT NULL UNIQUE CHECK (length(nome) <= 100),
    endereco   TEXT CHECK (endereco IS NULL OR length(endereco) <= 200),
    ativo      INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0, 1))
  )''',
  '''
  CREATE TABLE laboratorio (
    id_laboratorio INTEGER PRIMARY KEY AUTOINCREMENT,
    id_unidade     INTEGER NOT NULL REFERENCES unidade(id_unidade),
    nome           TEXT NOT NULL CHECK (length(nome) <= 60),
    sala           TEXT CHECK (sala IS NULL OR length(sala) <= 20),
    capacidade     INTEGER NOT NULL CHECK (capacidade > 0),
    situacao       TEXT NOT NULL DEFAULT 'ATIVO'
                   CHECK (situacao IN ('ATIVO', 'INATIVO', 'MANUTENCAO')),
    observacao     TEXT,
    UNIQUE (id_unidade, nome)
  )''',
  '''
  CREATE TABLE recurso (
    id_recurso INTEGER PRIMARY KEY AUTOINCREMENT,
    nome       TEXT NOT NULL UNIQUE CHECK (length(nome) <= 60),
    descricao  TEXT CHECK (descricao IS NULL OR length(descricao) <= 200)
  )''',
  '''
  CREATE TABLE laboratorio_recurso (
    id_laboratorio INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    id_recurso     INTEGER NOT NULL REFERENCES recurso(id_recurso),
    quantidade     INTEGER NOT NULL DEFAULT 1 CHECK (quantidade > 0),
    PRIMARY KEY (id_laboratorio, id_recurso)
  )''',
  '''
  CREATE TABLE usuario (
    id_usuario          INTEGER PRIMARY KEY AUTOINCREMENT,
    nome                TEXT NOT NULL CHECK (length(nome) <= 120),
    email_institucional TEXT NOT NULL UNIQUE CHECK (length(email_institucional) <= 150),
    matricula           TEXT UNIQUE CHECK (matricula IS NULL OR length(matricula) <= 20),
    perfil              TEXT NOT NULL DEFAULT 'PROFESSOR'
                        CHECK (perfil IN ('PROFESSOR', 'COORDENACAO', 'TECNICO', 'ALUNO')),
    ativo               INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0, 1)),
    criado_em           TEXT NOT NULL
  )''',
  '''
  CREATE TABLE disciplina (
    id_disciplina INTEGER PRIMARY KEY AUTOINCREMENT,
    codigo        TEXT NOT NULL UNIQUE CHECK (length(codigo) <= 15),
    nome          TEXT NOT NULL CHECK (length(nome) <= 100),
    curso         TEXT CHECK (curso IS NULL OR length(curso) <= 100),
    ativa         INTEGER NOT NULL DEFAULT 1 CHECK (ativa IN (0, 1))
  )''',
  '''
  CREATE TABLE periodo_letivo (
    id_periodo       INTEGER PRIMARY KEY AUTOINCREMENT,
    descricao        TEXT NOT NULL UNIQUE CHECK (length(descricao) <= 10),
    data_inicio      TEXT NOT NULL,
    data_fim         TEXT NOT NULL,
    reservas_abertas INTEGER NOT NULL DEFAULT 0 CHECK (reservas_abertas IN (0, 1)),
    CHECK (data_fim > data_inicio)
  )''',
  '''
  CREATE TABLE bloco_horario (
    id_bloco    INTEGER PRIMARY KEY AUTOINCREMENT,
    turno       TEXT NOT NULL CHECK (turno IN ('MANHA', 'TARDE', 'NOITE')),
    ordem       INTEGER NOT NULL UNIQUE,
    hora_inicio TEXT NOT NULL,
    hora_fim    TEXT NOT NULL,
    ativo       INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0, 1)),
    CHECK (hora_fim > hora_inicio)
  )''',
  '''
  CREATE TABLE parametro_regra (
    chave          TEXT PRIMARY KEY CHECK (length(chave) <= 40),
    valor          TEXT NOT NULL CHECK (length(valor) <= 50),
    unidade_medida TEXT NOT NULL CHECK (length(unidade_medida) <= 15),
    descricao      TEXT NOT NULL CHECK (length(descricao) <= 200),
    regra_ref      TEXT CHECK (regra_ref IS NULL OR length(regra_ref) <= 10),
    atualizado_em  TEXT NOT NULL,
    atualizado_por INTEGER REFERENCES usuario(id_usuario)
  )''',
  '''
  CREATE TABLE recorrencia (
    id_recorrencia  INTEGER PRIMARY KEY AUTOINCREMENT,
    id_periodo      INTEGER NOT NULL REFERENCES periodo_letivo(id_periodo),
    id_laboratorio  INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    id_professor    INTEGER NOT NULL REFERENCES usuario(id_usuario),
    id_disciplina   INTEGER REFERENCES disciplina(id_disciplina),
    origem          TEXT NOT NULL DEFAULT 'PEDIDO' CHECK (origem IN ('GRADE', 'PEDIDO')),
    dia_semana      INTEGER NOT NULL CHECK (dia_semana BETWEEN 1 AND 7),
    id_bloco_inicio INTEGER NOT NULL REFERENCES bloco_horario(id_bloco),
    qtd_blocos      INTEGER NOT NULL DEFAULT 1 CHECK (qtd_blocos BETWEEN 1 AND 4),
    data_inicio     TEXT NOT NULL,
    data_fim        TEXT NOT NULL,
    situacao        TEXT NOT NULL DEFAULT 'AGUARDANDO_APROVACAO'
                    CHECK (situacao IN ('AGUARDANDO_APROVACAO', 'APROVADA', 'RECUSADA', 'ENCERRADA')),
    id_avaliador    INTEGER REFERENCES usuario(id_usuario),
    avaliada_em     TEXT,
    solicitada_em   TEXT NOT NULL,
    CHECK (data_fim >= data_inicio)
  )''',
  '''
  CREATE TABLE reserva (
    id_reserva     INTEGER PRIMARY KEY AUTOINCREMENT,
    id_laboratorio INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    id_professor   INTEGER NOT NULL REFERENCES usuario(id_usuario),
    id_disciplina  INTEGER REFERENCES disciplina(id_disciplina),
    id_recorrencia INTEGER REFERENCES recorrencia(id_recorrencia),
    data_reserva   TEXT NOT NULL,
    tipo           TEXT NOT NULL DEFAULT 'EXTRA' CHECK (tipo IN ('GRADE', 'EXTRA', 'RECORRENTE')),
    via_fila       INTEGER NOT NULL DEFAULT 0 CHECK (via_fila IN (0, 1)),
    situacao       TEXT NOT NULL DEFAULT 'CONFIRMADA'
                   CHECK (situacao IN ('AGUARDANDO_APROVACAO', 'CONFIRMADA', 'RECUSADA', 'CANCELADA',
                                       'CANCELADA_TARDIA', 'RETIRADA', 'REALIZADA', 'AUSENCIA')),
    motivo_excecao TEXT,
    id_avaliador   INTEGER REFERENCES usuario(id_usuario),
    avaliada_em    TEXT,
    criada_em      TEXT NOT NULL,
    cancelada_em   TEXT
  )''',
  '''
  CREATE TABLE reserva_bloco (
    id_reserva     INTEGER NOT NULL REFERENCES reserva(id_reserva),
    id_bloco       INTEGER NOT NULL REFERENCES bloco_horario(id_bloco),
    id_laboratorio INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    data_reserva   TEXT NOT NULL,
    ocupa_horario  INTEGER NOT NULL DEFAULT 1 CHECK (ocupa_horario IN (0, 1)),
    PRIMARY KEY (id_reserva, id_bloco)
  )''',
  // RN-02: um laboratório não pode ter dois usos no mesmo bloco da mesma data.
  // O índice parcial garante isso no próprio banco, mesmo que o app tenha um defeito.
  '''
  CREATE UNIQUE INDEX ux_reserva_bloco_ocupado
    ON reserva_bloco (id_laboratorio, data_reserva, id_bloco)
    WHERE ocupa_horario = 1''',
  '''
  CREATE TABLE historico_reserva (
    id_historico      INTEGER PRIMARY KEY AUTOINCREMENT,
    id_reserva        INTEGER NOT NULL REFERENCES reserva(id_reserva),
    situacao_anterior TEXT,
    situacao_nova     TEXT NOT NULL,
    id_usuario        INTEGER REFERENCES usuario(id_usuario),
    justificativa     TEXT,
    registrado_em     TEXT NOT NULL,
    CHECK (situacao_nova <> 'RETIRADA' OR justificativa IS NOT NULL)
  )''',
  '''
  CREATE TABLE registro_presenca (
    id_presenca     INTEGER PRIMARY KEY AUTOINCREMENT,
    id_reserva      INTEGER NOT NULL UNIQUE REFERENCES reserva(id_reserva),
    status          TEXT NOT NULL CHECK (status IN ('PRESENTE', 'AUSENTE')),
    origem          TEXT NOT NULL CHECK (origem IN ('PROFESSOR', 'TECNICO', 'AUTOMATICO')),
    registrado_por  INTEGER REFERENCES usuario(id_usuario),
    registrado_em   TEXT NOT NULL,
    corrigido_por   INTEGER REFERENCES usuario(id_usuario),
    corrigido_em    TEXT,
    motivo_correcao TEXT CHECK (motivo_correcao IS NULL OR length(motivo_correcao) <= 200),
    CHECK (corrigido_por IS NULL OR motivo_correcao IS NOT NULL)
  )''',
  '''
  CREATE TABLE contestacao_ausencia (
    id_contestacao INTEGER PRIMARY KEY AUTOINCREMENT,
    id_presenca    INTEGER NOT NULL REFERENCES registro_presenca(id_presenca),
    id_professor   INTEGER NOT NULL REFERENCES usuario(id_usuario),
    motivo         TEXT NOT NULL,
    aberta_em      TEXT NOT NULL,
    situacao       TEXT NOT NULL DEFAULT 'EM_ANALISE'
                   CHECK (situacao IN ('EM_ANALISE', 'ACEITA', 'NEGADA')),
    id_avaliador   INTEGER REFERENCES usuario(id_usuario),
    decidida_em    TEXT,
    resposta       TEXT
  )''',
  '''
  CREATE TABLE fila_espera (
    id_fila           INTEGER PRIMARY KEY AUTOINCREMENT,
    id_laboratorio    INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    id_professor      INTEGER NOT NULL REFERENCES usuario(id_usuario),
    id_disciplina     INTEGER REFERENCES disciplina(id_disciplina),
    data_desejada     TEXT NOT NULL,
    id_bloco_inicio   INTEGER NOT NULL REFERENCES bloco_horario(id_bloco),
    qtd_blocos        INTEGER NOT NULL DEFAULT 1 CHECK (qtd_blocos BETWEEN 1 AND 4),
    pedida_em         TEXT NOT NULL,
    situacao          TEXT NOT NULL DEFAULT 'AGUARDANDO'
                      CHECK (situacao IN ('AGUARDANDO', 'CHAMADO', 'ACEITO', 'EXPIRADO', 'CANCELADO')),
    chamado_em        TEXT,
    prazo_resposta    TEXT,
    id_reserva_gerada INTEGER UNIQUE REFERENCES reserva(id_reserva)
  )''',
  '''
  CREATE TABLE bloqueio (
    id_bloqueio    INTEGER PRIMARY KEY AUTOINCREMENT,
    id_laboratorio INTEGER NOT NULL REFERENCES laboratorio(id_laboratorio),
    inicio         TEXT NOT NULL,
    fim            TEXT NOT NULL,
    motivo         TEXT NOT NULL CHECK (length(motivo) <= 200),
    id_criador     INTEGER NOT NULL REFERENCES usuario(id_usuario),
    criado_em      TEXT NOT NULL,
    CHECK (fim > inicio)
  )''',
  '''
  CREATE TABLE penalidade (
    id_penalidade INTEGER PRIMARY KEY AUTOINCREMENT,
    id_professor  INTEGER NOT NULL REFERENCES usuario(id_usuario),
    qtd_ausencias INTEGER NOT NULL CHECK (qtd_ausencias >= 2),
    fator_limite  REAL NOT NULL DEFAULT 0.5 CHECK (fator_limite BETWEEN 0 AND 1),
    data_inicio   TEXT NOT NULL,
    data_fim      TEXT NOT NULL,
    criada_em     TEXT NOT NULL
  )''',
  '''
  CREATE TABLE notificacao (
    id_notificacao INTEGER PRIMARY KEY AUTOINCREMENT,
    id_usuario     INTEGER NOT NULL REFERENCES usuario(id_usuario),
    id_reserva     INTEGER REFERENCES reserva(id_reserva),
    canal          TEXT NOT NULL CHECK (canal IN ('EMAIL', 'APP')),
    tipo           TEXT NOT NULL
                   CHECK (tipo IN ('CONFIRMACAO', 'APROVACAO', 'RECUSA', 'CANCELAMENTO', 'RETIRADA',
                                   'CHAMADA_FILA', 'AUSENCIA', 'PENALIDADE')),
    titulo         TEXT NOT NULL CHECK (length(titulo) <= 120),
    mensagem       TEXT NOT NULL,
    situacao_envio TEXT NOT NULL DEFAULT 'PENDENTE'
                   CHECK (situacao_envio IN ('PENDENTE', 'ENVIADA', 'FALHA')),
    criada_em      TEXT NOT NULL,
    enviada_em     TEXT,
    lida_em        TEXT
  )''',
  'CREATE INDEX ix_reserva_professor ON reserva (id_professor, data_reserva)',
  'CREATE INDEX ix_fila_slot ON fila_espera (id_laboratorio, data_desejada, situacao)',
  'CREATE INDEX ix_notificacao_usuario ON notificacao (id_usuario, criada_em)',
];
