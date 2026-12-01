/// Peças de interface usadas por várias telas.
library;

import 'package:material_ui/material_ui.dart';

import '../services/regras.dart';

/// Executa [acao]; mostra [sucesso] ou o motivo da regra violada. Erro inesperado aparece
/// com mensagem genérica (o detalhe vai só para o console de depuração).
Future<bool> executar(BuildContext context, Future<void> Function() acao, {String? sucesso}) async {
  final mensageiro = ScaffoldMessenger.of(context);
  try {
    await acao();
    if (sucesso != null) mensageiro.showSnackBar(SnackBar(content: Text(sucesso)));
    return true;
  } on RegraViolada catch (e) {
    mensageiro.showSnackBar(SnackBar(content: Text(e.mensagem), backgroundColor: Colors.orange.shade800));
  } on Object catch (e, pilha) {
    debugPrint('erro inesperado: $e\n$pilha');
    mensageiro.showSnackBar(const SnackBar(content: Text('Não foi possível concluir. Tente de novo.')));
  }
  return false;
}

/// Pergunta sim/não.
Future<bool> confirmar(BuildContext context, String titulo, String texto) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirmar')),
      ],
    ),
  );
  return r ?? false;
}

/// Pede um texto (motivo). Devolve null se cancelado.
Future<String?> pedirTexto(BuildContext context, String titulo, {String rotulo = 'Motivo', int maximo = 200}) {
  final controle = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        controller: controle,
        autofocus: true,
        maxLength: maximo,
        maxLines: 3,
        decoration: InputDecoration(labelText: rotulo),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Voltar')),
        FilledButton(onPressed: () => Navigator.pop(c, controle.text), child: const Text('Enviar')),
      ],
    ),
  ).whenComplete(controle.dispose);
}

/// Cor e rótulo de cada situação de reserva.
(Color, String) aparenciaSituacao(String situacao) => switch (situacao) {
      'CONFIRMADA' => (Colors.blue, 'Confirmada'),
      'REALIZADA' => (Colors.green, 'Realizada'),
      'AUSENCIA' => (Colors.red, 'Ausência'),
      'CANCELADA' => (Colors.grey, 'Cancelada'),
      'CANCELADA_TARDIA' => (Colors.brown, 'Cancelada (tardia)'),
      'AGUARDANDO_APROVACAO' => (Colors.orange, 'Aguardando aprovação'),
      'RECUSADA' => (Colors.grey, 'Recusada'),
      'RETIRADA' => (Colors.purple, 'Retirada'),
      _ => (Colors.grey, situacao),
    };

class EtiquetaSituacao extends StatelessWidget {
  const EtiquetaSituacao(this.situacao, {super.key});

  final String situacao;

  @override
  Widget build(BuildContext context) {
    final (cor, texto) = aparenciaSituacao(situacao);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: cor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(texto, style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Lista vazia com explicação.
class Vazio extends StatelessWidget {
  const Vazio(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(texto, textAlign: TextAlign.center)));
}
