import 'dart:convert';

import 'package:estante/catalog.dart';
import 'package:estante/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> media(int id, String romaji,
        {String? english, int? volumes, String status = 'FINISHED'}) =>
    {
      'id': id,
      'title': {'romaji': romaji, 'english': english},
      'volumes': volumes,
      'status': status,
      'startDate': {'year': 2018},
      'coverImage': {'large': 'https://anilist/$id.jpg'},
    };

void main() {
  group('AniList', () {
    test('busca devolve séries com volumes e capa', () async {
      late Map<String, dynamic> sent;
      final anilist = AniList(
        client: MockClient((req) async {
          sent = jsonDecode(req.body) as Map<String, dynamic>;
          return jsonRes({
            'data': {
              'Page': {
                'media': [
                  media(1, 'Jujutsu Kaisen', english: 'JUJUTSU KAISEN', volumes: 30),
                  media(2, 'Jujutsu Kaisen 0', volumes: 1),
                ]
              }
            }
          });
        }),
      );
      final r = await anilist.search('  jujutsu ');
      expect((sent['variables'] as Map)['q'], 'jujutsu');
      expect(r, hasLength(2));
      expect(r.first.title, 'Jujutsu Kaisen');
      expect(r.first.altTitle, 'JUJUTSU KAISEN');
      expect(r.first.volumes, 30);
      expect(r.first.year, 2018);
      expect(r.first.coverUrl, 'https://anilist/1.jpg');
      expect(r.first.summary, '30 volumes · 2018');
      expect(r[1].altTitle, isNull);
    });

    test('usa o título em inglês quando não há romaji', () async {
      final anilist = AniList(
        client: MockClient((_) async => jsonRes({
              'data': {
                'Page': {
                  'media': [
                    {'id': 9, 'title': {'english': 'Only English'}}
                  ]
                }
              }
            })),
      );
      final r = await anilist.search('only');
      expect(r.single.title, 'Only English');
      expect(r.single.altTitle, isNull);
      expect(r.single.summary, 'Em lançamento');
    });

    test('busca curta não chama a API', () async {
      var calls = 0;
      final anilist = AniList(client: MockClient((_) async {
        calls++;
        return jsonRes({});
      }));
      expect(await anilist.search('a'), isEmpty);
      expect(calls, 0);
    });

    test('erro HTTP ou de rede devolve lista vazia', () async {
      expect(
          await AniList(client: MockClient((_) async => http.Response('', 429)))
              .search('naruto'),
          isEmpty);
      expect(
          await AniList(
                  client: MockClient((_) async => throw Exception('offline')))
              .search('naruto'),
          isEmpty);
      expect(
          await AniList(client: MockClient((_) async => jsonRes({'data': null})))
              .search('naruto'),
          isEmpty);
    });

    test('bestMatch acha a série pelo título do ISBN', () {
      final results = [
        const CatalogSeries(anilistId: 1, title: 'Boruto'),
        const CatalogSeries(
            anilistId: 2, title: 'Shingeki no Kyojin', altTitle: 'Attack on Titan'),
        const CatalogSeries(anilistId: 3, title: 'Jujutsu Kaisen'),
      ];
      expect(AniList.bestMatch('Jujutsu Kaisen - Batalha de Feiticeiros', results)
          ?.anilistId, 3);
      expect(AniList.bestMatch('Attack on Titan', results)?.anilistId, 2);
      expect(AniList.bestMatch('Dom Casmurro', results), isNull);
    });
  });

  group('CatalogSeries', () {
    test('resumo de série em lançamento com volumes', () {
      const s = CatalogSeries(
          anilistId: 1, title: 'X', volumes: 12, status: 'RELEASING', year: 2020);
      expect(s.isReleasing, isTrue);
      expect(s.summary, '12 volumes · Em lançamento · 2020');
    });
  });

  group('MangaDex', () {
    test('findId pega o primeiro resultado', () async {
      late Uri asked;
      final md = MangaDex(client: MockClient((req) async {
        asked = req.url;
        return jsonRes({
          'data': [
            {'id': 'abc'},
            {'id': 'def'}
          ]
        });
      }));
      expect(await md.findId('Berserk'), 'abc');
      expect(asked.path, '/manga');
      expect(asked.queryParameters['title'], 'Berserk');
    });

    test('findId sem resultado devolve null', () async {
      final md = MangaDex(client: MockClient((_) async => jsonRes({'data': []})));
      expect(await md.findId('nada'), isNull);
    });

    test('erros viram CatalogException', () async {
      final status =
          MangaDex(client: MockClient((_) async => http.Response('', 503)));
      await expectLater(status.findId('x'), throwsA(isA<CatalogException>()));
      final offline = MangaDex(
          client: MockClient((_) async => throw Exception('sem internet')));
      await expectLater(
          offline.volumeCovers('id'), throwsA(isA<CatalogException>()));
      expect(CatalogException('x').toString(), contains('x'));
    });

    test('capas por volume: prefere pt-br, depois japonesa, e pagina', () async {
      Map<String, dynamic> cover(Object? vol, String file, String locale) => {
            'attributes': {'volume': vol, 'fileName': file, 'locale': locale}
          };
      final pages = <int, Map<String, dynamic>>{
        0: {
          'total': 6,
          'data': [
            cover('1', 'en1.jpg', 'en'),
            cover('1', 'ja1.jpg', 'ja'),
            cover('2', 'ja2.jpg', 'ja'),
            cover('2', 'br2.jpg', 'pt-br'),
          ]
        },
        100: {
          'total': 6,
          'data': [
            cover('3', 'en3.jpg', 'en'),
            cover(null, 'sem-volume.jpg', 'ja'),
          ]
        },
      };
      final md = MangaDex(client: MockClient((req) async {
        final offset = int.parse(req.url.queryParameters['offset']!);
        // Força a segunda página reportando total maior que o limite.
        final page = pages[offset]!;
        return jsonRes({...page, 'total': 150});
      }));
      final covers = await md.volumeCovers('m1');
      const base = 'https://uploads.mangadex.org/covers/m1/';
      expect(covers, {
        1: '${base}ja1.jpg.256.jpg',
        2: '${base}br2.jpg.256.jpg',
        3: '${base}en3.jpg.256.jpg',
      });
    });
  });
}
