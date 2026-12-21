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
    this.cover,
    this.anilistId,
    this.mangadexId,
    this.coversFetched = false,
    Map<int, String?>? volumes,
    Map<int, String>? ownedCovers,
    Map<int, String>? catalogCovers,
  })  : volumes = volumes ?? {},
        ownedCovers = ownedCovers ?? {},
        catalogCovers = catalogCovers ?? {};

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

  /// Capa da série (catálogo) ou do livro (ISBN).
  final String? cover;
  final int? anilistId;
  final String? mangadexId;

  /// Já buscou as capas dos volumes no MangaDex.
  final bool coversFetched;

  /// Volumes que você tem: número → ISBN (se veio do scanner).
  final Map<int, String?> volumes;

  /// Capas vindas do ISBN dos volumes escaneados (edição brasileira).
  final Map<int, String> ownedCovers;

  /// Capas do MangaDex por volume (brasileira se houver, senão japonesa).
  final Map<int, String> catalogCovers;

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

  /// Capa de um volume: a do ISBN escaneado, senão a do catálogo.
  String? coverFor(int n) => ownedCovers[n] ?? catalogCovers[n];

  bool get hasVolumeCovers =>
      ownedCovers.isNotEmpty || catalogCovers.isNotEmpty;

  /// Capa mostrada na estante.
  String? get displayCover {
    if (cover != null) return cover;
    final nums = {...ownedCovers.keys, ...catalogCovers.keys}.toList()..sort();
    return nums.isEmpty ? null : coverFor(nums.first);
  }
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
    this.coverUrl,
    this.seriesCover,
    this.anilistId,
  });

  ItemKind kind;
  String title;
  String publisher;
  String author;
  int? from;
  int? to;
  int? total;
  String? isbn;

  /// Capa do volume (ou do livro) vinda do ISBN.
  String? coverUrl;

  /// Capa da série vinda do catálogo.
  String? seriesCover;
  int? anilistId;
}

/// Uma série encontrada no catálogo (AniList).
class CatalogSeries {
  const CatalogSeries({
    required this.anilistId,
    required this.title,
    this.altTitle,
    this.volumes,
    this.status,
    this.year,
    this.coverUrl,
  });

  final int anilistId;
  final String title;
  final String? altTitle;
  final int? volumes;
  final String? status;
  final int? year;
  final String? coverUrl;

  bool get isReleasing => status == 'RELEASING' || status == 'HIATUS';

  String get summary {
    final parts = <String>[
      if (volumes != null) '$volumes volumes',
      if (volumes == null || isReleasing) 'Em lançamento',
      if (year != null) '$year',
    ];
    return parts.join(' · ');
  }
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

/// Normaliza um título para comparar ("Jujutsu Kaisen!" == "jujutsu kaisen").
String normalizeTitle(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ú]+'), ' ').trim();

/// Mesma série? Igual, ou um título começa com o outro
/// ("Jujutsu Kaisen - Batalha de Feiticeiros" ~ "Jujutsu Kaisen").
bool sameSeriesTitle(String a, String b) {
  final x = normalizeTitle(a);
  final y = normalizeTitle(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final shorter = x.length < y.length ? x : y;
  final longer = x.length < y.length ? y : x;
  return shorter.length >= 5 && longer.startsWith('$shorter ');
}
