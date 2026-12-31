import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/l10n.dart';
import '../../core/table_code.dart';
import '../../widgets/async_view.dart';
import 'home_page.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  var _isDone = false;
  String? _lastRejected;

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (_isDone || value == null) continue;
      final token = TableCode.parse(value);
      if (token != null) {
        _isDone = true;
        context.pushReplacement('/t/$token');
      } else if (value != _lastRejected) {
        // The camera reports the same code many times a second.
        _lastRejected = value;
        showMessage(context, context.l10n.notOurCode);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.scanAction)),
    body: MobileScanner(
      onDetect: _onDetect,
      errorBuilder: (context, _) => EmptyView(
        message: context.l10n.cameraUnavailable,
        action: FilledButton(
          onPressed: () => showCodeEntry(context),
          child: Text(context.l10n.enterCode),
        ),
      ),
    ),
  );
}
