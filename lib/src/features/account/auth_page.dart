import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../domain/repositories.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

/// Sign in, or create an account. The router leaves this page on success.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _isNew = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthRepository>();
    await attempt(context, () async {
      if (!_isNew) return auth.signIn(_email.text, _password.text);
      final mustConfirm = await auth.signUp(
        _name.text,
        _email.text,
        _password.text,
      );
      if (mustConfirm && mounted) {
        showMessage(context, context.l10n.confirmEmail);
      }
    });
  }

  Future<void> _reset() async {
    if (emailText(context, _email.text) case final problem?) {
      showMessage(context, problem);
      return;
    }
    await attempt(
      context,
      () => context.read<AuthRepository>().sendPasswordReset(_email.text),
      success: context.l10n.resetSent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l10n.signUp : l10n.signIn),
        leading: context.canPop()
            ? null
            : IconButton(
                tooltip: l10n.home,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => context.go('/'),
              ),
      ),
      body: Form(
        key: _form,
        child: AutofillGroup(
          child: PageBody(
            maxWidth: 420,
            children: [
              Text(l10n.signInReason),
              const SizedBox(height: 24),
              if (_isNew) ...[
                TextFormField(
                  controller: _name,
                  maxLength: 80,
                  autofillHints: const [AutofillHints.name],
                  decoration: InputDecoration(labelText: l10n.name),
                  validator: (value) => requiredText(context, value),
                ),
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(labelText: l10n.email),
                validator: (value) => emailText(context, value),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                isNew: _isNew,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 24),
              ActionButton(
                label: _isNew ? l10n.signUp : l10n.signIn,
                onPressed: _submit,
              ),
              TextButton(
                onPressed: () => setState(() => _isNew = !_isNew),
                child: Text(_isNew ? l10n.haveAccount : l10n.needAccount),
              ),
              if (!_isNew)
                TextButton(onPressed: _reset, child: Text(l10n.forgotPassword)),
            ],
          ),
        ),
      ),
    );
  }
}

class PasswordField extends StatelessWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.isNew,
    required this.onSubmitted,
    this.label,
  });

  final TextEditingController controller;

  /// New passwords must be long enough; existing ones are left to the server.
  final bool isNew;
  final VoidCallback onSubmitted;
  final String? label;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    obscureText: true,
    autofillHints: [isNew ? AutofillHints.newPassword : AutofillHints.password],
    decoration: InputDecoration(
      labelText: label ?? context.l10n.password,
      helperText: isNew ? context.l10n.passwordHint : null,
    ),
    validator: (value) => isNew && (value ?? '').length < 8
        ? context.l10n.passwordHint
        : requiredText(context, value),
    onFieldSubmitted: (_) => onSubmitted(),
  );
}
