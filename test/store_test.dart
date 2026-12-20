import 'package:estante/db.dart';
import 'package:estante/models.dart';
import 'package:estante/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
}
