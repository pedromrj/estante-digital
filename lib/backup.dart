import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'store.dart';

/// Exporta a estante para um .json e abre o menu de compartilhar
/// (Google Drive, iCloud, e-mail...). Importa um .json de volta.
class Backup {
  static Future<void> exportTo(LibraryStore store) async {
    final data = await store.exportData();
    final dir = await getTemporaryDirectory();
    final date = DateTime.now().toIso8601String().substring(0, 10);
    final file = File('${dir.path}/estante-backup-$date.json');
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(data));
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      subject: 'Backup da Estante',
    ));
  }

  /// Retorna false se a pessoa cancelou a escolha do arquivo.
  static Future<bool> importFrom(LibraryStore store) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = result?.files.single.path;
    if (path == null) return false;
    final text = await File(path).readAsString();
    final data = jsonDecode(text);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Arquivo inválido');
    }
    await store.importData(data);
    return true;
  }
}
