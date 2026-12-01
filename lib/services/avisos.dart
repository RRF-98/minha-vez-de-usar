/// Avisos no app e login pelo e-mail institucional (RN-01, RN-18).
library;

import 'package:sqflite/sqflite.dart';

import '../db/seed.dart';
import '../models/modelos.dart';
import '../util/datas.dart';
import 'regras.dart';

/// Tamanho máximo do e-mail (usuario.email_institucional VARCHAR(150)).
const int tamanhoMaxEmail = 150;

class ServicoAvisos {
  ServicoAvisos(this._db, this._relogio);

  final Database _db;
  final DateTime Function() _relogio;

  Future<List<Aviso>> listar(int idUsuario) async => (await _db.query('notificacao',
          where: "id_usuario = ? AND canal = 'APP'", whereArgs: [idUsuario], orderBy: 'criada_em DESC, id_notificacao DESC'))
      .map(Aviso.deLinha)
      .toList();

  Future<void> marcarLido(int idUsuario, int idAviso) => _db.update(
        'notificacao',
        {'lida_em': instanteIso(_relogio())},
        where: 'id_notificacao = ? AND id_usuario = ? AND lida_em IS NULL',
        whereArgs: [idAviso, idUsuario],
      );
}

/// Login de demonstração: aceita só e-mail do domínio institucional de usuário ativo (RN-01).
///
/// Não há senha nesta versão: na faculdade o login é pela conta institucional (SSO), que fica
/// para a integração real. Por isso o app é só para demonstração local.
Future<Usuario> entrar(Database db, String email) async {
  final texto = email.trim().toLowerCase();
  if (texto.isEmpty || texto.length > tamanhoMaxEmail || !RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(texto)) {
    throw const RegraViolada('RN-01', 'Digite um e-mail válido.');
  }
  if (!texto.endsWith('@$dominioInstitucional')) {
    throw const RegraViolada('RN-01', 'Use o e-mail institucional (@$dominioInstitucional).');
  }
  final linhas = await db.query('usuario', where: 'email_institucional = ?', whereArgs: [texto], limit: 1);
  if (linhas.isEmpty) throw const RegraViolada('RN-01', 'Usuário não cadastrado.');
  final usuario = Usuario.deLinha(linhas.first);
  if (!usuario.ativo) throw const RegraViolada('RN-01', 'Acesso encerrado para este usuário.');
  return usuario;
}
