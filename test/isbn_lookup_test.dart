import 'dart:convert';

import 'package:estante/isbn_lookup.dart';
import 'package:estante/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Cliente falso: responde BrasilAPI e Google Books conforme os mapas.
IsbnLookup fake({Object? brasil, Object? google}) {
  return IsbnLookup(
    client: MockClient((req) async {
      if (req.url.host == 'brasilapi.com.br') {
        return brasil == null ? http.Response('', 404) : jsonRes(brasil);
      }
      if (req.url.host == 'www.googleapis.com') {
        return google == null ? http.Response('', 500) : jsonRes(google);
      }
      return http.Response('', 404);
    }),
  );
}

void main() {
  group('ISBN', () {
    test('reconhece ISBN-13 e ISBN-10', () {
      expect(IsbnLookup.looksLikeIsbn('978-65-5512-345-6'), isTrue);
      expect(IsbnLookup.looksLikeIsbn('85-359-0277-X'), isTrue);
      expect(IsbnLookup.looksLikeIsbn('12345'), isFalse);
      expect(IsbnLookup.looksLikeIsbn('Berserk'), isFalse);
    });

    test('limpa traços e espaços', () {
      expect(IsbnLookup.clean('978-65 5512 345-6'), '9786555123456');
      expect(IsbnLookup.clean('85-359-0277-x'), '853590277X');
    });
  });

  group('lookup', () {
    test('BrasilAPI: "Vol. 15" vira mangá volume 15', () async {
      final d = await fake(brasil: {
        'title': 'Jujutsu Kaisen Vol. 15',
        'authors': ['Gege Akutami'],
        'publisher': 'Panini',
        'cover_url': 'https://exemplo.com/jjk15.jpg',
      }).lookup('978-65-5512-345-6');
      expect(d, isNotNull);
      expect(d!.kind, ItemKind.manga);
      expect(d.title, 'Jujutsu Kaisen');
      expect(d.from, 15);
      expect(d.to, 15);
      expect(d.publisher, 'Panini');
      expect(d.author, 'Gege Akutami');
      expect(d.isbn, '9786555123456');
      expect(d.coverUrl, 'https://exemplo.com/jjk15.jpg');
    });

    test('número no fim do título: "Berserk - 20"', () async {
      final d = await fake(brasil: {'title': 'Berserk - 20'}).lookup('9786555123456');
      expect(d!.kind, ItemKind.manga);
      expect(d.title, 'Berserk');
      expect(d.from, 20);
    });

    test('volume no subtítulo', () async {
      final d = await fake(brasil: {
        'title': 'Vagabond',
        'subtitle': 'Volume 3',
      }).lookup('9786555123456');
      expect(d!.kind, ItemKind.manga);
      expect(d.title, 'Vagabond');
      expect(d.from, 3);
    });

    test('sem número vira livro', () async {
      final d = await fake(brasil: {
        'title': 'Dom Casmurro',
        'authors': ['Machado de Assis'],
      }).lookup('9788535902778');
      expect(d!.kind, ItemKind.book);
      expect(d.title, 'Dom Casmurro');
      expect(d.from, isNull);
      expect(d.author, 'Machado de Assis');
    });

    test('cai no Google Books quando a BrasilAPI não acha', () async {
      final d = await fake(google: {
        'items': [
          {
            'volumeInfo': {
              'title': 'Chainsaw Man, Vol. 9',
              'publisher': 'Panini',
              'imageLinks': {'thumbnail': 'http://books.google.com/x.jpg'},
            }
          }
        ]
      }).lookup('9786555123456');
      expect(d!.title, 'Chainsaw Man');
      expect(d.from, 9);
      expect(d.publisher, 'Panini');
      expect(d.coverUrl, 'https://books.google.com/x.jpg');
    });

    test('sem capa nas APIs usa a Open Library', () async {
      final d = await fake(brasil: {'title': 'Berserk - 1'}).lookup('9786555123456');
      expect(d!.coverUrl,
          'https://covers.openlibrary.org/b/isbn/9786555123456-M.jpg?default=false');
    });

    test('Google Books sem itens retorna null', () async {
      expect(await fake(google: {'totalItems': 0}).lookup('9786555123456'),
          isNull);
    });

    test('nenhuma fonte encontra: null', () async {
      expect(await fake().lookup('9786555123456'), isNull);
    });

    test('título vazio é ignorado', () async {
      expect(await fake(brasil: {'title': '  '}).lookup('9786555123456'),
          isNull);
    });

    test('erro de rede não quebra: null', () async {
      final lookup = IsbnLookup(
        client: MockClient((_) async => throw Exception('sem internet')),
      );
      expect(await lookup.lookup('9786555123456'), isNull);
    });
  });
}
