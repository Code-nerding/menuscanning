import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/repositories.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final diner = context.read<DinerRepository>();
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.notifications)),
      body: AsyncView(
        load: () async {
          final notifications = await diner.notifications();
          // Opening the page counts as reading; failing to record it is fine.
          unawaited(diner.markNotificationsRead().catchError((_) {}));
          return notifications;
        },
        builder: (context, notifications, _) => notifications.isEmpty
            ? EmptyView(message: context.l10n.noNotifications)
            : PageBody(
                children: [
                  for (final notification in notifications)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        notification.isRead
                            ? Icons.notifications_none_rounded
                            : Icons.notifications_active_rounded,
                        color: Palette.leaf,
                      ),
                      title: Text(notification.title),
                      subtitle: Text(
                        [
                          if (notification.message.isNotEmpty)
                            notification.message,
                          DateFormat.yMMMd().add_Hm().format(
                            notification.createdAt,
                          ),
                        ].join('\n'),
                      ),
                      onTap: notification.orderId == null
                          ? null
                          : () =>
                                context.push('/orders/${notification.orderId}'),
                    ),
                ],
              ),
      ),
    );
  }
}
