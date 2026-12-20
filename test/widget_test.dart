import 'package:estante/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatRanges agrupa volumes seguidos', () {
    expect(formatRanges([13, 15, 16, 17, 30]), '13, 15–17, 30');
    expect(formatRanges([]), '');
  });

  test('missing considera o total da série', () {
    final item = Item(
      id: 1,
      kind: ItemKind.manga,
      title: 'Teste',
      total: 5,
      color: 0,
      volumes: {1: null, 2: null, 4: null},
    );
    expect(item.missing, [3, 5]);
    expect(item.isComplete, false);
  });
}
