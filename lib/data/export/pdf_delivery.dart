import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../db/database.dart';

/// Gets a finished PDF to the user: the phone's share sheet (save to Files or
/// Drive, send on WhatsApp), or a file in a folder on Windows that is then
/// opened. Faked in tests through [pdfDeliveryProvider].
abstract class PdfDelivery {
  /// Returns a short sentence for the snack bar saying what happened.
  Future<String> deliver(Uint8List bytes, String fileName);
}

/// The folder next to the database folder where Windows exports go:
/// `D:\Personal\home_app_exports`. Same parent as the database, so one drive
/// setting covers everything.
Directory windowsSiblingFolder(String name) =>
    Directory('${Directory(AppDatabase.windowsDbDir).parent.path}\\$name');

class PlatformPdfDelivery implements PdfDelivery {
  const PlatformPdfDelivery();

  static const _channel = MethodChannel('home/share');

  @override
  Future<String> deliver(Uint8List bytes, String fileName) async {
    if (Platform.isAndroid) {
      final dir = Directory('${(await getTemporaryDirectory()).path}/shared');
      await dir.create(recursive: true);
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      await _channel.invokeMethod<void>('sharePdf', {'path': file.path});
      return 'Choose where to save or send the list';
    }
    final dir = Platform.isWindows
        ? windowsSiblingFolder('home_app_exports')
        : await getApplicationDocumentsDirectory();
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    if (Platform.isWindows) {
      // Opens in the PDF viewer the user has set up.
      await Process.run('cmd', ['/c', 'start', '', file.path]);
    }
    return 'Saved to ${file.path}';
  }
}

final pdfDeliveryProvider = Provider<PdfDelivery>(
  (ref) => const PlatformPdfDelivery(),
);
