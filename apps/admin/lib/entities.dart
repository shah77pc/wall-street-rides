part of 'console.dart';

extension _Entities on _AdminConsoleState {
  Widget drivers() {
    final rows = filtered(cache[Section.drivers] ?? [], getStatus: driverState);
    return AdminPanel(
      title: admin ? 'Driver directory' : 'Fleet drivers',
      trailing: exportButton('drivers', rows),
      subtitle: '${rows.length} matching records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search driver or fleet',
            states: ['pending', 'online', 'offline'],
            action: !admin
                ? WsButton(
                    label: 'Enroll consenting driver',
                    onPressed: enrollDriver,
                    leadingIcon: Icons.person_add_alt,
                  )
                : null,
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn(
                'Driver',
                (r) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cellText(r['name']),
                    Text(
                      value(r['email']),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TableColumn('Phone', (r) => cellText(r['phone'])),
              TableColumn('Availability', (r) => StatusBadge(driverState(r))),
              TableColumn(
                'Fleet',
                (r) => cellText(
                  r['fleet'] is Map ? r['fleet']['name'] : r['fleet_name'],
                ),
              ),
              TableColumn(
                'Vehicle',
                (r) => cellText(
                  r['vehicle'] is Map ? r['vehicle']['plate'] : r['plate'],
                ),
              ),
              TableColumn(
                'Approved',
                (r) =>
                    StatusBadge(r['approved'] == true ? 'approved' : 'pending'),
              ),
            ],
            actions: admin
                ? (r) => WsButton(
                    label: r['approved'] == true ? 'Suspend' : 'Approve',
                    onPressed: actionBusy
                        ? null
                        : () => approve(r, driver: true),
                    size: WsButtonSize.small,
                    kind: WsButtonKind.secondary,
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget users() {
    final rows = filtered(cache[Section.users] ?? [], getStatus: userState);
    return AdminPanel(
      title: 'Account management',
      subtitle: '${rows.length} matching records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search name, email or role',
            states: ['approved', 'pending'],
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn('Name', (r) => cellText(r['name'])),
              TableColumn('Email', (r) => cellText(r['email'])),
              TableColumn('Role', (r) => cellText(words(r['role']))),
              TableColumn('Phone', (r) => cellText(r['phone'])),
              TableColumn('Status', (r) => StatusBadge(userState(r))),
              TableColumn('Account ID', (r) => SelectableText(id(r))),
            ],
            actions: (r) => r['role'] == 'admin'
                ? const Text('Protected')
                : WsButton(
                    label: r['approved'] == true ? 'Suspend' : 'Approve',
                    onPressed: actionBusy ? null : () => approve(r),
                    kind: WsButtonKind.secondary,
                    size: WsButtonSize.small,
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> approve(Json r, {bool driver = false}) async {
    final approved = r['approved'] != true;
    if (!approved &&
        !await confirmAction(
          context,
          'Suspend ${value(r['name'])}?',
          'This withdraws approval for the account.',
          'Suspend',
        )) {
      return;
    }
    if (!mounted) return;
    await action(
      () => mutate(
        'POST',
        '/admin/${driver ? 'drivers' : 'users'}/${id(r)}/approve',
        body: {'approved': approved},
      ),
    );
  }

  Future<void> enrollDriver() async {
    await action(() async {
      final fleets = await api.rows('/fleet/fleets');
      if (!mounted) return;
      if (fleets.isEmpty) {
        throw const ApiException(
          'Ask an administrator to assign a fleet first.',
        );
      }
      await editFields(
        context,
        title: 'Enroll a consenting driver',
        subtitle:
            'The driver must consent to the selected fleet in their driver app before enrollment.',
        fields: [
          FieldSpec(
            'fleet_id',
            'Fleet',
            options: {for (final f in fleets) id(f): value(f['name'])},
          ),
          const FieldSpec('driver_id', 'Driver account ID'),
        ],
        onSubmit: (d) => mutate(
          'POST',
          '/fleet/drivers/${d['driver_id']}/enroll',
          body: {'fleet_id': d['fleet_id']},
        ),
      );
    });
  }

  Widget fleets() {
    final rows = filtered(cache[Section.fleets] ?? [], getStatus: state);
    return AdminPanel(
      title: 'Fleet organizations',
      trailing: exportButton('fleets', rows),
      subtitle: '${rows.length} matching records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search fleet or owner',
            states: ['active', 'suspended'],
            action: admin
                ? WsButton(
                    label: 'Create fleet',
                    leadingIcon: Icons.add,
                    onPressed: actionBusy ? null : () => editFleet(),
                  )
                : null,
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn('Fleet', (r) => cellText(r['name'])),
              TableColumn('Owner', (r) => cellText(r['owner_name'])),
              TableColumn('Contact', (r) => cellText(r['contact_email'])),
              TableColumn(
                'Vehicles',
                (r) => cellText(r['vehicle_count']),
                numeric: true,
              ),
              TableColumn(
                'Drivers',
                (r) => cellText(r['driver_count']),
                numeric: true,
              ),
              TableColumn('Status', (r) => StatusBadge(state(r))),
              TableColumn('Created', (r) => cellText(stamp(r['created_at']))),
            ],
            actions: admin
                ? (r) => WsAdminIconButton(
                    tooltip: 'Edit fleet',
                    onPressed: () => editFleet(r),
                    icon: const Icon(Icons.edit_outlined),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> editFleet([Json? r]) async {
    await action(() async {
      final users = await api.rows('/admin/users');
      if (!mounted) return;
      final owners = {
        '': 'No assigned owner',
        for (final u in users.where(
          (u) => u['role'] == 'fleet_owner' && u['approved'] == true,
        ))
          id(u): '${value(u['name'])} · ${value(u['email'])}',
      };
      await editFields(
        context,
        title: r == null ? 'Create fleet' : 'Edit fleet',
        subtitle: 'Suspending a fleet retains its operational history.',
        fields: [
          FieldSpec(
            'name',
            'Fleet name',
            initial: value(r?['name'], fallback: ''),
          ),
          FieldSpec(
            'owner_name',
            'Owner name',
            initial: value(r?['owner_name'], fallback: ''),
            required: false,
          ),
          FieldSpec(
            'contact_email',
            'Contact email',
            initial: value(r?['contact_email'], fallback: ''),
            required: false,
          ),
          FieldSpec(
            'owner_id',
            'Fleet owner account',
            initial: value(r?['owner_id'], fallback: ''),
            options: owners,
            required: false,
          ),
          FieldSpec(
            'status',
            'Operating status',
            initial: value(r?['status'], fallback: 'active'),
            options: const {'active': 'Active', 'suspended': 'Suspended'},
          ),
        ],
        onSubmit: (body) {
          if (body['owner_id'] == '') body['owner_id'] = null;
          if (body['contact_email'] == '') body['contact_email'] = null;
          if (body['owner_name'] == '') body['owner_name'] = null;
          return mutate(
            r == null ? 'POST' : 'PATCH',
            r == null ? '/admin/fleets' : '/admin/fleets/${id(r)}',
            body: body,
          );
        },
      );
    });
  }

  Widget vehicles() {
    final rows = filtered(cache[Section.vehicles] ?? [], getStatus: state);
    return AdminPanel(
      title: 'Vehicle inventory',
      trailing: exportButton('vehicles', rows),
      subtitle: '${rows.length} matching records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search vehicle, plate or fleet',
            states: ['active', 'maintenance', 'inactive'],
            action: WsButton(
              label: 'Add vehicle',
              leadingIcon: Icons.add,
              onPressed: actionBusy ? null : () => editVehicle(),
            ),
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn(
                'Vehicle',
                (r) => cellText(
                  '${value(r['make'])} ${value(r['model'])} · ${value(r['year'])}',
                ),
              ),
              TableColumn('Plate', (r) => cellText(r['plate'])),
              TableColumn('Color', (r) => cellText(r['color'])),
              TableColumn('Fleet', (r) => cellText(r['fleet_name'])),
              TableColumn('Class', (r) => cellText(words(r['vehicle_type']))),
              TableColumn(
                'Capacity',
                (r) => cellText(r['capacity']),
                numeric: true,
              ),
              TableColumn('Status', (r) => StatusBadge(state(r))),
              TableColumn('Assigned driver', (r) => cellText(r['driver_name'])),
            ],
            actions: (r) => Wrap(
              spacing: 4,
              children: [
                WsAdminIconButton(
                  tooltip: 'Edit vehicle',
                  onPressed: () => editVehicle(r),
                  icon: const Icon(Icons.edit_outlined),
                ),
                WsAdminIconButton(
                  tooltip: 'Assign / unassign driver',
                  onPressed: () => assignDriver(r),
                  icon: const Icon(Icons.person_add_alt),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> editVehicle([Json? r]) async {
    await action(() async {
      final fleets = await api.rows('$scope/fleets');
      if (!mounted) return;
      if (fleets.isEmpty) {
        throw const ApiException(
          'Create or assign a fleet before adding vehicles.',
        );
      }
      await editFields(
        context,
        title: r == null ? 'Add vehicle' : 'Edit vehicle',
        subtitle:
            'Use inactive or maintenance status instead of deleting historical records.',
        fields: [
          FieldSpec(
            'fleet_id',
            'Fleet',
            initial: value(r?['fleet_id'], fallback: id(fleets.first)),
            options: {for (final f in fleets) id(f): value(f['name'])},
          ),
          FieldSpec('make', 'Make', initial: value(r?['make'], fallback: '')),
          FieldSpec(
            'model',
            'Model',
            initial: value(r?['model'], fallback: ''),
          ),
          FieldSpec(
            'year',
            'Year',
            initial: value(
              r?['year'],
              fallback: DateTime.now().year.toString(),
            ),
            number: true,
          ),
          FieldSpec(
            'plate',
            'License plate',
            initial: value(r?['plate'], fallback: ''),
          ),
          FieldSpec(
            'color',
            'Exterior color',
            initial: value(r?['color'], fallback: ''),
            required: false,
          ),
          FieldSpec(
            'vehicle_type',
            'Service class',
            initial: value(r?['vehicle_type'], fallback: 'standard'),
            options: const {
              'standard': 'Standard',
              'xl': 'XL',
              'premium': 'Premium',
            },
          ),
          FieldSpec(
            'capacity',
            'Seat capacity',
            initial: value(r?['capacity'], fallback: '4'),
            number: true,
          ),
          FieldSpec(
            'status',
            'Vehicle status',
            initial: value(r?['status'], fallback: 'active'),
            options: const {
              'active': 'Active',
              'maintenance': 'Maintenance',
              'inactive': 'Inactive',
            },
          ),
        ],
        onSubmit: (body) {
          if (body['color'] == '') body['color'] = null;
          return mutate(
            r == null ? 'POST' : 'PATCH',
            r == null ? '$scope/vehicles' : '$scope/vehicles/${id(r)}',
            body: body,
          );
        },
      );
    });
  }

  Future<void> assignDriver(Json r) async {
    await action(() async {
      final drivers = await api.rows('$scope/drivers');
      if (!mounted) return;
      await editFields(
        context,
        title: 'Assign driver',
        subtitle:
            'Vehicle: ${value(r['plate'])}. Select unassigned to remove the existing link.',
        fields: [
          FieldSpec(
            'driver_id',
            'Driver',
            initial: value(r['driver_id'], fallback: ''),
            options: {
              '': 'Unassigned',
              for (final d in drivers.where((d) => d['approved'] == true))
                id(d): '${value(d['name'])} · ${value(d['email'])}',
            },
          ),
        ],
        onSubmit: (body) {
          if (body['driver_id'] == '') body['driver_id'] = null;
          return mutate('POST', '$scope/vehicles/${id(r)}/assign', body: body);
        },
      );
    });
  }
}
