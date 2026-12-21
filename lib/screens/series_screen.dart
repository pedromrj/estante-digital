import 'package:flutter/material.dart';

import '../catalog.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// Uma série: os volumes em quadradinhos. Toque marca/desmarca.
class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key, required this.store, required this.itemId});
  final LibraryStore store;
  final int itemId;

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  bool _onlyMissing = false;
  final _mangadex = MangaDex();

  @override
  void initState() {
    super.initState();
    // Busca as capas dos volumes em segundo plano (só na primeira vez).
    widget.store.ensureVolumeCovers(widget.itemId, _mangadex);
  }

  Future<void> _markRange(Item item) async {
    final fromCtl = TextEditingController(text: '1');
    final toCtl = TextEditingController(
        text: '${item.gridSize > 0 ? item.gridSize : 1}');
    var owned = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Marcar vários volumes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Tenho')),
                  ButtonSegment(value: false, label: Text('Não tenho')),
                ],
                selected: {owned},
                onSelectionChanged: (s) => setD(() => owned = s.first),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: fromCtl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Do vol.'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: toCtl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Ao vol.'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Aplicar')),
          ],
        ),
      ),
    );
    final from = int.tryParse(fromCtl.text);
    final to = int.tryParse(toCtl.text);
    if (ok == true && from != null && to != null && from > 0 && to > 0) {
      await widget.store.setRange(
          item.id, from < to ? from : to, from < to ? to : from, owned);
    }
  }

  Future<void> _editTotal(Item item) async {
    final ctl = TextEditingController(text: item.total?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Total de volumes'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              hintText: 'Deixe vazio se ainda está saindo'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      final n = int.tryParse(ctl.text);
      await widget.store.setTotal(item.id, n != null && n > 0 ? n : null);
    }
  }

  Future<void> _delete(Item item) async {
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remover "${item.title}"?'),
        content: const Text('Todos os volumes marcados serão apagados.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remover')),
        ],
      ),
    );
    if (ok == true) {
      navigator.pop();
      await widget.store.delete(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final item = widget.store.byId(widget.itemId);
        if (item == null) return const Scaffold();
        final missing = item.missing;
        final size = item.gridSize;
        final numbers = [
          for (var n = 1; n <= size; n++)
            if (!_onlyMissing || !item.has(n)) n,
        ];
        final covers = item.hasVolumeCovers;
        final progress = size == 0 ? 0.0 : item.ownedCount / size;
        final line1 = [
          if (item.publisher?.isNotEmpty ?? false) item.publisher!,
          item.total != null
              ? '${item.ownedCount} de ${item.total} volumes'
              : '${item.ownedCount} volumes · total não definido',
        ].join(' · ');

        return Scaffold(
          appBar: AppBar(
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) {
                  if (v == 'range') _markRange(item);
                  if (v == 'total') _editTotal(item);
                  if (v == 'covers') {
                    widget.store
                        .ensureVolumeCovers(item.id, _mangadex, force: true);
                  }
                  if (v == 'delete') _delete(item);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'range', child: Text('Marcar vários volumes')),
                  PopupMenuItem(
                      value: 'total', child: Text('Total de volumes')),
                  PopupMenuItem(
                      value: 'covers', child: Text('Atualizar capas')),
                  PopupMenuItem(value: 'delete', child: Text('Remover série')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (item.displayCover != null) ...[
                    SizedBox(
                        width: 64, height: 96, child: ItemCover(item: item)),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title,
                            style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5)),
                        const SizedBox(height: 4),
                        Text(line1,
                            style:
                                const TextStyle(fontSize: 14, color: muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: line,
                  color: ink,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                    color: fill, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      missing.isEmpty
                          ? (item.total != null ? 'COLEÇÃO' : 'ATÉ AGORA')
                          : 'FALTAM ${missing.length}',
                      style: sectionLabel.copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      missing.isEmpty
                          ? (item.total != null
                              ? 'Completa'
                              : 'Nenhum buraco na coleção')
                          : 'Vol. ${formatRanges(missing)}',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Pill(
                      label: 'Todos',
                      selected: !_onlyMissing,
                      onTap: () => setState(() => _onlyMissing = false)),
                  const SizedBox(width: 8),
                  _Pill(
                      label: 'Só os que faltam',
                      selected: _onlyMissing,
                      onTap: () => setState(() => _onlyMissing = true)),
                ],
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: covers ? 4 : 6,
                mainAxisSpacing: covers ? 12 : 8,
                crossAxisSpacing: 8,
                childAspectRatio: covers ? 2 / 3 : 1,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final n in numbers)
                    _VolumeBox(
                      number: n,
                      owned: item.has(n),
                      cover: covers ? item.coverFor(n) : null,
                      showCovers: covers,
                      onTap: () => widget.store.toggleVolume(item.id, n),
                    ),
                  if (!_onlyMissing && item.total == null)
                    _AddBox(
                      onTap: () =>
                          widget.store.toggleVolume(item.id, size + 1),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                size == 0
                    ? 'Defina o total de volumes no menu ⋯ ou toque no + '
                        'para marcar o primeiro.'
                    : 'Toque num volume para marcar ou desmarcar',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? ink : Colors.white,
        foregroundColor: selected ? Colors.white : ink,
        side: BorderSide(color: selected ? ink : outline),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 40),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}

class _VolumeBox extends StatelessWidget {
  const _VolumeBox({
    required this.number,
    required this.owned,
    required this.onTap,
    this.cover,
    this.showCovers = false,
  });
  final int number;
  final bool owned;
  final VoidCallback onTap;
  final String? cover;
  final bool showCovers;

  @override
  Widget build(BuildContext context) {
    final numbered = Material(
      color: owned ? ink : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: owned ? ink : outline, width: 1.5),
      ),
      child: Center(
        child: Text(
          '$number',
          style: TextStyle(
            fontSize: showCovers ? 18 : 15,
            fontWeight: FontWeight.w600,
            color: owned ? Colors.white : muted,
          ),
        ),
      ),
    );

    Widget child = numbered;
    if (showCovers) {
      Widget image = NetCover(url: cover, fallback: numbered, radius: 8);
      if (!owned && cover != null) {
        // Volume que falta: capa apagada.
        image = Opacity(
          opacity: 0.35,
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix(<double>[
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: image,
          ),
        );
      }
      child = Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (cover != null)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: owned ? ink : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: owned ? ink : outline),
                ),
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: owned ? Colors.white : ink,
                  ),
                ),
              ),
            ),
          if (owned && cover != null)
            const Positioned(
              right: 4,
              top: 4,
              child: CircleAvatar(
                radius: 10,
                backgroundColor: ok,
                child: Icon(Icons.check, size: 14, color: Colors.white),
              ),
            ),
        ],
      );
    }

    return Semantics(
      button: true,
      toggled: owned,
      label: owned ? 'Tenho o volume $number' : 'Falta o volume $number',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _AddBox extends StatelessWidget {
  const _AddBox({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: const Center(
          child: Icon(Icons.add, color: muted, semanticLabel: 'Próximo volume'),
        ),
      ),
    );
  }
}
