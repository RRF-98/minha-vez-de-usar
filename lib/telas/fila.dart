import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum_ui.dart';

class TelaFila extends StatefulWidget {
  const TelaFila({super.key});

  @override
  State<TelaFila> createState() => _TelaFilaState();
}

class _TelaFilaState extends State<TelaFila> {
  Future<List<ItemFila>>? _lista;
  int? _versaoCarregada;

  static const _rotulos = {
    'AGUARDANDO': 'Aguardando vaga',
    'CHAMADO': 'Sua vez! Aceite antes do prazo',
    'ACEITO': 'Aceito — virou reserva',
    'EXPIRADO': 'Expirado',
    'CANCELADO': 'Você desistiu',
  };

  Future<void> _aceitar(EstadoApp estado, Usuario usuario, ItemFila f) async {
    final ok = await executar(context, () => estado.fila.aceitar(usuario, f.id), sucesso: 'Reserva criada pela fila.');
    if (ok) estado.avisarMudanca();
  }

  Future<void> _desistir(EstadoApp estado, Usuario usuario, ItemFila f) async {
    if (!await confirmar(context, 'Sair da fila?', '${f.laboratorio}, ${dataBr(f.data)} ${f.horaInicio}.')) return;
    if (!mounted) return;
    final ok = await executar(context, () => estado.fila.desistir(usuario, f.id), sucesso: 'Você saiu da fila.');
    if (ok) estado.avisarMudanca();
  }

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final usuario = estado.usuario!;
    if (_versaoCarregada != estado.versao) {
      _versaoCarregada = estado.versao;
      _lista = estado.fila.listar(usuario.id);
    }
    return FutureBuilder<List<ItemFila>>(
      future: _lista,
      builder: (context, snap) {
        if (snap.hasError) return const Vazio('Não foi possível carregar a fila.');
        final lista = snap.data;
        if (lista == null) return const Center(child: CircularProgressIndicator());
        if (lista.isEmpty) {
          return const Vazio('Você não está em nenhuma fila. Na Agenda, escolha um horário ocupado para entrar.');
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final f in lista)
              Card(
                color: f.situacao == 'CHAMADO' ? Colors.amber.shade100 : null,
                child: ListTile(
                  title: Text('${f.laboratorio} · ${dataBr(f.data)} ${f.horaInicio} · ${f.qtdBlocos} bloco(s)'),
                  subtitle: Text([
                    _rotulos[f.situacao] ?? f.situacao,
                    'Pedido em ${instanteBr(f.pedidaEm)}',
                    if (f.situacao == 'CHAMADO' && f.prazoResposta != null) 'Prazo: ${instanteBr(f.prazoResposta!)}',
                  ].join('\n')),
                  isThreeLine: f.situacao == 'CHAMADO',
                  trailing: switch (f.situacao) {
                    'CHAMADO' => Wrap(spacing: 4, children: [
                        FilledButton(onPressed: () => _aceitar(estado, usuario, f), child: const Text('Aceitar')),
                        IconButton(
                            tooltip: 'Desistir',
                            onPressed: () => _desistir(estado, usuario, f),
                            icon: const Icon(Icons.close)),
                      ]),
                    'AGUARDANDO' => IconButton(
                        tooltip: 'Desistir',
                        onPressed: () => _desistir(estado, usuario, f),
                        icon: const Icon(Icons.close)),
                    _ => null,
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
