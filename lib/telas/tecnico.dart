import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum_ui.dart';

/// Situações de reserva que aparecem na conferência de presença do dia.
const Set<String> _situacoesDoDia = {'CONFIRMADA', 'REALIZADA', 'AUSENCIA'};

/// Conferência de presença do dia, para o técnico (RN-13).
class TelaTecnico extends StatefulWidget {
  const TelaTecnico({super.key});

  @override
  State<TelaTecnico> createState() => _TelaTecnicoState();
}

class _TelaTecnicoState extends State<TelaTecnico> {
  Future<List<ReservaResumo>>? _lista;
  int? _versaoCarregada;

  Future<void> _registrar(EstadoApp estado, Usuario tecnico, ReservaResumo r, bool presente) async {
    String? motivo;
    final status = presente ? 'PRESENTE' : 'AUSENTE';
    if (r.presenca != null && r.presenca != status) {
      motivo = await pedirTexto(context, 'Corrigir para $status');
      if (motivo == null || !mounted) return;
    }
    final ok = await executar(
      context,
      () => estado.presenca.registrarPeloTecnico(tecnico, r.id, presente: presente, motivo: motivo),
      sucesso: 'Presença registrada.',
    );
    if (ok) estado.avisarMudanca();
  }

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final tecnico = estado.usuario!;
    if (_versaoCarregada != estado.versao) {
      _versaoCarregada = estado.versao;
      _lista = estado.reservas.listar(data: dataIso(DateTime.now()));
    }
    return FutureBuilder<List<ReservaResumo>>(
      future: _lista,
      builder: (context, snap) {
        if (snap.hasError) return const Vazio('Não foi possível carregar as reservas de hoje.');
        final todas = snap.data;
        if (todas == null) return const Center(child: CircularProgressIndicator());
        final lista = [
          for (final r in todas)
            if (_situacoesDoDia.contains(r.situacao)) r,
        ]..sort((a, b) => a.horaInicio.compareTo(b.horaInicio));
        if (lista.isEmpty) return const Vazio('Nenhuma reserva para hoje.');
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final r in lista)
              Card(
                child: ListTile(
                  title: Text('${r.horaInicio}–${r.horaFim} · ${r.laboratorio}'),
                  subtitle: Text('${r.professor}\nPresença: ${r.presenca ?? 'não registrada'}'),
                  isThreeLine: true,
                  trailing: Wrap(spacing: 4, children: [
                    IconButton(
                      tooltip: 'Presente',
                      color: Colors.green,
                      onPressed: () => _registrar(estado, tecnico, r, true),
                      icon: const Icon(Icons.check_circle),
                    ),
                    IconButton(
                      tooltip: 'Ausente',
                      color: Colors.red,
                      onPressed: () => _registrar(estado, tecnico, r, false),
                      icon: const Icon(Icons.cancel),
                    ),
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }
}
