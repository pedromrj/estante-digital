import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Banco local (SQLite). Tudo fica no aparelho, funciona offline.
class LibraryDb {
  LibraryDb._(this._db);
  final Database _db;

  /// [path] é usado nos testes (ex.: banco em memória).
  static Future<LibraryDb> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), 'estante.db');
    final db = await openDatabase(
      dbPath,
      version: 1,
      singleInstance: path == null,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            title TEXT NOT NULL,
            author TEXT,
            publisher TEXT,
            total INTEGER,
            isbn TEXT,
            color INTEGER NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE volumes (
            item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
            number INTEGER NOT NULL,
            isbn TEXT,
            PRIMARY KEY (item_id, number)
          )
        ''');
        await db.execute('CREATE INDEX idx_volumes_isbn ON volumes(isbn)');
      },
    );
    return LibraryDb._(db);
  }

  Future<List<Item>> loadAll() async {
    final rows = await _db.query('items', orderBy: 'title COLLATE NOCASE');
    final vols = await _db.query('volumes');
    final byItem = <int, Map<int, String?>>{};
    for (final v in vols) {
      byItem.putIfAbsent(v['item_id'] as int, () => {})[v['number'] as int] =
          v['isbn'] as String?;
    }
    return [
      for (final r in rows)
        Item(
          id: r['id'] as int,
          kind: r['kind'] == 'book' ? ItemKind.book : ItemKind.manga,
          title: r['title'] as String,
          author: r['author'] as String?,
          publisher: r['publisher'] as String?,
          total: r['total'] as int?,
          isbn: r['isbn'] as String?,
          color: r['color'] as int,
          volumes: byItem[r['id'] as int],
        ),
    ];
  }

  Future<int> insertItem({
    required ItemKind kind,
    required String title,
    String? author,
    String? publisher,
    int? total,
    String? isbn,
    required int color,
  }) {
    return _db.insert('items', {
      'kind': kind == ItemKind.book ? 'book' : 'manga',
      'title': title,
      'author': author,
      'publisher': publisher,
      'total': total,
      'isbn': isbn,
      'color': color,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> updateTotal(int itemId, int? total) =>
      _db.update('items', {'total': total},
          where: 'id = ?', whereArgs: [itemId]);

  Future<void> deleteItem(int itemId) =>
      _db.delete('items', where: 'id = ?', whereArgs: [itemId]);

  Future<void> setVolume(int itemId, int number, bool owned,
      {String? isbn}) async {
    if (owned) {
      await _db.insert(
        'volumes',
        {'item_id': itemId, 'number': number, 'isbn': isbn},
        conflictAlgorithm: isbn == null
            ? ConflictAlgorithm.ignore
            : ConflictAlgorithm.replace,
      );
    } else {
      await _db.delete('volumes',
          where: 'item_id = ? AND number = ?', whereArgs: [itemId, number]);
    }
  }

  /// Tabelas cruas, para o backup.
  Future<Map<String, dynamic>> dump() async => {
        'items': await _db.query('items'),
        'volumes': await _db.query('volumes'),
      };

  /// Substitui tudo pelo conteúdo de um backup.
  Future<void> restore(Map<String, dynamic> data) async {
    await _db.transaction((txn) async {
      await txn.delete('volumes');
      await txn.delete('items');
      for (final r in (data['items'] as List)) {
        await txn.insert('items', Map<String, Object?>.from(r as Map));
      }
      for (final r in (data['volumes'] as List)) {
        await txn.insert('volumes', Map<String, Object?>.from(r as Map));
      }
    });
  }

  Future<void> setRange(int itemId, int from, int to, bool owned) async {
    final batch = _db.batch();
    for (var n = from; n <= to; n++) {
      if (owned) {
        batch.insert('volumes', {'item_id': itemId, 'number': n},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      } else {
        batch.delete('volumes',
            where: 'item_id = ? AND number = ?', whereArgs: [itemId, n]);
      }
    }
    await batch.commit(noResult: true);
  }
}
