import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_errors.dart';

/// Emits the result of [fetch] now and again whenever a matching row in
/// [table] changes. Changes only trigger a refetch, so rows always arrive
/// complete and filtered by row-level security.
Stream<T> liveQuery<T>(
  SupabaseClient client, {
  required String table,
  required String column,
  required String value,
  required Future<T> Function() fetch,
}) {
  late final StreamController<T> controller;
  RealtimeChannel? channel;
  var isFetching = false;
  var isStale = false;

  Future<void> refresh() async {
    if (isFetching) {
      isStale = true;
      return;
    }
    isFetching = true;
    do {
      isStale = false;
      try {
        final result = await fetch();
        if (!controller.isClosed) controller.add(result);
      } catch (error) {
        if (!controller.isClosed) controller.addError(toAppException(error));
      }
    } while (isStale && !controller.isClosed);
    isFetching = false;
  }

  controller = StreamController<T>(
    onListen: () {
      unawaited(refresh());
      channel = client
          .channel('$table:$value:${DateTime.now().microsecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: column,
              value: value,
            ),
            callback: (_) => refresh(),
          )
          .subscribe((status, _) {
            // Also runs after a reconnect, picking up anything missed.
            if (status == RealtimeSubscribeStatus.subscribed) refresh();
          });
    },
    onCancel: () async {
      if (channel case final channel?) await client.removeChannel(channel);
      unawaited(controller.close());
    },
  );
  return controller.stream;
}
