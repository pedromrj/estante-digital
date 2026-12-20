import 'package:flutter/material.dart';

import '../backup.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'add_screen.dart';
import 'series_screen.dart';

/// Tela inicial: a estante. Sem home, sem carrossel, só a coleção.
class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key, required this.store});
  final LibraryStore store;

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> {
  String _query = '';

  bool _matches(Item i) =>
      _query.isEmpty || i.title.toLowerCase().contains(_query.toLowerCase());

  Future<void> _menu(String action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (action == 'export') {
        await Backup.exportTo(widget.store);
      } else if (action == 'import') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Importar backup?'),
            content: const Text(
                'A estante atual será substituída pelo conteúdo do arquivo.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancelar')),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Importar')),
            ],
          ),
        );
        if (ok != true) return;
        if (await Backup.importFrom(widget.store)) {
          messenger.showSnackBar(
              const SnackBar(content: Text('Estante restaurada')));
        }
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Não deu certo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      floatingActionButton: FloatingActionButton.large(
        tooltip: 'Adicionar volume ou livro',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AddScreen(store: store)),
        ),
        child: const Icon(Icons.add, size: 32),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final mangas = store.mangas.where(_matches).toList();
            final books = store.books.where(_matches).toList();
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Estante',
                                  style: TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6)),
                              Text(
                                  '${store.mangas.length} séries · '
                                  '${store.books.length} livros',
                                  style: const TextStyle(
                                      fontSize: 14, color: muted)),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Backup',
                          icon: const Icon(Icons.more_horiz),
                          onSelected: _menu,
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'export',
                                child: Text('Exportar backup')),
                            PopupMenuItem(
                                value: 'import',
                                child: Text('Importar backup')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Buscar na estante',
                        prefixIcon: Icon(Icons.search, color: muted),
                      ),
                    ),
                  ),
                ),
                if (store.items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Sua estante está vazia.\nToque no + para escanear '
                          'ou buscar seu primeiro mangá ou livro.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted, fontSize: 15),
                        ),
                      ),
                    ),
                  ),
                if (mangas.isNotEmpty) ...[
                  const _Section('MANGÁS'),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 16,
                        childAspectRatio: 0.52,
                      ),
                      itemCount: mangas.length,
                      itemBuilder: (_, i) => _SeriesTile(
                        item: mangas[i],
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                SeriesScreen(store: store, itemId: mangas[i].id),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (books.isNotEmpty) ...[
                  const _Section('LIVROS'),
                  SliverList.builder(
                    itemCount: books.length,
                    itemBuilder: (_, i) =>
                        _BookRow(store: store, item: books[i]),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        sliver: SliverToBoxAdapter(child: Text(text, style: sectionLabel)),
      );
}

class Cover extends StatelessWidget {
  const Cover({super.key, required this.item, this.small = false});
  final Item item;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Color(item.color),
        borderRadius: BorderRadius.circular(small ? 4 : 8),
      ),
      padding: EdgeInsets.all(small ? 0 : 10),
      alignment: Alignment.bottomLeft,
      child: small
          ? null
          : Text(
              item.title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
    );
  }
}

class _SeriesTile extends StatelessWidget {
  const _SeriesTile({required this.item, required this.onTap});
  final Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final missing = item.missing.length;
    final status = item.isComplete
        ? 'Completa'
        : missing > 0
            ? 'Faltam $missing'
            : 'Em dia';
    final count = item.total != null
        ? '${item.ownedCount} / ${item.total}'
        : '${item.ownedCount} vol.';
    return Semantics(
      button: true,
      label: '${item.title}, $count, $status',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 2 / 3, child: Cover(item: item)),
            const SizedBox(height: 6),
            Text(count,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            Text(status,
                style: TextStyle(
                    fontSize: 12, color: item.isComplete ? ok : muted)),
          ],
        ),
      ),
    );
  }
}

class _BookRow extends StatelessWidget {
  const _BookRow({required this.store, required this.item});
  final LibraryStore store;
  final Item item;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: SizedBox(width: 32, height: 44, child: Cover(item: item, small: true)),
      title: Text(item.title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(
        [item.author, item.publisher]
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .join(' · '),
        style: const TextStyle(color: muted),
      ),
      shape: const Border(bottom: BorderSide(color: line)),
      onLongPress: () async {
        final del = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Remover "${item.title}"?'),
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
        if (del == true) await store.delete(item.id);
      },
    );
  }
}
