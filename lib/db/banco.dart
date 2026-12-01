/// Abre o banco SQLite local. No Chrome usa o SQLite em WebAssembly; no Android, o nativo.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'schema.dart';
import 'seed.dart';

const String nomeArquivoBanco = 'minha_vez_de_usar.db';

/// [fabrica] e [caminho] existem para os testes (banco em memória); o app usa o padrão.
Future<Database> abrirBanco({
  DatabaseFactory? fabrica,
  String? caminho,
  DateTime Function() relogio = DateTime.now,
}) async {
  final f = fabrica ?? (kIsWeb ? databaseFactoryFfiWeb : databaseFactory);
  final destino = caminho ?? (kIsWeb ? nomeArquivoBanco : '${await f.getDatabasesPath()}/$nomeArquivoBanco');
  return f.openDatabase(
    destino,
    options: OpenDatabaseOptions(
      version: versaoEsquema,
      // Sem isso o SQLite ignora as chaves estrangeiras.
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) => db.transaction((tx) async {
        for (final comando in comandosEsquema) {
          await tx.execute(comando);
        }
        await semearDados(tx, relogio());
      }),
    ),
  );
}
