import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Erro de rede ou resposta inesperada de um catálogo.
class CatalogException implements Exception {
  CatalogException(this.message);
  final String message;
  @override
  String toString() => 'CatalogException: $message';
}

/// Busca de séries por nome na AniList (grátis, sem chave).
class AniList {
  AniList({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const _query = r'''
query ($q: String) {
  Page(perPage: 10) {
    media(search: $q, type: MANGA, format_in: [MANGA, ONE_SHOT], sort: [SEARCH_MATCH, POPULARITY_DESC]) {
      id
      title { romaji english }
      volumes
      status
      startDate { year }
      coverImage { large }
    }
  }
}''';

  /// Retorna lista vazia em caso de erro (sugestões não podem travar o app).
  Future<List<CatalogSeries>> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    try {
      final r = await _client
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'query': _query,
              'variables': {'q': q},
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return const [];
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final media = (((j['data'] as Map?)?['Page'] as Map?)?['media'] as List?) ??
          const [];
      return [
        for (final m in media.cast<Map<String, dynamic>>()) _parse(m),
      ];
    } catch (_) {
      return const [];
    }
  }

  static CatalogSeries _parse(Map<String, dynamic> m) {
    final t = m['title'] as Map<String, dynamic>? ?? const {};
    final romaji = t['romaji'] as String?;
    final english = t['english'] as String?;
    // No Brasil as editoras costumam manter o título romanizado.
    final title = romaji ?? english ?? '?';
    return CatalogSeries(
      anilistId: m['id'] as int,
      title: title,
      altTitle: english != null && english != title ? english : null,
      volumes: m['volumes'] as int?,
      status: m['status'] as String?,
      year: (m['startDate'] as Map?)?['year'] as int?,
      coverUrl: (m['coverImage'] as Map?)?['large'] as String?,
    );
  }

  /// Melhor resultado para um título lido do ISBN, ou null.
  static CatalogSeries? bestMatch(String title, List<CatalogSeries> results) {
    for (final r in results) {
      if (sameSeriesTitle(title, r.title) ||
          (r.altTitle != null && sameSeriesTitle(title, r.altTitle!))) {
        return r;
      }
    }
    return null;
  }
}

/// Capas por volume no MangaDex (grátis, sem chave).
class MangaDex {
  MangaDex({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const _headers = {'Accept': 'application/json'};

  Future<Map<String, dynamic>> _get(String path, Map<String, dynamic> query) async {
    final http.Response r;
    try {
      r = await _client
          .get(Uri.https('api.mangadex.org', path, query), headers: _headers)
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      throw CatalogException('$e');
    }
    if (r.statusCode != 200) {
      throw CatalogException('MangaDex respondeu ${r.statusCode}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  /// Id da série no MangaDex pelo título, ou null se não achar.
  Future<String?> findId(String title) async {
    final j = await _get('/manga', {
      'title': title,
      'limit': '5',
      'order[relevance]': 'desc',
    });
    final data = (j['data'] as List?) ?? const [];
    if (data.isEmpty) return null;
    return (data.first as Map<String, dynamic>)['id'] as String?;
  }

  /// Capa de cada volume: prefere a edição brasileira, depois a japonesa,
  /// depois qualquer outra.
  Future<Map<int, String>> volumeCovers(String mangaId) async {
    final best = <int, (int, String)>{};
    var offset = 0;
    const limit = 100;
    while (true) {
      final j = await _get('/cover', {
        'manga[]': mangaId,
        'limit': '$limit',
        'offset': '$offset',
        'order[volume]': 'asc',
      });
      final data = (j['data'] as List?) ?? const [];
      for (final c in data.cast<Map<String, dynamic>>()) {
        final a = c['attributes'] as Map<String, dynamic>? ?? const {};
        final vol = int.tryParse('${a['volume']}');
        final file = a['fileName'] as String?;
        if (vol == null || file == null) continue;
        final rank = switch (a['locale']) {
          'pt-br' => 0,
          'ja' => 1,
          _ => 2,
        };
        final current = best[vol];
        if (current == null || rank < current.$1) {
          best[vol] = (
            rank,
            'https://uploads.mangadex.org/covers/$mangaId/$file.256.jpg'
          );
        }
      }
      final total = j['total'] as int? ?? 0;
      offset += limit;
      if (data.isEmpty || offset >= total) break;
    }
    return {for (final e in best.entries) e.key: e.value.$2};
  }
}
