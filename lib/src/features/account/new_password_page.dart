import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../state/session.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'auth_page.dart';

/// Shown after following a password-reset link.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key});

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await attempt(
      context,
      () => context.read<Session>().setPassword(_password.text),
      success: context.l10n.saved,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.newPassword)),
    body: Form(
      key: _form,
      child: PageBody(
        maxWidth: 420,
        children: [
          PasswordField(
            controller: _password,
            isNew: true,
            label: context.l10n.newPassword,
            onSubmitted: _save,
          ),
          const SizedBox(height: 24),
          ActionButton(label: context.l10n.save, onPressed: _save),
        ],
      ),
    ),
  );
}
