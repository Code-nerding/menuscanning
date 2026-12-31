import 'dart:async';

import 'package:flutter/material.dart';

import '../core/l10n.dart';

/// Loads data once and shows progress, failure (with a retry) or the result.
///
/// Give it a [ValueKey] of the inputs [load] depends on, so that changing them
/// starts over.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder});

  final Future<T> Function() load;

  /// `reload` refreshes in place, keeping the old data visible meanwhile.
  final Widget Function(BuildContext, T data, Future<void> Function() reload)
  builder;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  var _hasData = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _hasData = true;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (_hasData) {
        showMessage(context, context.l10n.error(error));
      } else {
        setState(() => _error = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasData) return widget.builder(context, _data as T, _load);
    if (_error case final error?) {
      return ErrorView(
        error: error,
        onRetry: () {
          setState(() => _error = null);
          unawaited(_load());
        },
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

/// Like [AsyncView] for a live stream.
class LiveView<T> extends StatefulWidget {
  const LiveView({super.key, required this.watch, required this.builder});

  final Stream<T> Function() watch;
  final Widget Function(BuildContext, T data) builder;

  @override
  State<LiveView<T>> createState() => _LiveViewState<T>();
}

class _LiveViewState<T> extends State<LiveView<T>> {
  late Stream<T> _stream = widget.watch();
  T? _last;

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snapshot) {
      // A failed refresh should not wipe what is already on screen.
      if (snapshot.hasData) _last = snapshot.data;
      if (_last case final data?) return widget.builder(context, data);
      if (snapshot.error case final error?) {
        return ErrorView(
          error: error,
          onRetry: () => setState(() => _stream = widget.watch()),
        );
      }
      return const Center(child: CircularProgressIndicator());
    },
  );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyView(
    message: context.l10n.error(error),
    action: OutlinedButton(onPressed: onRetry, child: Text(context.l10n.retry)),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            ?action,
          ],
        ),
      ),
    ),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Validates [form] and scrolls to the first field that needs attention.
bool validateAndReveal(GlobalKey<FormState> form) {
  final invalid = form.currentState!.validateGranularly();
  if (invalid.isEmpty) return true;
  Scrollable.ensureVisible(invalid.first.context, alignment: 0.2);
  return false;
}

/// Runs [action] and reports a failure to the user. Returns whether it worked.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (error) {
    if (context.mounted) showMessage(context, context.l10n.error(error));
    return false;
  }
}

/// A button that disables itself while its action runs, so a double tap
/// cannot submit twice.
class ActionButton extends StatefulWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.outlined = false,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final bool outlined;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  var _isBusy = false;

  Future<void> _run() async {
    setState(() => _isBusy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _isBusy || widget.onPressed == null ? null : _run;
    final child = Text(widget.label);
    return widget.outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String question,
  required String action,
  String? dismiss,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(dismiss ?? context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
