import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'comum_ui.dart';

/// Ícone de cada tipo de aviso.
const Map<String, IconData> _icones = {
  'CONFIRMACAO': Icons.check_circle,
  'CANCELAMENTO': Icons.event_busy,
  'CHAMADA_FILA': Icons.campaign,
  'AUSENCIA': Icons.person_off,
  'PENALIDADE': Icons.warning,
  'RETIRADA': Icons.remove_circle,
  'APROVACAO': Icons.thumb_up,
  'RECUSA': Icons.thumb_down,
};

class TelaAvisos extends StatefulWidget {
  const TelaAvisos({super.key});

  @override
  State<TelaAvisos> createState() => _TelaAvisosState();
}

class _TelaAvisosState extends State<TelaAvisos> {
  Future<List<Aviso>>? _lista;
  int? _versaoCarregada;

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final usuario = estado.usuario!;
    if (_versaoCarregada != estado.versao) {
      _versaoCarregada = estado.versao;
      _lista = estado.avisos.listar(usuario.id);
    }
    return FutureBuilder<List<Aviso>>(
      future: _lista,
      builder: (context, snap) {
        if (snap.hasError) return const Vazio('Não foi possível carregar os avisos.');
        final lista = snap.data;
        if (lista == null) return const Center(child: CircularProgressIndicator());
        if (lista.isEmpty) return const Vazio('Nenhum aviso.');
        return ListView(
          children: [
            for (final a in lista)
              ListTile(
                leading: Icon(_icones[a.tipo] ?? Icons.notifications),
                title: Text(a.titulo, style: TextStyle(fontWeight: a.lido ? FontWeight.normal : FontWeight.bold)),
                subtitle: Text('${a.mensagem}\n${instanteBr(a.criadaEm)}'),
                isThreeLine: true,
                onTap: a.lido
                    ? null
                    : () => executar(context, () async {
                          await estado.avisos.marcarLido(usuario.id, a.id);
                          estado.avisarMudanca();
                        }),
              ),
          ],
        );
      },
    );
  }
}
