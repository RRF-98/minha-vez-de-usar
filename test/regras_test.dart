// Testes das regras de negócio com SQLite em memória e relógio controlado.
//
// IDs do banco de exemplo (seed.dart): laboratórios 1 a 3 ativos e 4 em manutenção;
// usuários 1 Ana (prof.), 2 Carlos (prof.), 3 Beatriz (coord.), 4 Diego (técnico), 5 Eduarda (aluna);
// blocos: id = ordem; 1-4 manhã, 5-8 tarde, 9-12 noite (9 = 19:00).
import 'package:flutter_test/flutter_test.dart';
import 'package:minha_vez_de_usar/db/banco.dart';
import 'package:minha_vez_de_usar/estado.dart';
import 'package:minha_vez_de_usar/models/modelos.dart';
import 'package:minha_vez_de_usar/services/avisos.dart';
import 'package:minha_vez_de_usar/services/regras.dart';
import 'package:minha_vez_de_usar/util/datas.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class Relogio {
  Relogio(this.agora);
  DateTime agora;
  DateTime call() => agora;
}

/// Quarta-feira, 10:00.
final DateTime inicioDoTeste = DateTime(2027, 3, 10, 10);

late Relogio relogio;
late EstadoApp app;
late Usuario ana;
late Usuario carlos;
late Usuario diego;
late Usuario eduarda;

String dia(int deslocamento) => dataIso(inicioDoTeste.add(Duration(days: deslocamento)));

Matcher violaRegra(String rn) => throwsA(isA<RegraViolada>().having((e) => e.regra, 'regra', rn));

Future<String> situacaoDaReserva(int id) async =>
    (await app.db.query('reserva', columns: ['situacao'], where: 'id_reserva = ?', whereArgs: [id]))
        .first['situacao']! as String;

Future<String> situacaoDaFila(int id) async =>
    (await app.db.query('fila_espera', columns: ['situacao'], where: 'id_fila = ?', whereArgs: [id]))
        .first['situacao']! as String;

void main() {
  sqfliteFfiInit();

  setUp(() async {
    relogio = Relogio(inicioDoTeste);
    final db = await abrirBanco(fabrica: databaseFactoryFfi, caminho: inMemoryDatabasePath, relogio: relogio.call);
    app = EstadoApp(db, relogio: relogio.call);
    ana = await entrar(db, 'ana.souza@faculdade.edu.br');
    carlos = await entrar(db, 'carlos.lima@faculdade.edu.br');
    diego = await entrar(db, 'diego.alves@faculdade.edu.br');
    eduarda = await entrar(db, 'eduarda.melo@faculdade.edu.br');
  });

  tearDown(() => app.db.close());

  group('login (RN-01)', () {
    test('recusa domínio de fora', () {
      expect(entrar(app.db, 'ana@gmail.com'), violaRegra('RN-01'));
    });
    test('recusa usuário inexistente', () {
      expect(entrar(app.db, 'ninguem@faculdade.edu.br'), violaRegra('RN-01'));
    });
    test('aceita maiúsculas e espaços', () async {
      expect((await entrar(app.db, '  ANA.SOUZA@faculdade.edu.br ')).id, ana.id);
    });
  });

  group('reserva', () {
    test('cria reserva, ocupa blocos e avisa', () async {
      final id = await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [9, 10]);
      expect(await situacaoDaReserva(id), 'CONFIRMADA');
      expect((await app.reservas.ocupacao(1, dia(2))).keys, containsAll([9, 10]));
      expect((await app.avisos.listar(ana.id)).first.tipo, 'CONFIRMACAO');
    });

    test('RN-05: menos de 24 h e mais de 30 dias são recusados', () {
      expect(app.reservas.reservar(usuario: ana, idLab: 1, data: dia(0), idsBlocos: [9]), violaRegra('RN-05'));
      expect(app.reservas.reservar(usuario: ana, idLab: 1, data: dia(31), idsBlocos: [9]), violaRegra('RN-05'));
    });

    test('RN-06: blocos salteados, de turnos diferentes ou mais de 4 são recusados', () {
      expect(app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [9, 11]), violaRegra('RN-06'));
      expect(app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [8, 9]), violaRegra('RN-06'));
      expect(app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [1, 2, 3, 4, 5]),
          violaRegra('RN-06'));
    });

    test('RN-02: horário ocupado é recusado', () async {
      await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [9, 10]);
      expect(app.reservas.reservar(usuario: carlos, idLab: 1, data: dia(2), idsBlocos: [10]), violaRegra('RN-02'));
    });

    test('RN-02 também no banco: o índice único barra gravação duplicada', () async {
      await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [9]);
      expect(
        app.db.insert('reserva_bloco', {'id_reserva': 1, 'id_bloco': 9, 'id_laboratorio': 1, 'data_reserva': dia(2)}),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('RN-08: limite de 6 blocos extras na semana', () async {
      await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [1, 2, 3, 4]);
      expect(app.reservas.reservar(usuario: ana, idLab: 2, data: dia(2), idsBlocos: [9, 10, 11]),
          violaRegra('RN-08'));
      // Na semana seguinte o limite recomeça.
      await app.reservas.reservar(usuario: ana, idLab: 2, data: dia(7), idsBlocos: [9, 10, 11]);
    });

    test('RN-17: aluno não reserva', () {
      expect(app.reservas.reservar(usuario: eduarda, idLab: 1, data: dia(2), idsBlocos: [9]), violaRegra('RN-17'));
    });

    test('laboratório em manutenção não aceita reserva', () {
      expect(app.reservas.reservar(usuario: ana, idLab: 4, data: dia(2), idsBlocos: [9]), violaRegra('RN-03'));
    });
  });

  group('cancelamento (RN-12)', () {
    test('com antecedência fica CANCELADA e libera o horário', () async {
      final id = await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(3), idsBlocos: [9]);
      expect(await app.reservas.cancelar(ana, id), 'CANCELADA');
      expect(await app.reservas.ocupacao(1, dia(3)), isEmpty);
    });

    test('com menos de 24 h fica CANCELADA_TARDIA', () async {
      final id = await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [9]);
      relogio.agora = DateTime.parse('${dia(2)}T08:00:00');
      expect(await app.reservas.cancelar(ana, id), 'CANCELADA_TARDIA');
    });

    test('RN-08: cancelamento tardio não devolve os blocos ao limite; no prazo devolve', () async {
      final tardia = await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(2), idsBlocos: [1, 2, 3]);
      final noPrazo = await app.reservas.reservar(usuario: ana, idLab: 2, data: dia(3), idsBlocos: [1, 2]);
      await app.reservas.cancelar(ana, noPrazo); // 3 dias antes: devolve
      relogio.agora = DateTime.parse('${dia(2)}T06:00:00');
      await app.reservas.cancelar(ana, tardia); // 1 h 30 antes: tardio, continua contando
      relogio.agora = inicioDoTeste;
      // Usa 1 (ausência de ontem no banco de exemplo) + 3 (tardia) = 4; cabem 2, não 3.
      // Se o tardio devolvesse os blocos, caberiam 5.
      expect(app.reservas.reservar(usuario: ana, idLab: 3, data: dia(4), idsBlocos: [9, 10, 11]),
          violaRegra('RN-08'));
      await app.reservas.reservar(usuario: ana, idLab: 3, data: dia(4), idsBlocos: [9, 10]);
    });

    test('não cancela reserva de outro professor', () async {
      final id = await app.reservas.reservar(usuario: ana, idLab: 1, data: dia(3), idsBlocos: [9]);
      expect(app.reservas.cancelar(carlos, id), violaRegra('RN-12'));
    });
  });

  group('fila de espera (RN-09)', () {
    // O banco de exemplo já tem o Carlos no Lab 1 amanhã, blocos 9 e 10 (reserva 1).
    test('liberação chama a fila e o aceite dispensa a antecedência mínima', () async {
      final idFila = await app.fila.entrar(usuario: ana, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      relogio.agora = DateTime.parse('${dia(1)}T18:00:00'); // falta 1 h para a aula
      await app.reservas.cancelar(carlos, 1);
      expect(await situacaoDaFila(idFila), 'CHAMADO');
      final idReserva = await app.fila.aceitar(ana, idFila);
      expect(await situacaoDaReserva(idReserva), 'CONFIRMADA');
      expect(await situacaoDaFila(idFila), 'ACEITO');
    });

    test('horário livre não entra na fila', () {
      expect(app.fila.entrar(usuario: ana, idLab: 2, data: dia(1), idsBlocos: [9]), violaRegra('RN-09'));
    });

    test('chama primeiro quem usou menos blocos extras na semana', () async {
      // Diego não é professor; usa a Ana (com 2 blocos usados) e um professor novo sem uso.
      final idBruno = await app.db.insert('usuario', {
        'nome': 'Bruno Teste',
        'email_institucional': 'bruno.teste@faculdade.edu.br',
        'perfil': 'PROFESSOR',
        'criado_em': instanteIso(inicioDoTeste),
      });
      final bruno = await entrar(app.db, 'bruno.teste@faculdade.edu.br');
      expect(bruno.id, idBruno);
      await app.reservas.reservar(usuario: ana, idLab: 2, data: dia(2), idsBlocos: [1, 2]);
      final filaAna = await app.fila.entrar(usuario: ana, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      final filaBruno = await app.fila.entrar(usuario: bruno, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      await app.reservas.cancelar(carlos, 1);
      expect(await situacaoDaFila(filaBruno), 'CHAMADO');
      expect(await situacaoDaFila(filaAna), 'AGUARDANDO');
    });

    test('a ordem conta os blocos do mês, não só da semana', () async {
      final bruno = await _novoProfessor('bruno.teste');
      // Bruno usou 4 blocos numa semana anterior do mesmo mês (inserido direto: data já passou).
      final idAntiga = await app.db.insert('reserva', {
        'id_laboratorio': 2,
        'id_professor': bruno.id,
        'data_reserva': '2027-03-02',
        'tipo': 'EXTRA',
        'situacao': 'REALIZADA',
        'criada_em': '2027-02-20T10:00:00',
      });
      for (final b in [1, 2, 3, 4]) {
        await app.db.insert('reserva_bloco', {
          'id_reserva': idAntiga,
          'id_bloco': b,
          'id_laboratorio': 2,
          'data_reserva': '2027-03-02',
          'ocupa_horario': 0,
        });
      }
      final filaBruno = await app.fila.entrar(usuario: bruno, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      relogio.agora = relogio.agora.add(const Duration(minutes: 1));
      final filaAna = await app.fila.entrar(usuario: ana, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      await app.reservas.cancelar(carlos, 1);
      expect(await situacaoDaFila(filaAna), 'CHAMADO'); // Ana: 1 bloco no mês; Bruno: 4
      expect(await situacaoDaFila(filaBruno), 'AGUARDANDO');
    });

    test('chamada vencida expira e passa a vez', () async {
      final bruno = await _novoProfessor('bruno.teste');
      final filaAna = await app.fila.entrar(usuario: ana, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      relogio.agora = relogio.agora.add(const Duration(minutes: 1));
      final filaBruno = await app.fila.entrar(usuario: bruno, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      await app.reservas.cancelar(carlos, 1);
      // A Ana já usa 1 bloco na semana (ausência de ontem no banco de exemplo); o Bruno, 0.
      expect(await situacaoDaFila(filaBruno), 'CHAMADO');
      relogio.agora = relogio.agora.add(const Duration(minutes: 31));
      await app.fila.expirarVencidos();
      expect(await situacaoDaFila(filaBruno), 'EXPIRADO');
      expect(await situacaoDaFila(filaAna), 'CHAMADO');
      expect(app.fila.aceitar(bruno, filaBruno), violaRegra('RN-09'));
    });

    test('empate no uso: chama quem pediu antes', () async {
      final bruno = await _novoProfessor('bruno.teste');
      final caio = await _novoProfessor('caio.teste');
      final filaBruno = await app.fila.entrar(usuario: bruno, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      relogio.agora = relogio.agora.add(const Duration(minutes: 1));
      final filaCaio = await app.fila.entrar(usuario: caio, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      await app.reservas.cancelar(carlos, 1);
      expect(await situacaoDaFila(filaBruno), 'CHAMADO');
      expect(await situacaoDaFila(filaCaio), 'AGUARDANDO');
    });
  });

  group('presença (RN-13)', () {
    test('sem chegada em 20 min vira ausência, libera e não chama a fila (ajuste 4)', () async {
      final idFila = await app.fila.entrar(usuario: ana, idLab: 1, data: dia(1), idsBlocos: [9, 10]);
      relogio.agora = DateTime.parse('${dia(1)}T19:21:00');
      expect(await app.presenca.marcarAusenciasAutomaticas(), 1);
      expect(await situacaoDaReserva(1), 'AUSENCIA');
      expect(await app.reservas.ocupacao(1, dia(1)), isEmpty);
      expect(await situacaoDaFila(idFila), 'AGUARDANDO');
    });

    test('dentro da tolerância não marca ausência', () async {
      relogio.agora = DateTime.parse('${dia(1)}T19:19:00');
      expect(await app.presenca.marcarAusenciasAutomaticas(), 0);
    });

    test('professor confirma chegada na janela', () async {
      relogio.agora = DateTime.parse('${dia(1)}T18:50:00');
      await app.presenca.confirmar(carlos, 1);
      expect(await situacaoDaReserva(1), 'REALIZADA');
    });

    test('professor não confirma fora da janela', () {
      expect(app.presenca.confirmar(carlos, 1), violaRegra('RN-13'));
    });

    test('correção do técnico exige motivo', () async {
      relogio.agora = DateTime.parse('${dia(1)}T19:21:00');
      await app.presenca.marcarAusenciasAutomaticas();
      expect(app.presenca.registrarPeloTecnico(diego, 1, presente: true), violaRegra('RN-13'));
      await app.presenca.registrarPeloTecnico(diego, 1, presente: true, motivo: 'Professor esqueceu de confirmar');
      expect(await situacaoDaReserva(1), 'REALIZADA');
    });

    test('só o técnico registra pela outra pessoa', () async {
      relogio.agora = DateTime.parse('${dia(1)}T19:05:00');
      expect(app.presenca.registrarPeloTecnico(ana, 1, presente: true), violaRegra('RN-13'));
    });
  });

  group('contestação (ajuste 6)', () {
    // O banco de exemplo tem uma ausência da Ana ontem (registro_presenca 1).
    test('abre uma vez dentro do prazo', () async {
      await app.presenca.contestar(ana, 1, 'Aula aconteceu; app fora do ar');
      expect(app.presenca.contestar(ana, 1, 'de novo'), violaRegra('RN-13'));
    });

    test('recusa depois de 5 dias úteis', () {
      relogio.agora = inicioDoTeste.add(const Duration(days: 8));
      expect(app.presenca.contestar(ana, 1, 'atrasado'), violaRegra('RN-13'));
    });

    test('recusa contestação de outro professor', () {
      expect(app.presenca.contestar(carlos, 1, 'não é minha'), violaRegra('RN-13'));
    });
  });
}

Future<Usuario> _novoProfessor(String conta) async {
  await app.db.insert('usuario', {
    'nome': conta,
    'email_institucional': '$conta@faculdade.edu.br',
    'perfil': 'PROFESSOR',
    'criado_em': instanteIso(inicioDoTeste),
  });
  return entrar(app.db, '$conta@faculdade.edu.br');
}
