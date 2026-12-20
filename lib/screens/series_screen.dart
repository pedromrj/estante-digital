import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';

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
                  if (v == 'delete') _delete(item);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'range', child: Text('Marcar vários volumes')),
                  PopupMenuItem(
                      value: 'total', child: Text('Total de volumes')),
                  PopupMenuItem(value: 'delete', child: Text('Remover série')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Text(item.title,
                  style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5)),
              const SizedBox(height: 4),
              Text(line1, style: const TextStyle(fontSize: 14, color: muted)),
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
                crossAxisCount: 6,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final n in numbers)
                    _VolumeBox(
                      number: n,
                      owned: item.has(n),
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
  const _VolumeBox(
      {required this.number, required this.owned, required this.onTap});
  final int number;
  final bool owned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: owned,
      label: owned ? 'Tenho o volume $number' : 'Falta o volume $number',
      excludeSemantics: true,
      child: Material(
        color: owned ? ink : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: owned ? ink : outline, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Center(
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: owned ? Colors.white : muted,
              ),
            ),
          ),
        ),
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
