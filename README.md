# Estante

App em Flutter para controlar os mangás e livros físicos que você tem, incluindo quais volumes de cada série. A ideia é ser objetivo: abriu, já vê a estante.

## O que tem

- **Estante:** grade de séries com "tenho / total" e quantos faltam, mais a lista de livros avulsos, com busca.
- **Série:** volumes em quadradinhos. Um toque marca ou desmarca. No topo aparece o que falta (ex.: "Vol. 13, 15–30") e o filtro "Só os que faltam". O menu ⋯ marca vários volumes de uma vez, define o total e remove a série.
- **Adicionar:**
  - Scanner de código de barras (ISBN). Busca os dados na BrasilAPI e, se não achar, no Google Books, e tenta separar série e número do volume.
  - Modo "escanear vários seguidos", pra quando chega uma pilha de compras.
  - Busca por título ou ISBN digitado.
  - Cadastro manual, com intervalo de volumes (ex.: do 1 ao 20) pra montar a estante inicial rápido.
- **Catálogo e capas:**
  - Ao digitar o nome, sugestões da AniList com capa e total de volumes (ex.: Jujutsu Kaisen · 30 volumes).
  - Capas de cada volume pelo MangaDex: prefere a edição brasileira, depois a japonesa.
  - Volume escaneado usa a capa do ISBN (BrasilAPI, Google Books ou Open Library), que vence a do catálogo.
- **Dados locais:** SQLite no aparelho, funciona offline.
- **Backup:** menu ⋯ na estante → *Exportar backup* gera um `.json` e abre o compartilhar do sistema (salve no Drive, iCloud etc.). *Importar backup* restaura a partir desse arquivo.

## Rodando pela primeira vez

O repositório tem só o código do app (`lib/`) e o `pubspec.yaml`. As pastas de plataforma são geradas pelo Flutter:

```bash
flutter create . --org com.pedromrj --project-name estante --platforms android,ios
flutter pub get
flutter run
```

O `flutter create .` não sobrescreve os arquivos que já existem.

### Ajustes depois do `flutter create`

**Android** (`android/app/src/main/AndroidManifest.xml`), antes de `<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.CAMERA" />
```

Se o build reclamar de versão mínima, coloque `minSdk = 21` (ou maior) em `android/app/build.gradle(.kts)`.

**iOS** (`ios/Runner/Info.plist`), dentro do `<dict>`:

```xml
<key>NSCameraUsageDescription</key>
<string>A câmera é usada para ler o código de barras dos livros e mangás.</string>
```

E em `ios/Podfile`, `platform :ios, '15.5'` (ou maior), por causa do scanner.

## Estrutura

```
lib/
  main.dart            inicialização
  theme.dart           cores e estilo
  models.dart          Item (mangá ou livro), Draft, formatRanges
  db.dart              SQLite (tabelas items e volumes)
  store.dart           estado da estante (ChangeNotifier)
  isbn_lookup.dart     BrasilAPI → Google Books (+ capa)
  catalog.dart         AniList (busca/total) e MangaDex (capas por volume)
  widgets.dart         capas com cache
  backup.dart          exportar/importar .json
  screens/
    shelf_screen.dart   estante
    series_screen.dart  volumes de uma série
    add_screen.dart     scanner, busca, cadastro manual
    draft_sheet.dart    formulário de confirmação
```

## Próximos passos

- Sincronização na nuvem com login (ex.: Supabase), usando o mesmo formato do backup.
- Base própria de edições brasileiras (Panini, JBC, NewPOP) com total de volumes.
