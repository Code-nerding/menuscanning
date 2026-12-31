import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/config.dart';
import '../../core/table_code.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../services/pdf_service.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'console_home_page.dart';

class TablesPage extends StatelessWidget {
  const TablesPage({
    super.key,
    required this.organization,
    required this.restaurant,
  });

  final Organization organization;
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final console = context.read<ConsoleRepository>();
    final canEdit = organization.canManage;
    return AsyncView<List<DiningTable>>(
      load: () => console.tables(restaurant.id),
      builder: (context, tables, reload) {
        Future<void> run(Future<void> Function() action) async {
          if (await attempt(context, action)) await reload();
        }

        Future<void> onSelected(_TableAction action, DiningTable table) async {
          switch (action) {
            case _TableAction.copy:
              await Clipboard.setData(
                ClipboardData(
                  text: TableCode.link(AppConfig.publicUrl, table.qrToken),
                ),
              );
              if (context.mounted) showMessage(context, 'Link copied');
            case _TableAction.toggle:
              await run(
                () => console.setTableActive(table.id, !table.isActive),
              );
            case _TableAction.rotate:
              final isSure = await confirm(
                context,
                question:
                    'Make a new code for table ${table.label}? The printed '
                    'one stops working right away.',
                action: 'Make new code',
              );
              if (isSure) await run(() => console.rotateTable(table.id));
            case _TableAction.delete:
              final isSure = await confirm(
                context,
                question: 'Delete table ${table.label}?',
                action: 'Delete table',
              );
              if (isSure) await run(() => console.deleteTable(table.id));
          }
        }

        return PageBody(
          maxWidth: 960,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (canEdit)
                  FilledButton.icon(
                    onPressed: () async {
                      final label = await promptText(
                        context,
                        title: 'Add table',
                        label: 'Table name or number',
                        action: 'Add table',
                        maxLength: 30,
                      );
                      if (label != null) {
                        await run(() => console.addTable(restaurant.id, label));
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add table'),
                  ),
                if (tables.any((table) => table.isActive))
                  OutlinedButton.icon(
                    onPressed: () => attempt(
                      context,
                      () => PdfService.printTables(
                        restaurant,
                        tables.where((table) => table.isActive).toList(),
                        AppConfig.publicUrl,
                      ),
                    ),
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Print codes'),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            if (tables.isEmpty)
              const Text(
                'Add your tables, then print a code for each. Diners scan it '
                'to order to that table.',
              ),
            Wrap(
              spacing: 24,
              runSpacing: 24,
              children: [
                for (final table in tables)
                  SizedBox(
                    width: 160,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Opacity(
                          opacity: table.isActive ? 1 : 0.25,
                          child: QrImageView(
                            data: TableCode.link(
                              AppConfig.publicUrl,
                              table.qrToken,
                            ),
                            padding: EdgeInsets.zero,
                            semanticsLabel: 'Code for table ${table.label}',
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                table.isActive
                                    ? 'Table ${table.label}'
                                    : 'Table ${table.label} (off)',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            PopupMenuButton<_TableAction>(
                              tooltip: 'More for table ${table.label}',
                              onSelected: (action) => onSelected(action, table),
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: _TableAction.copy,
                                  child: Text('Copy link'),
                                ),
                                if (canEdit) ...[
                                  PopupMenuItem(
                                    value: _TableAction.toggle,
                                    child: Text(
                                      table.isActive ? 'Turn off' : 'Turn on',
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: _TableAction.rotate,
                                    child: Text('Make new code'),
                                  ),
                                  const PopupMenuItem(
                                    value: _TableAction.delete,
                                    child: Text('Delete table'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

enum _TableAction { copy, toggle, rotate, delete }
