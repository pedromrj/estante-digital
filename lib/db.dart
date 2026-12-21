import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Banco local (SQLite). Tudo fica no aparelho, funciona offline.
class LibraryDb {
  LibraryDb._(this._db);
  final Database _db;

  static const version = 2;

  /// [path] é usado nos testes (ex.: banco em memória).
  static Future<LibraryDb> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), 'estante.db');
    final db = await openDatabase(
      dbPath,
      version: version,
      singleInstance: path == null,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await _createV1(db);
        await _upgradeToV2(db);
      },
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) await _upgradeToV2(db);
      },
    );
    return LibraryDb._(db);
  }

  static Future<void> _createV1(Database db) async {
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
  }

  /// v2: capas e ids do catálogo.
  static Future<void> _upgradeToV2(Database db) async {
    await db.execute('ALTER TABLE items ADD COLUMN cover TEXT');
    await db.execute('ALTER TABLE items ADD COLUMN anilist_id INTEGER');
    await db.execute('ALTER TABLE items ADD COLUMN mangadex_id TEXT');
    await db.execute(
        'ALTER TABLE items ADD COLUMN covers_fetched INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE volumes ADD COLUMN cover TEXT');
    await db.execute('''
      CREATE TABLE covers (
        item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
        number INTEGER NOT NULL,
        url TEXT NOT NULL,
        PRIMARY KEY (item_id, number)
      )
    ''');
  }

  Future<List<Item>> loadAll() async {
    final rows = await _db.query('items', orderBy: 'title COLLATE NOCASE');
    final vols = await _db.query('volumes');
    final covers = await _db.query('covers');
    final byItem = <int, Map<int, String?>>{};
    final ownedCovers = <int, Map<int, String>>{};
    for (final v in vols) {
      final id = v['item_id'] as int;
      final n = v['number'] as int;
      byItem.putIfAbsent(id, () => {})[n] = v['isbn'] as String?;
      final c = v['cover'] as String?;
      if (c != null) ownedCovers.putIfAbsent(id, () => {})[n] = c;
    }
    final catalogCovers = <int, Map<int, String>>{};
    for (final c in covers) {
      catalogCovers.putIfAbsent(c['item_id'] as int, () => {})[
          c['number'] as int] = c['url'] as String;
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
          cover: r['cover'] as String?,
          anilistId: r['anilist_id'] as int?,
          mangadexId: r['mangadex_id'] as String?,
          coversFetched: (r['covers_fetched'] as int? ?? 0) == 1,
          volumes: byItem[r['id'] as int],
          ownedCovers: ownedCovers[r['id'] as int],
          catalogCovers: catalogCovers[r['id'] as int],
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
    String? cover,
    int? anilistId,
  }) {
    return _db.insert('items', {
      'kind': kind == ItemKind.book ? 'book' : 'manga',
      'title': title,
      'author': author,
      'publisher': publisher,
      'total': total,
      'isbn': isbn,
      'color': color,
      'cover': cover,
      'anilist_id': anilistId,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> updateItem(int itemId, Map<String, Object?> values) =>
      _db.update('items', values, where: 'id = ?', whereArgs: [itemId]);

  Future<void> updateTotal(int itemId, int? total) =>
      updateItem(itemId, {'total': total});

  Future<void> deleteItem(int itemId) =>
      _db.delete('items', where: 'id = ?', whereArgs: [itemId]);

  Future<void> setVolume(int itemId, int number, bool owned,
      {String? isbn, String? cover}) async {
    if (owned) {
      await _db.insert(
        'volumes',
        {'item_id': itemId, 'number': number, 'isbn': isbn, 'cover': cover},
        conflictAlgorithm: isbn == null && cover == null
            ? ConflictAlgorithm.ignore
            : ConflictAlgorithm.replace,
      );
    } else {
      await _db.delete('volumes',
          where: 'item_id = ? AND number = ?', whereArgs: [itemId, number]);
    }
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

  /// Guarda as capas do catálogo de uma série (substitui as anteriores).
  Future<void> saveCatalogCovers(
      int itemId, String? mangadexId, Map<int, String> covers) async {
    await _db.transaction((txn) async {
      await txn.delete('covers', where: 'item_id = ?', whereArgs: [itemId]);
      for (final e in covers.entries) {
        await txn.insert(
            'covers', {'item_id': itemId, 'number': e.key, 'url': e.value});
      }
      await txn.update(
        'items',
        {'mangadex_id': mangadexId, 'covers_fetched': 1},
        where: 'id = ?',
        whereArgs: [itemId],
      );
    });
  }

  /// Tabelas cruas, para o backup.
  Future<Map<String, dynamic>> dump() async => {
        'items': await _db.query('items'),
        'volumes': await _db.query('volumes'),
        'covers': await _db.query('covers'),
      };

  /// Substitui tudo pelo conteúdo de um backup (aceita backups da v1).
  Future<void> restore(Map<String, dynamic> data) async {
    await _db.transaction((txn) async {
      await txn.delete('covers');
      await txn.delete('volumes');
      await txn.delete('items');
      for (final r in (data['items'] as List)) {
        await txn.insert('items', Map<String, Object?>.from(r as Map));
      }
      for (final r in (data['volumes'] as List)) {
        await txn.insert('volumes', Map<String, Object?>.from(r as Map));
      }
      for (final r in (data['covers'] as List? ?? const [])) {
        await txn.insert('covers', Map<String, Object?>.from(r as Map));
      }
    });
  }
}
