import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'db.dart';
import 'models.dart';

/// Estado da estante. As telas escutam com ListenableBuilder.
class LibraryStore extends ChangeNotifier {
  LibraryStore(this._db);
  final LibraryDb _db;

  List<Item> _items = [];
  List<Item> get items => _items;
  List<Item> get mangas =>
      _items.where((i) => i.kind == ItemKind.manga).toList();
  List<Item> get books => _items.where((i) => i.kind == ItemKind.book).toList();

  Item? byId(int id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> load() async {
    _items = await _db.loadAll();
    notifyListeners();
  }

  /// Procura um ISBN já cadastrado. Retorna uma descrição ou null.
  String? describeOwnedIsbn(String isbn) {
    for (final i in _items) {
      if (i.isbn == isbn) return i.title;
      for (final e in i.volumes.entries) {
        if (e.value == isbn) return '${i.title} vol. ${e.key}';
      }
    }
    return null;
  }

  Item? _findSeries(String title, String publisher, int? anilistId) {
    final pub = normalizeTitle(publisher);
    for (final i in _items) {
      if (i.kind != ItemKind.manga) continue;
      if (anilistId != null && i.anilistId == anilistId) return i;
      if (!sameSeriesTitle(i.title, title)) continue;
      if (pub.isEmpty || normalizeTitle(i.publisher ?? '').isEmpty) return i;
      if (normalizeTitle(i.publisher!) == pub) return i;
    }
    return null;
  }

  /// Salva o que veio do formulário, do scanner ou do catálogo.
  /// Retorna o id do item.
  Future<int> saveDraft(Draft d) async {
    final title = d.title.trim();
    final publisher = d.publisher.trim();
    if (d.kind == ItemKind.book) {
      final id = await _db.insertItem(
        kind: ItemKind.book,
        title: title,
        author: d.author.trim().isEmpty ? null : d.author.trim(),
        publisher: publisher.isEmpty ? null : publisher,
        isbn: d.isbn,
        color: colorFor(title),
        cover: d.coverUrl,
      );
      await load();
      return id;
    }

    final series = _findSeries(title, publisher, d.anilistId);
    final int id;
    if (series == null) {
      id = await _db.insertItem(
        kind: ItemKind.manga,
        title: title,
        publisher: publisher.isEmpty ? null : publisher,
        total: d.total,
        color: colorFor(title),
        cover: d.seriesCover,
        anilistId: d.anilistId,
      );
    } else {
      id = series.id;
      final updates = <String, Object?>{
        if (d.total != null && d.total != series.total) 'total': d.total,
        if (series.cover == null && d.seriesCover != null)
          'cover': d.seriesCover,
        if (series.anilistId == null && d.anilistId != null)
          'anilist_id': d.anilistId,
        if (series.publisher == null && publisher.isNotEmpty)
          'publisher': publisher,
      };
      if (updates.isNotEmpty) await _db.updateItem(id, updates);
    }

    final from = d.from;
    final to = d.to ?? d.from;
    if (from != null && to != null) {
      if (from == to) {
        await _db.setVolume(id, from, true, isbn: d.isbn, cover: d.coverUrl);
      } else {
        await _db.setRange(
            id, from < to ? from : to, from < to ? to : from, true);
      }
    }
    await load();
    return id;
  }

  /// Busca no MangaDex as capas dos volumes de uma série (uma vez só,
  /// ou de novo com [force]). Erros de rede não marcam como buscado.
  Future<void> ensureVolumeCovers(int itemId, MangaDex mangadex,
      {bool force = false}) async {
    final item = byId(itemId);
    if (item == null || item.kind != ItemKind.manga) return;
    if (item.coversFetched && !force) return;
    try {
      final mdId = item.mangadexId ?? await mangadex.findId(item.title);
      final covers =
          mdId == null ? <int, String>{} : await mangadex.volumeCovers(mdId);
      await _db.saveCatalogCovers(itemId, mdId, covers);
      await load();
    } on CatalogException {
      // Sem internet ou API fora do ar: tenta de novo na próxima vez.
    }
  }

  Future<void> toggleVolume(int itemId, int number) async {
    final item = byId(itemId);
    if (item == null) return;
    await _db.setVolume(itemId, number, !item.has(number));
    await load();
  }

  Future<void> setRange(int itemId, int from, int to, bool owned) async {
    await _db.setRange(itemId, from, to, owned);
    await load();
  }

  Future<void> setTotal(int itemId, int? total) async {
    await _db.updateTotal(itemId, total);
    await load();
  }

  Future<void> delete(int itemId) async {
    await _db.deleteItem(itemId);
    await load();
  }

  Future<Map<String, dynamic>> exportData() async => {
        'app': 'estante',
        'format': LibraryDb.version,
        'exported_at': DateTime.now().toIso8601String(),
        ...await _db.dump(),
      };

  Future<void> importData(Map<String, dynamic> data) async {
    if (data['app'] != 'estante' ||
        data['items'] is! List ||
        data['volumes'] is! List) {
      throw const FormatException('Arquivo não é um backup da Estante');
    }
    await _db.restore(data);
    await load();
  }

  static const _palette = [
    0xFF3A4A7A, 0xFFA23B2E, 0xFF3D3B36, 0xFF5A2E3A, 0xFF1F6B5C,
    0xFF4F6B8A, 0xFF7A6A4F, 0xFF3F5A3A, 0xFF9A6A2E, 0xFF5B4B8A,
  ];

  /// Cor da "capa" gerada a partir do título, sempre a mesma pra cada série.
  static int colorFor(String title) {
    var h = 0;
    for (final c in title.toLowerCase().codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return _palette[h % _palette.length];
  }
}
