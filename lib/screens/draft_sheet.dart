import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Formulário de confirmação: mostra o que o scanner achou (ou campos
/// vazios no cadastro manual) e devolve o Draft editado, ou null.
Future<Draft?> showDraftSheet(BuildContext context, Draft draft,
    {bool fromScan = false}) {
  return showModalBottomSheet<Draft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => _DraftSheet(draft: draft, fromScan: fromScan),
  );
}

class _DraftSheet extends StatefulWidget {
  const _DraftSheet({required this.draft, required this.fromScan});
  final Draft draft;
  final bool fromScan;

  @override
  State<_DraftSheet> createState() => _DraftSheetState();
}

class _DraftSheetState extends State<_DraftSheet> {
  late ItemKind _kind = widget.draft.kind;
  late final _title = TextEditingController(text: widget.draft.title);
  late final _publisher = TextEditingController(text: widget.draft.publisher);
  late final _author = TextEditingController(text: widget.draft.author);
  late final _from =
      TextEditingController(text: widget.draft.from?.toString() ?? '');
  late final _to = TextEditingController(
      text: widget.draft.to != null && widget.draft.to != widget.draft.from
          ? widget.draft.to.toString()
          : '');
  late final _total =
      TextEditingController(text: widget.draft.total?.toString() ?? '');


  @override
  void dispose() {
    for (final c in [_title, _publisher, _author, _from, _to, _total]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isManga => _kind == ItemKind.manga;
  String? get _preview => widget.draft.coverUrl ?? widget.draft.seriesCover;

  bool get _valid {
    if (_title.text.trim().isEmpty) return false;
    if (_kind == ItemKind.manga) {
      final f = int.tryParse(_from.text);
      final t = _to.text.trim().isEmpty ? f : int.tryParse(_to.text);
      if (f == null || f < 1 || t == null || t < 1) return false;
    }
    return true;
  }

  void _save() {
    final from = int.tryParse(_from.text);
    final to = _to.text.trim().isEmpty ? from : int.tryParse(_to.text);
    final total = int.tryParse(_total.text);
    Navigator.pop(
      context,
      Draft(
        kind: _kind,
        title: _title.text.trim(),
        publisher: _publisher.text.trim(),
        author: _author.text.trim(),
        from: _kind == ItemKind.manga ? from : null,
        to: _kind == ItemKind.manga ? to : null,
        total: _kind == ItemKind.manga && total != null && total > 0
            ? total
            : null,
        // O ISBN e a capa só valem para um volume único ou um livro.
        isbn: (_kind == ItemKind.book || from == to) ? widget.draft.isbn : null,
        coverUrl:
            (_kind == ItemKind.book || from == to) ? widget.draft.coverUrl : null,
        seriesCover: widget.draft.seriesCover,
        anilistId: widget.draft.anilistId,
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {bool number = false, bool autofocus = false}) {
    return TextField(
      controller: c,
      autofocus: autofocus,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      textCapitalization:
          number ? TextCapitalization.none : TextCapitalization.words,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManga = _kind == ItemKind.manga;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.fromScan
                  ? (widget.draft.title.isEmpty ? 'NÃO ENCONTRADO' : 'ENCONTRADO')
                  : 'NOVO',
              style: sectionLabel.copyWith(
                  fontSize: 12,
                  color: widget.fromScan && widget.draft.title.isNotEmpty
                      ? ok
                      : muted),
            ),
            if (widget.draft.isbn != null)
              Text('ISBN ${widget.draft.isbn}',
                  style: const TextStyle(fontSize: 13, color: muted)),
            if (_preview != null) ...[
              const SizedBox(height: 12),
              Center(
                child: SizedBox(
                  width: 90,
                  height: 135,
                  child: NetCover(
                    url: _preview,
                    fallback: Container(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (_isManga && widget.draft.total != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'A série tem ${widget.draft.total} volumes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
              ),
            const SizedBox(height: 12),
            SegmentedButton<ItemKind>(
              segments: const [
                ButtonSegment(value: ItemKind.manga, label: Text('Mangá')),
                ButtonSegment(value: ItemKind.book, label: Text('Livro')),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 16),
            _field(_title, isManga ? 'Série' : 'Título',
                autofocus: !widget.fromScan && _title.text.isEmpty),
            const SizedBox(height: 12),
            if (isManga) ...[
              Row(
                children: [
                  Expanded(child: _field(_from, 'Volume', number: true)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _field(_to, 'Até o vol. (opcional)',
                          number: true)),
                ],
              ),
              const SizedBox(height: 12),
              _field(_publisher, 'Editora'),
              const SizedBox(height: 12),
              _field(_total, 'Total de volumes da série (opcional)',
                  number: true),
            ] else ...[
              _field(_author, 'Autor'),
              const SizedBox(height: 12),
              _field(_publisher, 'Editora'),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _valid ? _save : null,
              child: const Text('Adicionar à estante'),
            ),
          ],
        ),
      ),
    );
  }
}
