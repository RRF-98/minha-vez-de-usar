import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum_ui.dart';

/// Dias para trás que a agenda deixa consultar.
const int diasConsultaPassado = 7;

/// Dias para frente que a agenda deixa consultar (acima de 30 a reserva é recusada pela RN-05).
const int diasConsultaFuturo = 60;

/// Nome de exibição de bloco_horario.turno.
const Map<String, String> _nomesTurno = {'MANHA': 'Manhã', 'TARDE': 'Tarde', 'NOITE': 'Noite'};

/// Valor do diálogo de disciplina para "sem disciplina" (null significa diálogo fechado).
const int semDisciplina = 0;

class _DadosAgenda {
  const _DadosAgenda(this.blocos, this.ocupacao, this.bloqueio);

  final List<BlocoHorario> blocos;
  final Map<int, OcupacaoBloco> ocupacao;
  final String? bloqueio;
}

class TelaAgenda extends StatefulWidget {
  const TelaAgenda({super.key});

  @override
  State<TelaAgenda> createState() => _TelaAgendaState();
}

class _TelaAgendaState extends State<TelaAgenda> {
  List<Laboratorio> _labs = [];
  List<Disciplina> _disciplinas = [];
  Laboratorio? _lab;
  DateTime _dia = soData(DateTime.now()).add(const Duration(days: 2));
  final Set<int> _selecionados = {};
  Future<_DadosAgenda>? _dados;
  (int?, String, int)? _chaveCarregada;

  @override
  void initState() {
    super.initState();
    _carregarCadastros();
  }

  Future<void> _carregarCadastros() async {
    final estado = context.read<EstadoApp>();
    final labs = await estado.reservas.laboratorios();
    final disciplinas = await estado.reservas.disciplinas();
    if (!mounted) return;
    setState(() {
      _labs = labs;
      _disciplinas = disciplinas;
      _lab = labs.firstWhere((l) => l.ativo, orElse: () => labs.first);
    });
  }

  Future<_DadosAgenda> _carregarDia(EstadoApp estado, int idLab, String data) async => _DadosAgenda(
        await estado.reservas.blocos(),
        await estado.reservas.ocupacao(idLab, data),
        await estado.reservas.bloqueioNoDia(idLab, data),
      );

  Future<void> _escolherDia() async {
    final hoje = soData(DateTime.now());
    final escolhido = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: hoje.subtract(const Duration(days: diasConsultaPassado)),
      lastDate: hoje.add(const Duration(days: diasConsultaFuturo)),
    );
    if (escolhido != null) {
      setState(() {
        _dia = escolhido;
        _selecionados.clear();
      });
    }
  }

  Future<int?> _escolherDisciplina() => showDialog<int?>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Disciplina da aula'),
          children: [
            for (final d in _disciplinas)
              SimpleDialogOption(onPressed: () => Navigator.pop(c, d.id), child: Text('${d.codigo} — ${d.nome}')),
            SimpleDialogOption(
                onPressed: () => Navigator.pop(c, semDisciplina), child: const Text('Sem disciplina')),
          ],
        ),
      );

  Future<void> _pedir(EstadoApp estado, Usuario usuario, _DadosAgenda dados) async {
    final lab = _lab;
    if (lab == null || _selecionados.isEmpty) return;
    final ids = [
      for (final b in dados.blocos)
        if (_selecionados.contains(b.id)) b.id,
    ];
    final ocupado = ids.any(dados.ocupacao.containsKey);
    final data = dataIso(_dia);
    final escolha = await _escolherDisciplina();
    if (!mounted || escolha == null) return; // diálogo fechado: não pede nada
    final idDisciplina = escolha == semDisciplina ? null : escolha;
    final ok = await executar(
      context,
      () => ocupado
          ? estado.fila.entrar(usuario: usuario, idLab: lab.id, data: data, idsBlocos: ids, idDisciplina: idDisciplina)
          : estado.reservas
              .reservar(usuario: usuario, idLab: lab.id, data: data, idsBlocos: ids, idDisciplina: idDisciplina),
      sucesso: ocupado ? 'Você entrou na fila. Avisaremos se o horário liberar.' : 'Reserva confirmada.',
    );
    if (ok) {
      setState(_selecionados.clear);
      estado.avisarMudanca();
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final usuario = estado.usuario!;
    final lab = _lab;
    if (lab == null) return const Center(child: CircularProgressIndicator());

    final data = dataIso(_dia);
    final chave = (lab.id, data, estado.versao);
    if (_chaveCarregada != chave) {
      _chaveCarregada = chave;
      _dados = _carregarDia(estado, lab.id, data);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: lab.id,
                  decoration: const InputDecoration(labelText: 'Laboratório', border: OutlineInputBorder()),
                  items: [
                    for (final l in _labs)
                      DropdownMenuItem(value: l.id, child: Text(l.ativo ? l.nome : '${l.nome} (fora de uso)')),
                  ],
                  onChanged: (id) => setState(() {
                    _lab = _labs.firstWhere((l) => l.id == id);
                    _selecionados.clear();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _escolherDia,
                icon: const Icon(Icons.event),
                label: Text(dataBr(data)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('${lab.sala ?? ''} · ${lab.capacidade} lugares', style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: FutureBuilder<_DadosAgenda>(
            future: _dados,
            builder: (context, snap) {
              if (snap.hasError) return const Vazio('Não foi possível carregar a agenda.');
              final dados = snap.data;
              if (dados == null) return const Center(child: CircularProgressIndicator());
              return Column(
                children: [
                  if (dados.bloqueio != null)
                    MaterialBanner(
                      content: Text('Laboratório bloqueado neste dia: ${dados.bloqueio}'),
                      actions: const [SizedBox.shrink()],
                    ),
                  Expanded(child: _listaDeBlocos(usuario, lab, dados)),
                  if (usuario.podeReservar && _selecionados.isNotEmpty)
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => _pedir(estado, usuario, dados),
                            child: Text(_selecionados.any(dados.ocupacao.containsKey)
                                ? 'Entrar na fila (${_selecionados.length} bloco(s))'
                                : 'Reservar ${_selecionados.length} bloco(s)'),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _listaDeBlocos(Usuario usuario, Laboratorio lab, _DadosAgenda dados) {
    String? turnoAnterior;
    final itens = <Widget>[];
    for (final b in dados.blocos) {
      if (b.turno != turnoAnterior) {
        turnoAnterior = b.turno;
        itens.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(_nomesTurno[b.turno] ?? b.turno, style: Theme.of(context).textTheme.labelLarge),
        ));
      }
      final ocupacao = dados.ocupacao[b.id];
      final meu = ocupacao?.idProfessor == usuario.id;
      final podeEscolher = usuario.podeReservar && lab.ativo && !meu;
      itens.add(CheckboxListTile(
        value: _selecionados.contains(b.id),
        onChanged: podeEscolher
            ? (v) => setState(() => v == true ? _selecionados.add(b.id) : _selecionados.remove(b.id))
            : null,
        title: Text(b.rotulo),
        subtitle: Text(ocupacao == null
            ? 'Livre'
            : meu
                ? 'Sua reserva'
                : 'Ocupado — ${ocupacao.professor}'),
        secondary: Icon(
          ocupacao == null ? Icons.check_circle_outline : Icons.block,
          color: ocupacao == null ? Colors.green : (meu ? Colors.blue : Colors.red),
        ),
      ));
    }
    return ListView(children: itens);
  }
}
