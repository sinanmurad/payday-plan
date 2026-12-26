import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Yedek dosyası telefonun kendi paylaşım menüsü ve dosya seçicisiyle taşınır;
/// uygulama hiçbir yere göndermez.
abstract class BackupFiles {
  Future<void> save(String name, String text, Rect origin);

  /// Kişinin seçtiği yazıyı telefonun paylaşım menüsüne verir.
  Future<void> shareText(String text, Rect origin);

  /// null: vazgeçildi.
  Future<String?> pick();
}

class DeviceBackupFiles implements BackupFiles {
  /// Gerçek bir yedek bunun çok altındadır.
  static const _maxBytes = 5 * 1024 * 1024;

  @override
  Future<void> save(String name, String text, Rect origin) async {
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(utf8.encode(text),
            mimeType: 'application/json', name: name),
      ],
      fileNameOverrides: [name],
      sharePositionOrigin: origin,
    ));
  }

  @override
  Future<void> shareText(String text, Rect origin) => SharePlus.instance
      .share(ShareParams(text: text, sharePositionOrigin: origin));

  @override
  Future<String?> pick() async {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Saldovero',
        extensions: ['json'],
        mimeTypes: ['application/json'],
        uniformTypeIdentifiers: ['public.json'],
      ),
    ]);
    if (file == null) return null;
    if (await file.length() > _maxBytes) return '';
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }
}

/// Testte sahtesiyle değiştirilir.
BackupFiles backupFiles = DeviceBackupFiles();
