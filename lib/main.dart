import 'package:flutter/material.dart';

import 'db.dart';
import 'screens/shelf_screen.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = LibraryStore(await LibraryDb.open());
  await store.load();
  runApp(EstanteApp(store: store));
}

class EstanteApp extends StatelessWidget {
  const EstanteApp({super.key, required this.store});
  final LibraryStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Estante',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: ShelfScreen(store: store),
    );
  }
}
