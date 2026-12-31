import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/account.dart';
import '../../domain/enums.dart';
import '../../domain/repositories.dart';
import '../../state/session.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<Session>();
    final diner = context.read<DinerRepository>();
    final auth = context.read<AuthRepository>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.account),
        actions: [
          IconButton(
            tooltip: l10n.notifications,
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      body: AsyncView(
        key: ValueKey((session.user?.id, session.hasAccount)),
        load: () async => (
          profile: await diner.profile(),
          points: await diner.pointsBalances(),
        ),
        builder: (context, data, reload) => PageBody(
          children: [
            if (session.hasAccount) ...[
              if (data.profile.displayName.isNotEmpty)
                Text(
                  data.profile.displayName,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              Text(session.user?.email ?? ''),
            ] else ...[
              Text(l10n.signInReason),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.push('/auth'),
                child: Text(l10n.signIn),
              ),
            ],
            if (data.points.any((balance) => balance.points > 0)) ...[
              SectionTitle(l10n.points),
              for (final balance in data.points)
                if (balance.points > 0)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(balance.restaurant.name),
                    subtitle: Text(
                      l10n.usePointsHint(
                        context.money(
                          balance.points,
                          balance.restaurant.currency,
                        ),
                      ),
                    ),
                    trailing: Text(l10n.pointsCount(balance.points)),
                    onTap: () => context.push('/r/${balance.restaurant.slug}'),
                  ),
            ],
            if (session.user != null)
              _ProfileForm(profile: data.profile, onSaved: reload),
            SectionTitle(l10n.language),
            Wrap(
              spacing: 8,
              children: [
                for (final MapEntry(:key, :value) in languageNames.entries)
                  ChoiceChip(
                    label: Text(value),
                    selected: context.language == key,
                    onSelected: (_) => session.locale = Locale(key),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => context.push('/console'),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(l10n.runRestaurant),
            ),
            if (session.user != null) ...[
              const SizedBox(height: 24),
              // Leaving an anonymous session would lose its orders for good,
              // so signing out is only offered to real accounts.
              if (session.hasAccount)
                TextButton(
                  onPressed: () => attempt(context, auth.signOut),
                  child: Text(l10n.signOut),
                ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Palette.danger),
                onPressed: () async {
                  final isSure = await confirm(
                    context,
                    question: l10n.deleteAccountQuestion,
                    action: l10n.deleteAccount,
                  );
                  if (isSure && context.mounted) {
                    await attempt(context, auth.deleteAccount);
                  }
                },
                child: Text(l10n.deleteAccount),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.profile, required this.onSaved});

  final Profile profile;
  final Future<void> Function() onSaved;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late final _name = TextEditingController(text: widget.profile.displayName);
  late Set<Diet> _diets = widget.profile.diets;
  late Set<Allergen> _avoid = widget.profile.avoid;
  late bool _marketing = widget.profile.marketingOptIn;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await attempt(
      context,
      () => context.read<DinerRepository>().saveProfile(
        Profile(
          displayName: _name.text.trim(),
          diets: _diets,
          avoid: _avoid,
          marketingOptIn: _marketing,
        ),
      ),
      success: context.l10n.saved,
    );
    if (saved) await widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          maxLength: 80,
          decoration: InputDecoration(labelText: l10n.name),
        ),
        SectionTitle(l10n.preferences),
        Text(l10n.preferencesHint),
        const SizedBox(height: 12),
        ChipPicker(
          values: Diet.values,
          selected: _diets,
          label: l10n.diet,
          onChanged: (value) => setState(() => _diets = value),
        ),
        SectionTitle(l10n.avoidTitle),
        ChipPicker(
          values: Allergen.values,
          selected: _avoid,
          label: l10n.allergen,
          onChanged: (value) => setState(() => _avoid = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.marketing),
          value: _marketing,
          onChanged: (value) => setState(() => _marketing = value),
        ),
        const SizedBox(height: 8),
        ActionButton(label: l10n.save, onPressed: _save),
      ],
    );
  }
}
