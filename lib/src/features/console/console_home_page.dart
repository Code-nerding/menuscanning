import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'team_page.dart';

/// Lists every business the user works for.
class ConsoleHomePage extends StatelessWidget {
  const ConsoleHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<Workspace>();
    final console = context.read<ConsoleRepository>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your restaurants'),
        leading: IconButton(
          tooltip: 'Back to the app',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.go('/account'),
        ),
      ),
      body: AsyncView<List<Invitation>>(
        load: () async {
          await workspace.load();
          return console.myInvitations();
        },
        builder: (context, invitations, reload) => PageBody(
          children: [
            for (final invitation in invitations)
              _InvitationCard(invitation: invitation, reload: reload),
            for (final organization in workspace.organizations)
              _OrganizationSection(organization: organization, reload: reload),
            const SizedBox(height: 24),
            if (workspace.organizations.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Set up your business to publish a menu, print table codes '
                  'and take orders.',
                ),
              ),
            OutlinedButton.icon(
              onPressed: () async {
                final name = await promptText(
                  context,
                  title: 'New business',
                  label: 'Business name',
                  action: 'Create business',
                );
                if (name == null || !context.mounted) return;
                if (await attempt(
                  context,
                  () => console.createOrganization(name),
                )) {
                  await reload();
                }
              },
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Create business'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.invitation, required this.reload});

  final Invitation invitation;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    Future<void> answer({required bool accept}) async {
      final done = await attempt(
        context,
        () => context.read<ConsoleRepository>().answerInvitation(
          invitation.id,
          accept: accept,
        ),
      );
      if (done) await reload();
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('Join ${invitation.organizationName}'),
      subtitle: Text('You are invited as ${invitation.role.name}.'),
      trailing: Wrap(
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => answer(accept: false),
            child: const Text('Decline'),
          ),
          FilledButton(
            onPressed: () => answer(accept: true),
            child: const Text('Join'),
          ),
        ],
      ),
    );
  }
}

class _OrganizationSection extends StatelessWidget {
  const _OrganizationSection({
    required this.organization,
    required this.reload,
  });

  final Organization organization;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final plan = organization.plan;
    final isFull = organization.restaurants.length >= plan.maxRestaurants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(organization.name),
        if (organization.isSuspended)
          const Text(
            'This business is suspended. Its menus are hidden from diners.',
          ),
        Text(
          '${plan.name} plan: ${organization.restaurants.length} of '
          '${plan.maxRestaurants} restaurants',
        ),
        for (final restaurant in organization.restaurants)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              restaurant.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: restaurant.address.isEmpty
                ? null
                : Text(restaurant.address),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.go('/console/${restaurant.id}/orders'),
          ),
        Wrap(
          spacing: 8,
          children: [
            if (organization.isOwner && !isFull)
              TextButton.icon(
                onPressed: () => _addRestaurant(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add restaurant'),
              ),
            if (organization.canManage)
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TeamPage(organization: organization),
                  ),
                ),
                icon: const Icon(Icons.group_outlined),
                label: const Text('Team'),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _addRestaurant(BuildContext context) async {
    final name = await promptText(
      context,
      title: 'New restaurant',
      label: 'Restaurant name',
      action: 'Add restaurant',
    );
    if (name == null || !context.mounted) return;
    final console = context.read<ConsoleRepository>();
    final router = GoRouter.of(context);
    Restaurant? created;
    await attempt(context, () async {
      created = await console.createRestaurant(
        Restaurant(
          id: '',
          organizationId: organization.id,
          name: name,
          slug: Restaurant.slugify(name),
          // A second location most likely shares these with the first.
          currency: organization.restaurants.firstOrNull?.currency ?? 'USD',
          timezone: organization.restaurants.firstOrNull?.timezone ?? 'UTC',
        ),
      );
      await reload();
    });
    if (created case final restaurant?) {
      router.go('/console/${restaurant.id}/settings');
    }
  }
}

/// Asks for one line of text; null when dismissed.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  String initial = '',
  int maxLength = 80,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PromptDialog(
    title: title,
    label: label,
    action: action,
    initial: initial,
    maxLength: maxLength,
  ),
);

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.action,
    required this.initial,
    required this.maxLength,
  });

  final String title;
  final String label;
  final String action;
  final String initial;
  final int maxLength;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        decoration: InputDecoration(labelText: widget.label),
        validator: (value) => requiredText(context, value),
        onFieldSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}
