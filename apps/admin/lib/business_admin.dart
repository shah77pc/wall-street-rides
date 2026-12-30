part of 'console.dart';

extension _BusinessAdmin on _AdminConsoleState {
  String businessState(Json r) =>
      r['active'] == true || r['active'] == 1 ? 'active' : 'inactive';

  Widget businessPage() {
    final rows = filtered(
      cache[Section.business] ?? [],
      getStatus: businessState,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Business ride accounts',
          message:
              'Provision organizations and authorized members, set monthly travel limits and review reserved/posted internal spending. These are not invoices or real card charges.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Business organizations',
          subtitle: '${rows.length} loaded matching accounts',
          trailing: exportButton('business-organizations', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search business organizations',
                states: ['active', 'inactive'],
                action: WsButton(
                  label: 'Create organization',
                  leadingIcon: Icons.add_business_outlined,
                  onPressed: actionBusy ? null : () => editBusiness(),
                ),
              ),
              RecordTable(
                rows: rows,
                columns: [
                  TableColumn('Organization', (r) => cellText(r['name'])),
                  TableColumn('Status', (r) => StatusBadge(businessState(r))),
                  TableColumn(
                    'Members',
                    (r) => cellText(r['active_member_count']),
                    numeric: true,
                  ),
                  TableColumn('Period', (r) => cellText(r['period'])),
                  TableColumn(
                    'Monthly budget',
                    (r) => cellText(
                      money(r['monthly_budget_cents'], r['currency']),
                    ),
                    numeric: true,
                  ),
                  TableColumn(
                    'Posted',
                    (r) => cellText(money(r['posted_cents'], r['currency'])),
                    numeric: true,
                  ),
                  TableColumn(
                    'Reserved',
                    (r) => cellText(money(r['reserved_cents'], r['currency'])),
                    numeric: true,
                  ),
                  TableColumn(
                    'Remaining',
                    (r) => cellText(money(r['remaining_cents'], r['currency'])),
                    numeric: true,
                  ),
                ],
                actions: (r) => Wrap(
                  spacing: WsSpace.s100,
                  children: [
                    WsAdminIconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Edit organization',
                      onPressed: () => editBusiness(r),
                    ),
                    WsAdminIconButton(
                      icon: const Icon(Icons.groups_outlined),
                      tooltip: 'Manage members',
                      onPressed: () => businessMembers(r),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> editBusiness([Json? org]) async {
    await editFields(
      context,
      title: org == null
          ? 'Create a business organization'
          : 'Edit business organization',
      subtitle:
          'Monthly budget in minor currency units. Inactive organizations retain their spending history.',
      fields: [
        FieldSpec(
          'name',
          'Organization name',
          initial: value(org?['name'], fallback: ''),
        ),
        FieldSpec(
          'monthly_budget_cents',
          'Monthly budget (cents)',
          initial: value(org?['monthly_budget_cents'], fallback: '100000'),
          number: true,
          allowZero: true,
        ),
        if (org != null)
          FieldSpec(
            'active',
            'Organization status',
            initial: businessState(org),
            options: const {'active': 'Active', 'inactive': 'Inactive'},
          ),
      ],
      onSubmit: (body) {
        if (org != null) body['active'] = body['active'] == 'active';
        return mutate(
          org == null ? 'POST' : 'PATCH',
          org == null
              ? '/business/admin/organizations'
              : '/business/admin/organizations/${id(org)}',
          body: body,
        );
      },
    );
  }

  Future<void> businessMembers(Json org) async {
    await action(() async {
      final rows = await api.rows(
        '/business/admin/organizations/${id(org)}/members',
      );
      if (!mounted) return;
      await showWsDialog<void>(
        context,
        builder: (ctx) => WsAdminDialog(
          title: Text('${value(org['name'])} · Members'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Members must already have an approved business account with matching role.',
                style: WsType.paragraphSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
              const SizedBox(height: WsSpace.s300),
              RecordTable(
                rows: rows,
                columns: [
                  TableColumn('Member', (r) => cellText(r['name'])),
                  TableColumn('Role', (r) => cellText(words(r['member_role']))),
                  TableColumn('Status', (r) => StatusBadge(businessState(r))),
                  TableColumn(
                    'Monthly limit',
                    (r) => cellText(
                      r['monthly_limit_cents'] == null
                          ? 'No individual limit'
                          : money(r['monthly_limit_cents'], org['currency']),
                    ),
                  ),
                  TableColumn(
                    'Used',
                    (r) => cellText(money(r['used_cents'], org['currency'])),
                  ),
                  TableColumn(
                    'Remaining',
                    (r) =>
                        cellText(money(r['remaining_cents'], org['currency'])),
                  ),
                ],
                actions: (r) => WsAdminIconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit membership',
                  onPressed: () {
                    Navigator.pop(ctx);
                    editBusinessMember(org, r);
                  },
                ),
              ),
            ],
          ),
          actions: [
            WsButton(
              label: 'Close',
              kind: WsButtonKind.secondary,
              onPressed: () => Navigator.pop(ctx),
            ),
            WsButton(
              label: 'Link existing account',
              kind: WsButtonKind.secondary,
              onPressed: () {
                Navigator.pop(ctx);
                editBusinessMember(org);
              },
            ),
            WsButton(
              label: 'Provision account',
              onPressed: () {
                Navigator.pop(ctx);
                provisionBusinessMember(org);
              },
            ),
          ],
        ),
      );
    });
  }

  Future<void> provisionBusinessMember(Json org) async {
    await editFields(
      context,
      title: 'Provision a business account',
      subtitle:
          'Create an approved account and organization membership together. No invitation is sent. Share a new temporary password privately outside this console.',
      fields: [
        const FieldSpec('name', 'Full name'),
        const FieldSpec('email', 'Work email'),
        const FieldSpec(
          'password',
          'Temporary password (14+ characters)',
          secret: true,
        ),
        const FieldSpec('phone', 'Phone (optional)', required: false),
        const FieldSpec(
          'role',
          'Business role',
          initial: 'member',
          options: {'member': 'Business member', 'manager': 'Business manager'},
        ),
        const FieldSpec(
          'monthly_limit_cents',
          'Individual monthly limit (cents)',
          required: false,
          number: true,
          allowZero: true,
        ),
      ],
      onSubmit: (body) {
        if ((body['password'] as String).length < 14) {
          throw const ApiException(
            'Choose a temporary password with at least 14 characters.',
          );
        }
        if (body['phone'] == '') body.remove('phone');
        return mutate(
          'POST',
          '/business/admin/organizations/${id(org)}/provision',
          body: body,
        );
      },
    );
  }

  Future<void> editBusinessMember(Json org, [Json? row]) async {
    await action(() async {
      final create = row == null;
      final users = create ? await api.rows('/admin/users') : <Json>[];
      if (!mounted) return;
      final eligible = users
          .where(
            (u) =>
                u['approved'] == true &&
                ['business_manager', 'business_member'].contains(u['role']),
          )
          .toList();
      if (create && eligible.isEmpty) {
        throw const ApiException(
          'No approved business manager or member accounts. Ask the user to register and approve the account first.',
        );
      }
      await editFields(
        context,
        title: create ? 'Add authorized business member' : 'Update membership',
        subtitle:
            'Monthly limit in cents; leave blank for no individual limit. Organization budget still applies.',
        fields: [
          if (create)
            FieldSpec(
              'user_id',
              'Approved business account',
              options: {
                for (final u in eligible)
                  id(u): '${value(u['name'])} · ${words(u['role'])}',
              },
            ),
          FieldSpec(
            'monthly_limit_cents',
            'Individual monthly limit (cents)',
            initial: value(row?['monthly_limit_cents'], fallback: ''),
            number: true,
            required: false,
            allowZero: true,
          ),
          if (!create)
            FieldSpec(
              'active',
              'Membership status',
              initial: businessState(row),
              options: const {'active': 'Active', 'inactive': 'Inactive'},
            ),
        ],
        onSubmit: (body) {
          final endpoint = '/business/admin/organizations/${id(org)}/members';
          if (create) {
            final chosen = eligible.firstWhere((u) => id(u) == body['user_id']);
            body['role'] = chosen['role'] == 'business_manager'
                ? 'manager'
                : 'member';
          } else {
            body['active'] = body['active'] == 'active';
          }
          return mutate(
            create ? 'POST' : 'PATCH',
            create ? endpoint : '$endpoint/${value(row['user_id'])}',
            body: body,
          );
        },
      );
    });
  }
}
