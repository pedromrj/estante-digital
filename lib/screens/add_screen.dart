import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../isbn_lookup.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'draft_sheet.dart';
import 'series_screen.dart';

/// Adicionar: scanner de código de barras, busca por título/ISBN
/// e cadastro manual (com marcação de vários volumes de uma vez).
class AddScreen extends StatefulWidget {
  const AddScreen({super.key, required this.store});
  final LibraryStore store;

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  final _scanner = MobileScannerController(
    formats: const [BarcodeFormat.ean13],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _lookup = IsbnLookup();
  final _search = TextEditingController();

  bool _busy = false;
  bool _continuous = false;
  String? _lastIsbn;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _scanner.dispose();
    _search.dispose();
    super.dispose();
  }

  void _toast(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  void _onDetect(BarcodeCapture capture) {
    if (_busy || capture.barcodes.isEmpty) return;
    final raw = capture.barcodes.first.rawValue;
    if (raw == null || !IsbnLookup.looksLikeIsbn(raw)) return;
    final isbn = IsbnLookup.clean(raw);
    // Evita ler o mesmo código de novo logo em seguida.
    final now = DateTime.now();
    if (isbn == _lastIsbn && now.difference(_lastAt).inSeconds < 4) return;
    _lastIsbn = isbn;
    _lastAt = now;
    _handleIsbn(isbn);
  }

  Future<void> _handleIsbn(String isbn) async {
    setState(() => _busy = true);
    try {
      final owned = widget.store.describeOwnedIsbn(isbn);
      if (owned != null) {
        _toast('Já está na estante: $owned');
        return;
      }
      final found = await _lookup.lookup(isbn);
      if (!mounted) return;
      if (found == null) {
        _toast('Não encontrei esse ISBN. Preencha os dados.');
      }
      await _openDraft(found ?? Draft(isbn: isbn), fromScan: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDraft(Draft draft, {bool fromScan = false}) async {
    final result = await showDraftSheet(context, draft, fromScan: fromScan);
    if (result == null || !mounted) return;
    final id = await widget.store.saveDraft(result);
    if (!mounted) return;
    final item = widget.store.byId(id);
    final what = result.kind == ItemKind.manga && result.from != null
        ? (result.to != null && result.to != result.from
            ? '${result.title} vol. ${result.from}–${result.to}'
            : '${result.title} vol. ${result.from}')
        : result.title;
    _toast('Adicionado: $what');
    if (_continuous && fromScan) return;
    final navigator = Navigator.of(context);
    if (item != null && item.kind == ItemKind.manga) {
      navigator.pushReplacement(MaterialPageRoute(
        builder: (_) => SeriesScreen(store: widget.store, itemId: id),
      ));
    } else {
      navigator.pop();
    }
  }

  Future<void> _submitSearch(String text) async {
    final q = text.trim();
    if (q.isEmpty) return;
    if (IsbnLookup.looksLikeIsbn(q)) {
      await _handleIsbn(IsbnLookup.clean(q));
    } else {
      await _openDraft(Draft(title: q));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final matches = q.isEmpty
        ? <Item>[]
        : widget.store.items
            .where((i) => i.title.toLowerCase().contains(q))
            .take(5)
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adicionar',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 280,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(controller: _scanner, onDetect: _onDetect),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 240,
                        height: 120,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 16,
                    child: Text(
                      _busy ? 'Buscando…' : 'Aponte para o código de barras',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        shadows: [Shadow(blurRadius: 6)],
                      ),
                    ),
                  ),
                  if (_busy)
                    const Center(
                        child: CircularProgressIndicator(color: Colors.white)),
                ],
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _continuous,
            onChanged: (v) => setState(() => _continuous = v),
            title: const Text('Escanear vários seguidos'),
            subtitle: const Text('Continua na câmera depois de adicionar',
                style: TextStyle(color: muted)),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            onSubmitted: _submitSearch,
            decoration: const InputDecoration(
              hintText: 'Ou digite o título ou ISBN',
              prefixIcon: Icon(Icons.search, color: muted),
            ),
          ),
          for (final m in matches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(m.title),
              subtitle: Text(
                m.kind == ItemKind.manga
                    ? 'Já na estante · ${m.ownedCount} volumes'
                    : 'Já na estante',
                style: const TextStyle(color: muted),
              ),
              trailing: m.kind == ItemKind.manga
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: m.kind == ItemKind.manga
                  ? () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              SeriesScreen(store: widget.store, itemId: m.id),
                        ),
                      )
                  : null,
            ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => _openDraft(Draft(title: _search.text.trim())),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              foregroundColor: ink,
              side: const BorderSide(color: outline),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Cadastrar manualmente'),
          ),
          const SizedBox(height: 8),
          const Text(
            'No cadastro manual dá pra marcar vários volumes de uma vez, '
            'ex.: do 1 ao 20.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: muted),
          ),
        ],
      ),
    );
  }
}
