# Minha vez de usar — reserva de laboratórios

App Flutter (V1) feito a partir do Modelo Conceitual, do Modelo Lógico e do Dicionário de Dados
do grupo. Os dados ficam num **SQLite no próprio aparelho** (no navegador, SQLite em WebAssembly),
com as 19 tabelas do modelo lógico e dados de exemplo.

## Como rodar

Flutter 3.50.1 instalado em `R:\Ferramentas\flutter` (cache de pacotes em `R:\Ferramentas\pub-cache`).

```powershell
$env:PUB_CACHE = "R:\Ferramentas\pub-cache"
cd R:\Arquivos\Projetos\MinhaVezDeUsar
R:\Ferramentas\flutter\bin\flutter run -d edge        # abre no navegador Edge
R:\Ferramentas\flutter\bin\flutter test               # 28 testes das regras
```

Contas de demonstração (o botão na tela de login preenche): `ana.souza`, `carlos.lima`
(professores), `diego.alves` (técnico) e `eduarda.melo` (aluna), todas `@faculdade.edu.br`.
Não há senha: ver "Limitações".

## Organização do código

| Pasta | O que tem |
|---|---|
| `lib/db/` | `schema.dart` (as 19 tabelas), `seed.dart` (dados de exemplo), `banco.dart` (abre o SQLite) |
| `lib/models/` | classes de leitura (Usuario, Laboratorio, BlocoHorario, ReservaResumo…) |
| `lib/services/` | regras de negócio: `reservas.dart`, `fila.dart`, `presenca.dart`, `avisos.dart`, `regras.dart` (parâmetros) |
| `lib/telas/` | telas: login, agenda, minhas reservas, fila, presença (técnico), avisos |
| `lib/estado.dart` | estado do app (Provider): usuário logado e serviços |
| `test/regras_test.dart` | testes das regras com banco em memória e relógio controlado |

## Regras implementadas

| Regra | Onde |
|---|---|
| RN-01 login só com e-mail institucional de usuário ativo | `services/avisos.dart` (`entrar`) |
| RN-02 sem dois usos no mesmo bloco (também por índice único no banco) | `services/reservas.dart`, `db/schema.dart` |
| RN-05 antecedência de 24 h a 30 dias (fila dispensa a mínima — ajuste 1) | `services/reservas.dart` |
| RN-06 de 1 a 4 blocos seguidos, mesmo turno | `services/comum.dart` (`validarBlocos`) |
| RN-07 só com período letivo com reservas abertas | `services/reservas.dart` |
| RN-08 limite semanal de blocos extras (com penalidade, se ligada) | `services/comum.dart` |
| RN-09 fila: chama quem usou menos blocos; empate, quem pediu antes; prazo de 30 min antes da aula | `services/fila.dart` |
| RN-12 cancelamento; menos de 24 h = tardio | `services/reservas.dart` |
| RN-13 presença, ausência automática em 20 min, correção do técnico, contestação em 5 dias úteis, penalidade | `services/presenca.dart` |
| RN-15 laboratório bloqueado não aceita reserva | `services/reservas.dart` |
| RN-17 aluno (e coordenação, nesta versão) só consulta | `models/modelos.dart`, `telas/inicio.dart` |
| RN-18 avisos no app | `services/comum.dart` (`avisar`), `telas/avisos.dart` |

Os valores das regras vêm da tabela `parametro_regra`, como no dicionário de dados.

## Limitações desta versão

- **Login sem senha**: só para demonstração local. A versão real usa a conta institucional (SSO).
- **Telas da coordenação não feitas** (fora do escopo da V1): aprovar exceções (RN-10), bloqueios,
  editar parâmetros, decidir contestações. As tabelas existem; contestações ficam `EM_ANALISE`.
- **Grade e recorrência (RN-07, RN-11)**: tabela `recorrencia` criada, sem tela de carga.
- **Capacidade (RN-03)**: o pedido não informa o tamanho da turma, então só o laboratório fora de
  uso é recusado.
- **Aviso por e-mail**: só o canal APP. As tarefas automáticas (ausência e prazo da fila) rodam ao
  entrar e no botão Atualizar, porque não há servidor.
- **Android**: o projeto já tem a pasta `android/`, mas falta instalar o Android SDK para gerar o APK.
