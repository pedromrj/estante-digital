import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Busca dados de um ISBN: primeiro na BrasilAPI (boa para edições
/// nacionais), depois no Google Books. Retorna um Draft pré-preenchido
/// ou null se nada foi encontrado.
class IsbnLookup {
  IsbnLookup({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static bool looksLikeIsbn(String s) {
    final d = s.replaceAll(RegExp(r'[^0-9Xx]'), '');
    return d.length == 10 || d.length == 13;
  }

  static String clean(String s) =>
      s.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

  Future<Draft?> lookup(String rawIsbn) async {
    final isbn = clean(rawIsbn);
    final fromBrasil = await _brasilApi(isbn);
    final d = fromBrasil ?? await _googleBooks(isbn);
    if (d == null) return null;
    d.isbn = isbn;
    // Sem capa nas APIs: tenta a Open Library (404 vira capa de cor no app).
    d.coverUrl ??=
        'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false';
    return d;
  }

  Future<Draft?> _brasilApi(String isbn) async {
    try {
      final r = await _client
          .get(Uri.parse('https://brasilapi.com.br/api/isbn/v1/$isbn'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return _toDraft(
        title: j['title'] as String?,
        subtitle: j['subtitle'] as String?,
        authors: (j['authors'] as List?)?.cast<String>(),
        publisher: j['publisher'] as String?,
        cover: j['cover_url'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Draft?> _googleBooks(String isbn) async {
    try {
      final r = await _client
          .get(Uri.parse(
              'https://www.googleapis.com/books/v1/volumes?q=isbn:$isbn'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final items = j['items'] as List?;
      if (items == null || items.isEmpty) return null;
      final info = (items.first as Map<String, dynamic>)['volumeInfo']
          as Map<String, dynamic>;
      return _toDraft(
        title: info['title'] as String?,
        subtitle: info['subtitle'] as String?,
        authors: (info['authors'] as List?)?.cast<String>(),
        publisher: info['publisher'] as String?,
        cover: ((info['imageLinks'] as Map?)?['thumbnail'] as String?)
            ?.replaceFirst('http://', 'https://'),
      );
    } catch (_) {
      return null;
    }
  }

  static final _volRe = RegExp(
    r'(?:\bvol(?:ume)?\.?|\bn[º°o]\.?|#|\bedi[çc][ãa]o)\s*(\d{1,3})\b',
    caseSensitive: false,
  );
  static final _trailingNumRe = RegExp(r'[\s\-–:,]+(\d{1,3})\s*$');

  /// Tenta separar "Jujutsu Kaisen Vol. 15" em série + número.
  /// Se achar número, assume mangá; senão, livro.
  static Draft? _toDraft({
    String? title,
    String? subtitle,
    List<String>? authors,
    String? publisher,
    String? cover,
  }) {
    if (title == null || title.trim().isEmpty) return null;
    var full = title.trim();
    int? vol;

    var m = _volRe.firstMatch(full);
    if (m != null) {
      vol = int.tryParse(m.group(1)!);
      full = full.replaceRange(m.start, m.end, ' ');
    } else {
      m = _trailingNumRe.firstMatch(full);
      if (m != null) {
        vol = int.tryParse(m.group(1)!);
        full = full.substring(0, m.start);
      } else if (subtitle != null) {
        final sm = _volRe.firstMatch(subtitle);
        if (sm != null) vol = int.tryParse(sm.group(1)!);
      }
    }

    final series = full
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s\-–:,]+|[\s\-–:,]+$'), '')
        .trim();

    return Draft(
      kind: vol != null ? ItemKind.manga : ItemKind.book,
      title: series.isEmpty ? title.trim() : series,
      publisher: publisher ?? '',
      author: (authors ?? []).join(', '),
      from: vol,
      to: vol,
      coverUrl: cover,
    );
  }
}
