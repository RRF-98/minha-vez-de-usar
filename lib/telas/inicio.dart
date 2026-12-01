import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado.dart';
import '../models/modelos.dart';
import 'agenda.dart';
import 'avisos.dart';
import 'fila.dart';
import 'minhas_reservas.dart';
import 'tecnico.dart';

/// Aba da navegação inferior.
typedef _Aba = ({IconData icone, String rotulo, Widget tela});

/// Abas de cada perfil. Aluno e coordenação só consultam nesta versão (RN-17).
List<_Aba> _abasDo(Perfil perfil) => [
      (icone: Icons.calendar_month, rotulo: 'Agenda', tela: const TelaAgenda()),
      if (perfil == Perfil.professor) ...[
        (icone: Icons.event_available, rotulo: 'Reservas', tela: const TelaMinhasReservas()),
        (icone: Icons.hourglass_top, rotulo: 'Fila', tela: const TelaFila()),
      ],
      if (perfil == Perfil.tecnico) (icone: Icons.fact_check, rotulo: 'Presença', tela: const TelaTecnico()),
      (icone: Icons.notifications, rotulo: 'Avisos', tela: const TelaAvisos()),
    ];

class TelaInicio extends StatefulWidget {
  const TelaInicio({super.key});

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  int _aba = 0;

  @override
  Widget build(BuildContext context) {
    final estado = context.watch<EstadoApp>();
    final usuario = estado.usuario!;
    final abas = _abasDo(usuario.perfil);
    final atual = _aba < abas.length ? _aba : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(abas[atual].rotulo),
        actions: [
          Center(child: Text(usuario.nome.split(' ').first)),
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: estado.atualizarPendencias,
          ),
          IconButton(tooltip: 'Sair', icon: const Icon(Icons.logout), onPressed: estado.sair),
        ],
      ),
      body: abas[atual].tela,
      bottomNavigationBar: NavigationBar(
        selectedIndex: atual,
        onDestinationSelected: (i) => setState(() => _aba = i),
        destinations: [
          for (final a in abas) NavigationDestination(icon: Icon(a.icone), label: a.rotulo),
        ],
      ),
    );
  }
}
