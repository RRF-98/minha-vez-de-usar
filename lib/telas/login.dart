import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../db/seed.dart';
import '../estado.dart';
import 'comum_ui.dart';

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _email = TextEditingController();
  bool _entrando = false;

  /// Contas do banco de exemplo, para a demonstração.
  static const _contasExemplo = [
    ('Professora', 'ana.souza'),
    ('Professor', 'carlos.lima'),
    ('Técnico', 'diego.alves'),
    ('Aluna', 'eduarda.melo'),
  ];

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    setState(() => _entrando = true);
    final estado = context.read<EstadoApp>();
    await executar(context, () => estado.entrarCom(_email.text));
    if (mounted) setState(() => _entrando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.computer, size: 64),
                const SizedBox(height: 8),
                Text('Minha vez de usar',
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                const Text('Reserva de laboratórios', textAlign: TextAlign.center),
                const SizedBox(height: 32),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'E-mail institucional',
                    hintText: 'nome@$dominioInstitucional',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _entrar(),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _entrando ? null : _entrar,
                  child: Text(_entrando ? 'Entrando…' : 'Entrar'),
                ),
                const SizedBox(height: 32),
                const Text('Contas de demonstração:', textAlign: TextAlign.center),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    for (final (rotulo, conta) in _contasExemplo)
                      ActionChip(
                        label: Text(rotulo),
                        onPressed: () => _email.text = '$conta@$dominioInstitucional',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
