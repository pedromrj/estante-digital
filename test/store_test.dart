import 'dart:convert';
import 'dart:io';

import 'package:estante/catalog.dart';
import 'package:estante/db.dart';
import 'package:estante/models.dart';
import 'package:estante/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

http.Response jsonRes(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

/// MangaDex falso: uma série "md1" com capas dos volumes 1 e 2.
MangaDex fakeMangaDex({bool found = true, bool offline = false}) {
  return MangaDex(client: MockClient((req) async {
    if (offline) throw Exception('sem internet');
    if (req.url.path == '/manga') {
      return jsonRes({
        'data': found
            ? [
                {'id': 'md1'}
              ]
            : []
      });
    }
    return jsonRes({
      'total': 2,
      'data': [
        {
          'attributes': {'volume': '1', 'fileName': 'a.jpg', 'locale': 'ja'}
        },
        {
          'attributes': {'volume': '2', 'fileName': 'b.jpg', 'locale': 'ja'}
        },
      ]
    });
  }));
}

Future<LibraryStore> newStore() async {
  final store = LibraryStore(await LibraryDb.open(path: inMemoryDatabasePath));
  await store.load();
  return store;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('começa vazia', () async {
    final s = await newStore();
    expect(s.items, isEmpty);
    expect(s.byId(1), isNull);
  });

  test('scan de um volume cria a série com o ISBN', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(
      title: 'Jujutsu Kaisen',
      publisher: 'Panini',
      from: 15,
      to: 15,
      isbn: '9786555123456',
    ));
    final item = s.byId(id)!;
    expect(item.kind, ItemKind.manga);
    expect(item.volumes, {15: '9786555123456'});
    expect(s.mangas, hasLength(1));
    expect(s.books, isEmpty);
    expect(s.describeOwnedIsbn('9786555123456'), 'Jujutsu Kaisen vol. 15');
    expect(s.describeOwnedIsbn('000'), isNull);
  });

  test('outro volume da mesma série entra na mesma série', () async {
    final s = await newStore();
    final a = await s.saveDraft(
        Draft(title: 'Berserk', publisher: 'Panini', from: 1));
    final b = await s.saveDraft(
        Draft(title: '  berserk ', publisher: 'PANINI', from: 2));
    expect(b, a);
    expect(s.byId(a)!.volumes.keys, containsAll([1, 2]));
  });

  test('editora diferente vira outra série', () async {
    final s = await newStore();
    final a = await s.saveDraft(
        Draft(title: 'Berserk', publisher: 'Panini', from: 1));
    final b =
        await s.saveDraft(Draft(title: 'Berserk', publisher: 'JBC', from: 1));
    expect(b, isNot(a));
  });

  test('série sem editora casa com qualquer editora', () async {
    final s = await newStore();
    final a = await s.saveDraft(Draft(title: 'Vagabond', from: 1));
    final b = await s.saveDraft(
        Draft(title: 'Vagabond', publisher: 'Panini', from: 2));
    expect(b, a);
  });

  test('cadastro manual com intervalo e total', () async {
    final s = await newStore();
    final id = await s.saveDraft(
        Draft(title: 'Frieren', publisher: 'JBC', from: 5, to: 1, total: 14));
    final item = s.byId(id)!;
    expect(item.volumes.keys.toList()..sort(), [1, 2, 3, 4, 5]);
    expect(item.total, 14);
    expect(item.missing.first, 6);
  });

  test('total é atualizado ao adicionar de novo', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Dandadan', from: 1));
    await s.saveDraft(Draft(title: 'Dandadan', from: 2, total: 18));
    expect(s.byId(id)!.total, 18);
  });

  test('série sem volume informado', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Sem volume'));
    expect(s.byId(id)!.volumes, isEmpty);
  });

  test('livro avulso', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(
      kind: ItemKind.book,
      title: 'Dom Casmurro',
      author: 'Machado de Assis',
      isbn: '9788535902778',
    ));
    final item = s.byId(id)!;
    expect(item.kind, ItemKind.book);
    expect(item.author, 'Machado de Assis');
    expect(item.publisher, isNull);
    expect(s.books, hasLength(1));
    expect(s.describeOwnedIsbn('9788535902778'), 'Dom Casmurro');
  });

  test('livro sem autor fica com autor nulo', () async {
    final s = await newStore();
    final id = await s.saveDraft(
        Draft(kind: ItemKind.book, title: 'Duna', publisher: 'Aleph'));
    expect(s.byId(id)!.author, isNull);
    expect(s.byId(id)!.publisher, 'Aleph');
  });

  test('toggle, intervalo, total e remover', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Chainsaw Man', from: 1));

    await s.toggleVolume(id, 2);
    expect(s.byId(id)!.has(2), isTrue);
    await s.toggleVolume(id, 2);
    expect(s.byId(id)!.has(2), isFalse);
    await s.toggleVolume(999, 1); // id inexistente: não faz nada

    await s.setRange(id, 1, 9, true);
    expect(s.byId(id)!.ownedCount, 9);
    await s.setRange(id, 5, 9, false);
    expect(s.byId(id)!.ownedCount, 4);

    await s.setTotal(id, 20);
    expect(s.byId(id)!.total, 20);
    await s.setTotal(id, null);
    expect(s.byId(id)!.total, isNull);

    await s.delete(id);
    expect(s.byId(id), isNull);
    expect(s.items, isEmpty);
  });

  test('avisa quem está escutando', () async {
    final s = await newStore();
    var calls = 0;
    s.addListener(() => calls++);
    await s.saveDraft(Draft(title: 'X', from: 1));
    expect(calls, greaterThan(0));
  });

  test('exportar e importar preservam tudo', () async {
    final a = await newStore();
    await a.saveDraft(Draft(title: 'Berserk', from: 1, to: 3, total: 41));
    await a.saveDraft(Draft(kind: ItemKind.book, title: 'Duna'));
    final data = await a.exportData();
    expect(data['app'], 'estante');

    final b = await newStore();
    await b.saveDraft(Draft(title: 'Vai sumir', from: 1));
    await b.importData(data);
    expect(b.items.map((i) => i.title), ['Berserk', 'Duna']);
    expect(b.mangas.single.ownedCount, 3);
    expect(b.mangas.single.total, 41);
  });

  test('importar arquivo errado dá erro e não apaga nada', () async {
    final s = await newStore();
    await s.saveDraft(Draft(title: 'Fica', from: 1));
    await expectLater(
        s.importData({'app': 'outro'}), throwsFormatException);
    await expectLater(s.importData({'app': 'estante', 'items': 1}),
        throwsFormatException);
    expect(s.items, hasLength(1));
  });

  test('cor da capa é estável por título', () {
    expect(LibraryStore.colorFor('Berserk'), LibraryStore.colorFor('BERSERK'));
    expect(LibraryStore.colorFor('Berserk'), isA<int>());
  });

  test('série do catálogo guarda total, capa e id da AniList', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(
      title: 'Jujutsu Kaisen',
      total: 30,
      seriesCover: 'https://anilist/jjk.jpg',
      anilistId: 42,
    ));
    final item = s.byId(id)!;
    expect(item.total, 30);
    expect(item.cover, 'https://anilist/jjk.jpg');
    expect(item.anilistId, 42);
    expect(item.volumes, isEmpty);
    expect(item.displayCover, 'https://anilist/jjk.jpg');

    // Volume escaneado com título da edição brasileira entra na mesma série
    // e completa a editora.
    final id2 = await s.saveDraft(Draft(
      title: 'Jujutsu Kaisen - Batalha de Feiticeiros',
      publisher: 'Panini',
      from: 1,
      isbn: '111',
      coverUrl: 'https://isbn/1.jpg',
    ));
    expect(id2, id);
    final again = s.byId(id)!;
    expect(again.publisher, 'Panini');
    expect(again.coverFor(1), 'https://isbn/1.jpg');
    expect(again.ownedCovers, {1: 'https://isbn/1.jpg'});

    // Mesmo id da AniList casa mesmo com outro título.
    final id3 = await s.saveDraft(
        Draft(title: 'JUJUTSU KAISEN (EN)', anilistId: 42, from: 2));
    expect(id3, id);
  });

  test('série existente ganha capa e id da AniList se não tinha', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Berserk', from: 1));
    await s.saveDraft(Draft(
        title: 'Berserk', seriesCover: 'https://c.jpg', anilistId: 7));
    expect(s.byId(id)!.cover, 'https://c.jpg');
    expect(s.byId(id)!.anilistId, 7);
  });

  test('livro guarda a capa do ISBN', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(
        kind: ItemKind.book, title: 'Duna', coverUrl: 'https://duna.jpg'));
    expect(s.byId(id)!.displayCover, 'https://duna.jpg');
  });

  test('capas do MangaDex: busca uma vez e usa como fallback', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(
        title: 'Berserk', from: 2, isbn: '9', coverUrl: 'https://br/2.jpg'));
    await s.ensureVolumeCovers(id, fakeMangaDex());
    var item = s.byId(id)!;
    expect(item.coversFetched, isTrue);
    expect(item.mangadexId, 'md1');
    expect(item.coverFor(1), 'https://uploads.mangadex.org/covers/md1/a.jpg.256.jpg');
    // A capa do ISBN (brasileira) vence a do catálogo.
    expect(item.coverFor(2), 'https://br/2.jpg');
    expect(item.hasVolumeCovers, isTrue);
    expect(item.displayCover, item.coverFor(1));

    // Já buscado: não chama de novo (offline não muda nada).
    await s.ensureVolumeCovers(id, fakeMangaDex(offline: true));
    expect(s.byId(id)!.catalogCovers, hasLength(2));

    // Forçar sem internet mantém as capas que já tinha.
    await s.ensureVolumeCovers(id, fakeMangaDex(offline: true), force: true);
    expect(s.byId(id)!.catalogCovers, hasLength(2));

    // Forçar reaproveita o id já conhecido (não busca a série de novo).
    await s.ensureVolumeCovers(id, fakeMangaDex(found: false), force: true);
    item = s.byId(id)!;
    expect(item.catalogCovers, hasLength(2));
    expect(item.mangadexId, 'md1');
  });

  test('capas: sem internet não marca como buscado', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Vagabond', from: 1));
    await s.ensureVolumeCovers(id, fakeMangaDex(offline: true));
    expect(s.byId(id)!.coversFetched, isFalse);
  });

  test('capas: série não encontrada marca como buscado', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(title: 'Inexistente', from: 1));
    await s.ensureVolumeCovers(id, fakeMangaDex(found: false));
    final item = s.byId(id)!;
    expect(item.coversFetched, isTrue);
    expect(item.mangadexId, isNull);
    expect(item.catalogCovers, isEmpty);
  });

  test('capas: ignora livro e id inexistente', () async {
    final s = await newStore();
    final id = await s.saveDraft(Draft(kind: ItemKind.book, title: 'Duna'));
    await s.ensureVolumeCovers(id, fakeMangaDex());
    await s.ensureVolumeCovers(999, fakeMangaDex());
    expect(s.byId(id)!.coversFetched, isFalse);
  });

  test('backup leva as capas junto', () async {
    final a = await newStore();
    final id = await a.saveDraft(Draft(title: 'Berserk', from: 1));
    await a.ensureVolumeCovers(id, fakeMangaDex());
    final data = await a.exportData();
    expect(data['format'], 2);
    final b = await newStore();
    await b.importData(data);
    expect(b.mangas.single.catalogCovers, hasLength(2));
  });

  test('importa backup antigo (v1, sem capas)', () async {
    final s = await newStore();
    await s.importData({
      'app': 'estante',
      'format': 1,
      'items': [
        {
          'id': 1,
          'kind': 'manga',
          'title': 'Antigo',
          'color': 0,
          'created_at': 0,
        }
      ],
      'volumes': [
        {'item_id': 1, 'number': 3, 'isbn': null}
      ],
    });
    expect(s.mangas.single.has(3), isTrue);
  });

  test('migra banco da versão 1 para a 2', () async {
    final dir = await Directory.systemTemp.createTemp('estante');
    final path = '${dir.path}/v1.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE items (id INTEGER PRIMARY KEY '
                'AUTOINCREMENT, kind TEXT NOT NULL, title TEXT NOT NULL, '
                'author TEXT, publisher TEXT, total INTEGER, isbn TEXT, '
                'color INTEGER NOT NULL, created_at INTEGER NOT NULL)');
            await db.execute('CREATE TABLE volumes (item_id INTEGER NOT NULL, '
                'number INTEGER NOT NULL, isbn TEXT, '
                'PRIMARY KEY (item_id, number))');
            await db.insert('items', {
              'kind': 'manga',
              'title': 'Velho',
              'color': 0,
              'created_at': 0
            });
            await db.insert('volumes', {'item_id': 1, 'number': 1});
          },
        ));
    await old.close();

    final s = LibraryStore(await LibraryDb.open(path: path));
    await s.load();
    final item = s.mangas.single;
    expect(item.title, 'Velho');
    expect(item.has(1), isTrue);
    expect(item.coversFetched, isFalse);
    await s.ensureVolumeCovers(item.id, fakeMangaDex());
    expect(s.byId(item.id)!.catalogCovers, hasLength(2));
    await dir.delete(recursive: true);
  });
}
