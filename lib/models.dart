enum ItemKind { manga, book }

/// Um mangá (série com volumes) ou um livro avulso.
class Item {
  Item({
    required this.id,
    required this.kind,
    required this.title,
    this.author,
    this.publisher,
    this.total,
    this.isbn,
    required this.color,
    Map<int, String?>? volumes,
  }) : volumes = volumes ?? {};

  final int id;
  final ItemKind kind;
  final String title;
  final String? author;
  final String? publisher;

  /// Total de volumes da série (null = desconhecido ou em lançamento).
  final int? total;

  /// ISBN de um livro avulso. Mangás guardam o ISBN em cada volume.
  final String? isbn;
  final int color;

  /// Volumes que você tem: número → ISBN (se veio do scanner).
  final Map<int, String?> volumes;

  int get ownedCount => volumes.length;

  /// Quantos quadradinhos mostrar na grade da série.
  int get gridSize {
    var m = total ?? 0;
    for (final n in volumes.keys) {
      if (n > m) m = n;
    }
    return m;
  }

  List<int> get missing => [
        for (var i = 1; i <= gridSize; i++)
          if (!volumes.containsKey(i)) i,
      ];

  bool get isComplete => total != null && missing.isEmpty && ownedCount > 0;

  bool has(int n) => volumes.containsKey(n);
}

/// Dados preenchidos no formulário de adicionar (scanner, busca ou manual).
class Draft {
  Draft({
    this.kind = ItemKind.manga,
    this.title = '',
    this.publisher = '',
    this.author = '',
    this.from,
    this.to,
    this.total,
    this.isbn,
  });

  ItemKind kind;
  String title;
  String publisher;
  String author;
  int? from;
  int? to;
  int? total;
  String? isbn;
}

/// Transforma [3, 4, 5, 9] em "3–5, 9".
String formatRanges(List<int> nums) {
  if (nums.isEmpty) return '';
  final parts = <String>[];
  var start = nums.first;
  var prev = nums.first;
  for (final n in nums.skip(1)) {
    if (n == prev + 1) {
      prev = n;
      continue;
    }
    parts.add(start == prev ? '$start' : '$start–$prev');
    start = n;
    prev = n;
  }
  parts.add(start == prev ? '$start' : '$start–$prev');
  return parts.join(', ');
}
