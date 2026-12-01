/// Estado do app: banco aberto, serviços e usuário logado.
library;

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'models/modelos.dart';
import 'services/avisos.dart';
import 'services/fila.dart';
import 'services/presenca.dart';
import 'services/reservas.dart';

class EstadoApp extends ChangeNotifier {
  EstadoApp(this.db, {DateTime Function() relogio = DateTime.now})
      : reservas = ServicoReservas(db, relogio),
        presenca = ServicoPresenca(db, relogio),
        avisos = ServicoAvisos(db, relogio) {
    fila = ServicoFila(db, relogio, reservas);
    reservas.fila = fila;
  }

  final Database db;
  final ServicoReservas reservas;
  final ServicoPresenca presenca;
  final ServicoAvisos avisos;
  late final ServicoFila fila;

  Usuario? _usuario;
  Usuario? get usuario => _usuario;

  /// Muda a cada alteração de dado; as telas recarregam quando ela muda.
  int _versao = 0;
  int get versao => _versao;

  /// Chamar depois de qualquer ação que grave no banco.
  void avisarMudanca() {
    _versao++;
    notifyListeners();
  }

  Future<void> entrarCom(String email) async {
    _usuario = await entrar(db, email);
    await atualizarPendencias();
  }

  void sair() {
    _usuario = null;
    notifyListeners();
  }

  /// Tarefas que um servidor faria sozinho: ausência automática e prazo da fila.
  /// No app local, rodam ao entrar e a cada atualização de tela.
  Future<void> atualizarPendencias() async {
    await presenca.marcarAusenciasAutomaticas();
    await fila.expirarVencidos();
    avisarMudanca();
  }
}
