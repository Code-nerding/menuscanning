import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../domain/enums.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class TeamPage extends StatelessWidget {
  const TeamPage({super.key, required this.organization});

  final Organization organization;

  @override
  Widget build(BuildContext context) {
    final console = context.read<ConsoleRepository>();
    final isOwner = organization.isOwner;
    return Scaffold(
      appBar: AppBar(title: Text('${organization.name} team')),
      body: AsyncView(
        load: () async => (
          members: await console.members(organization.id),
          invitations: isOwner
              ? await console.sentInvitations(organization.id)
              : const <Invitation>[],
        ),
        builder: (context, data, reload) {
          Future<void> run(Future<void> Function() action) async {
            if (await attempt(context, action)) await reload();
          }

          return PageBody(
            children: [
              Text(
                '${data.members.length} of ${organization.plan.maxMembers} '
                'people on the ${organization.plan.name} plan',
              ),
              const SizedBox(height: 8),
              const Text(
                'Staff work orders and mark dishes sold out. Managers also '
                'edit menus, tables and settings. Owners also run the team.',
              ),
              const SizedBox(height: 16),
              for (final member in data.members)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    member.displayName.isEmpty
                        ? member.email
                        : member.displayName,
                  ),
                  subtitle: Text(member.email),
                  trailing: isOwner
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DropdownButton<MemberRole>(
                              value: member.role,
                              items: [
                                for (final role in MemberRole.values)
                                  DropdownMenuItem(
                                    value: role,
                                    child: Text(_roleName(role)),
                                  ),
                              ],
                              onChanged: (role) => run(
                                () => console.setRole(
                                  organization.id,
                                  member.userId,
                                  role!,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove ${member.email}',
                              icon: const Icon(Icons.person_remove_outlined),
                              onPressed: () async {
                                final isSure = await confirm(
                                  context,
                                  question:
                                      'Remove ${member.email} from the team?',
                                  action: 'Remove',
                                );
                                if (!isSure) return;
                                await run(
                                  () => console.removeMember(
                                    organization.id,
                                    member.userId,
                                  ),
                                );
                              },
                            ),
                          ],
                        )
                      : Text(_roleName(member.role)),
                ),
              if (isOwner) ...[
                const SectionTitle('Invitations'),
                const Text(
                  'People see the invitation under “Manage a restaurant” once '
                  'they sign in with this email. MenuScan does not send them '
                  'an email, so let them know.',
                ),
                for (final invitation in data.invitations)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(invitation.email),
                    subtitle: Text(_roleName(invitation.role)),
                    trailing: TextButton(
                      onPressed: () =>
                          run(() => console.revokeInvitation(invitation.id)),
                      child: const Text('Withdraw'),
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () async {
                    final draft = await showDialog<Invitation>(
                      context: context,
                      builder: (_) => const _InviteDialog(),
                    );
                    if (draft == null) return;
                    await run(
                      () => console.invite(
                        organization.id,
                        draft.email,
                        draft.role,
                      ),
                    );
                  },
                  child: const Text('Invite someone'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

String _roleName(MemberRole role) => switch (role) {
  MemberRole.staff => 'Staff',
  MemberRole.manager => 'Manager',
  MemberRole.owner => 'Owner',
};

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  var _role = MemberRole.staff;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Invite someone'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          TextFormField(
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (value) => emailText(context, value),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final role in [MemberRole.staff, MemberRole.manager])
                ChoiceChip(
                  label: Text(_roleName(role)),
                  selected: _role == role,
                  onSelected: (_) => setState(() => _role = role),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            Invitation(id: '', role: _role, email: _email.text.trim()),
          );
        },
        child: const Text('Invite'),
      ),
    ],
  );
}
