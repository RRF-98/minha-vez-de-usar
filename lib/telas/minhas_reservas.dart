import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum_ui.dart';

class TelaMinhasReservas extends StatefulWidget {
  const TelaMinhasReservas({super.key});

  @override
  State<TelaMinhasReservas> createState() => _TelaMinhasReservasState();
}

class _TelaMinhasReservasState extends State<TelaMinhasReservas> {
  Future<List<ReservaResumo>>? _lista;
  int? _versaoCarregada;

  Future<void> _cancelar(EstadoApp estado, Usuario usuario, ReservaResumo r) async {
    final sim = await confirmar(context, 'Cancelar reserva?',
        '${r.laboratorio}, ${dataBr(r.data)} ${r.horaInicio}. Com menos de 24 h vira cancelamento tardio.');
    if (!sim || !mounted) return;
    final mensageiro = ScaffoldMessenger.of(context);
    final ok = await executar(context, () async {
      final situacao = await estado.reservas.cancelar(usuario, r.id);
      mensageiro.showSnackBar(SnackBar(
          content: Text(situacao == 'CANCELADA_TARDIA' ? 'Cancelamento tardio registrado.' : 'Reserva cancelada.')));
    });
    if (ok) estado.avisarMudanca();
  }

  Future<void> _confirmarPresenca(EstadoApp estado, Usuario usuario, ReservaResumo r) async {
    final ok = await executar(context, () => estado.presenca.confirmar(usuario, r.id), sucesso: 'Presença confirmada.');
    if (ok) estado.avisarMudanca();
  }

  Future<void> _contestar(EstadoApp estado, Usuario usuario, ReservaResumo r) async {
    final idPresenca = r.idPresenca;
    if (idPresenca == null) return;
    final motivo = await pedirTexto(context, 'Contestar ausência', rotulo: 'O que aconteceu?', maximo: 500);
    if (motivo == null || !mounted) return;
    final ok = await executar(context, () => estado.presenca.contestar(usuario, idPresenca, motivo),
        sucesso: 'Contestação enviada para a coordenação.');
    if (ok) estado.avisarMudanca();
  }

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final usuario = estado.usuario!;
    if (_versaoCarregada != estado.versao) {
      _versaoCarregada = estado.versao;
      _lista = estado.reservas.listar(idProfessor: usuario.id);
    }
    final hoje = dataIso(DateTime.now());

    return FutureBuilder<List<ReservaResumo>>(
      future: _lista,
      builder: (context, snap) {
        if (snap.hasError) return const Vazio('Não foi possível carregar as reservas.');
        final lista = snap.data;
        if (lista == null) return const Center(child: CircularProgressIndicator());
        if (lista.isEmpty) return const Vazio('Você ainda não tem reservas. Reserve pela aba Agenda.');
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: lista.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = lista[i];
            final confirmada = r.situacao == 'CONFIRMADA';
            final podeContestar = r.presenca == 'AUSENTE' && r.contestacao == null;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(r.laboratorio, style: Theme.of(context).textTheme.titleMedium)),
                        EtiquetaSituacao(r.situacao),
                      ],
                    ),
                    Text('${dataBr(r.data)} · ${r.horaInicio}–${r.horaFim} · ${r.qtdBlocos} bloco(s)'
                        '${r.viaFila ? ' · via fila' : ''}'),
                    if (r.disciplina != null) Text(r.disciplina!, style: Theme.of(context).textTheme.bodySmall),
                    if (r.contestacao != null) Text('Contestação: ${r.contestacao}'),
                    if (confirmada || podeContestar)
                      Wrap(
                        spacing: 8,
                        children: [
                          if (confirmada && r.data == hoje)
                            FilledButton.tonal(
                              onPressed: () => _confirmarPresenca(estado, usuario, r),
                              child: const Text('Cheguei'),
                            ),
                          if (confirmada)
                            TextButton(
                              onPressed: () => _cancelar(estado, usuario, r),
                              child: const Text('Cancelar'),
                            ),
                          if (podeContestar)
                            TextButton(
                              onPressed: () => _contestar(estado, usuario, r),
                              child: const Text('Contestar ausência'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
