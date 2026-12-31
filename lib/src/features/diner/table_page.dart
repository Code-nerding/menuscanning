import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_exception.dart';
import '../../core/table_code.dart';
import '../../domain/repositories.dart';
import '../../state/cart.dart';
import '../../widgets/async_view.dart';

/// Landing page of a table's QR code: checks the code, then opens the menu.
class TablePage extends StatelessWidget {
  const TablePage({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: AsyncView(
      key: ValueKey(token),
      load: () async {
        final valid = TableCode.parse(token);
        if (valid == null) throw const AppException('table_not_found');
        final table = await context.read<DinerRepository>().resolveTable(valid);
        if (context.mounted) {
          context.read<Cart>().sitAt(table);
          context.pushReplacement('/r/${table.restaurantSlug}');
        }
      },
      builder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}
