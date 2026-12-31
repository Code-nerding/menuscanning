import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/l10n.dart';
import '../../core/table_code.dart';
import '../../core/theme.dart';
import '../../data/demo/demo_store.dart';
import '../../data/menu_cache.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final isDemo = context.watch<DemoMode>().isOn;
    final recent = context.read<MenuCache>().recent();
    final onOrange = textOn(Palette.orange);

    return Scaffold(
      body: Column(
        children: [
          // The scan call to action, framed like a camera's viewfinder.
          Expanded(
            flex: 3,
            child: ColoredBox(
              color: Palette.orange,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: CustomPaint(
                        painter: _ViewfinderPainter(onOrange),
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.scanTitle, style: text.displaySmall),
                              const SizedBox(height: 12),
                              Text(l10n.scanSubtitle, style: text.bodyLarge),
                              const SizedBox(height: 24),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Palette.leaf,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => context.push('/scan'),
                                icon: const Icon(Icons.qr_code_scanner_rounded),
                                label: Text(l10n.scanAction),
                              ),
                              TextButton(
                                onPressed: () => showCodeEntry(context),
                                child: Text(l10n.enterCode),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isDemo || recent.isNotEmpty)
            Expanded(
              flex: 2,
              child: PageBody(
                children: [
                  if (isDemo) ...[
                    Text(l10n.demoBanner),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          context.push('/t/${DemoStore.tableToken}'),
                      child: Text(l10n.tryDemo),
                    ),
                  ],
                  if (recent.isNotEmpty) SectionTitle(l10n.recentRestaurants),
                  for (final restaurant in recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(restaurant.name, style: text.titleMedium),
                      subtitle: restaurant.address.isEmpty
                          ? null
                          : Text(restaurant.address),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/r/${restaurant.slug}'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Lets people without a working camera type the code instead.
Future<void> showCodeEntry(BuildContext context) async {
  final token = await showDialog<String>(
    context: context,
    builder: (_) => const _CodeEntryDialog(),
  );
  if (token != null && context.mounted) {
    await context.push<void>('/t/$token');
  }
}

class _CodeEntryDialog extends StatefulWidget {
  const _CodeEntryDialog();

  @override
  State<_CodeEntryDialog> createState() => _CodeEntryDialogState();
}

class _CodeEntryDialogState extends State<_CodeEntryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final token = TableCode.parse(_controller.text);
    if (token == null) {
      showMessage(context, context.l10n.notOurCode);
    } else {
      Navigator.pop(context, token);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(labelText: context.l10n.enterCode),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(onPressed: _submit, child: Text(context.l10n.openMenu)),
    ],
  );
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 32.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    for (final (x, y) in [
      (0.0, 0.0),
      (size.width, 0.0),
      (0.0, size.height),
      (size.width, size.height),
    ]) {
      final dx = x == 0 ? arm : -arm;
      final dy = y == 0 ? arm : -arm;
      canvas.drawPath(
        Path()
          ..moveTo(x + dx, y)
          ..lineTo(x, y)
          ..lineTo(x, y + dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter old) => old.color != color;
}
