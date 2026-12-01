import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'db/banco.dart';
import 'estado.dart';
import 'telas/inicio.dart';
import 'telas/login.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await abrirBanco();
    runApp(ChangeNotifierProvider(create: (_) => EstadoApp(db), child: const AppMinhaVez()));
  } on Object catch (e, pilha) {
    debugPrint('falha ao abrir o banco: $e\n$pilha');
    runApp(const _FalhaAoAbrir());
  }
}

class AppMinhaVez extends StatelessWidget {
  const AppMinhaVez({super.key});

  @override
  Widget build(BuildContext context) {
    final logado = context.select<EstadoApp, bool>((e) => e.usuario != null);
    return MaterialApp(
      title: 'Minha vez de usar',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      // Calendário, botões padrão e datas em português.
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: logado ? const TelaInicio() : const TelaLogin(),
    );
  }
}

class _FalhaAoAbrir extends StatelessWidget {
  const _FalhaAoAbrir();

  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: Scaffold(body: Center(child: Text('Não foi possível abrir o banco de dados do app.'))),
      );
}
