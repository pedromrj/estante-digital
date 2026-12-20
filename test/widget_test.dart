// Testes dos modelos. (Mantém o nome widget_test.dart para o
// `flutter create .` não gerar um teste padrão por cima.)
import 'package:estante/models.dart';
import 'package:flutter_test/flutter_test.dart';

Item manga({int? total, Map<int, String?>? volumes}) => Item(
      id: 1,
      kind: ItemKind.manga,
      title: 'Teste',
      total: total,
      color: 0,
      volumes: volumes,
    );

void main() {
  group('formatRanges', () {
    test('agrupa volumes seguidos', () {
      expect(formatRanges([13, 15, 16, 17, 30]), '13, 15–17, 30');
    });
    test('lista vazia', () => expect(formatRanges([]), ''));
    test('um só', () => expect(formatRanges([7]), '7'));
    test('tudo seguido', () => expect(formatRanges([1, 2, 3]), '1–3'));
  });

  group('Item', () {
    test('missing considera o total da série', () {
      final i = manga(total: 5, volumes: {1: null, 2: null, 4: null});
      expect(i.missing, [3, 5]);
      expect(i.ownedCount, 3);
      expect(i.gridSize, 5);
      expect(i.isComplete, isFalse);
      expect(i.has(4), isTrue);
      expect(i.has(3), isFalse);
    });

    test('sem total, a grade vai até o maior volume', () {
      final i = manga(volumes: {1: null, 3: null});
      expect(i.gridSize, 3);
      expect(i.missing, [2]);
      expect(i.isComplete, isFalse);
    });

    test('volume acima do total aumenta a grade', () {
      final i = manga(total: 2, volumes: {1: null, 2: null, 4: null});
      expect(i.gridSize, 4);
      expect(i.missing, [3]);
    });

    test('completa quando tem todos do total', () {
      final i = manga(total: 2, volumes: {1: 'a', 2: 'b'});
      expect(i.isComplete, isTrue);
    });

    test('série vazia não é completa', () {
      expect(manga(total: 0).isComplete, isFalse);
      expect(manga().gridSize, 0);
      expect(manga().volumes, isEmpty);
    });
  });

  test('Draft tem valores padrão', () {
    final d = Draft();
    expect(d.kind, ItemKind.manga);
    expect(d.title, '');
    expect(d.from, isNull);
    expect(d.isbn, isNull);
  });
}
