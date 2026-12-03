import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/injection/injection.dart';
import '../../services/apk_update_service.dart';

/// Solo en la PWA y solo en Android: al iniciar recuerda que existe la APK y
/// ofrece descargar la ultima version. En iPhone y en la APK no hace nada.
class ApkInstallPrompt extends StatefulWidget {
  const ApkInstallPrompt({required this.child, super.key});

  final Widget child;

  @override
  State<ApkInstallPrompt> createState() => _ApkInstallPromptState();
}

class _ApkInstallPromptState extends State<ApkInstallPrompt> {
  static bool _shownThisSession = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_shownThisSession) {
      _shownThisSession = true;
      unawaited(_prompt());
    }
  }

  Future<void> _prompt() async {
    ApkUpdateInfo? info;
    try {
      info = await sl<ApkUpdateService>().fetchLatestInfo();
    } on Object {
      info = null;
    }
    if (info == null || !mounted) return;
    final latest = info;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.android_rounded, size: 36),
        title: const Text('Descarga la app para Android'),
        content: Text(
          'La APK funciona mejor: escaneo de productos, modo sin conexion y '
          'notificaciones.\nUltima version: ${latest.version}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Ahora no'),
          ),
          FilledButton.icon(
            onPressed: () {
              unawaited(
                launchUrl(
                  Uri.parse(latest.downloadUrl),
                  mode: LaunchMode.externalApplication,
                ),
              );
              Navigator.of(ctx).pop();
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('Descargar APK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
