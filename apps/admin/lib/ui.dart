import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'api.dart';
import 'package:wall_street_design/ride_admin_components.dart';
export 'package:wall_street_design/ride_admin_components.dart';

typedef AdminPanel = WsAdminPanel;

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.toneOverride});
  final WsTone? toneOverride;
  final String status;
  @override
  Widget build(BuildContext context) {
    final tone =
        toneOverride ??
        switch (status) {
          'active' ||
          'online' ||
          'approved' ||
          'captured' ||
          'completed' ||
          'resolved' ||
          'read' => WsTone.positive,
          'cancelled' ||
          'suspended' ||
          'inactive' ||
          'rejected' ||
          'offline' ||
          'critical' => WsTone.negative,
          'warning' ||
          'pending' ||
          'authorized' ||
          'unread' ||
          'maintenance' ||
          'partially_refunded' => WsTone.warning,
          'refunded' ||
          'test payments' ||
          'test ledger' ||
          'not settled' => WsTone.neutral,
          _ => WsTone.info,
        };
    return WsSwitcher(
      switchKey: status,
      kind: WsSwitchKind.fade,
      child: WsBadge(label: words(status), tone: tone),
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.data,
    required this.icon,
    this.footnote,
    this.onPressed,
  });
  final String label, data;
  final IconData icon;
  final String? footnote;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return AdminPanel(
      padding: const EdgeInsets.all(WsSpace.s300),
      onPressed: onPressed,
      semanticLabel: onPressed != null ? '$label, $data, open details' : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: WsType.labelMedium.copyWith(color: c.contentSecondary),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(WsSpace.s200),
                decoration: BoxDecoration(
                  color: c.accentSubtle,
                  borderRadius: BorderRadius.circular(WsRadius.r200),
                ),
                child: Icon(icon, size: 19, color: c.contentAccent),
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s200),
          WsAdminAnimatedValue(
            data,
            style: WsType.headingLarge.copyWith(color: c.contentPrimary),
          ),
          if (footnote != null) ...[
            const SizedBox(height: WsSpace.s100),
            Text(
              footnote!,
              style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary),
            ),
          ],
          if (onPressed != null) ...[
            const SizedBox(height: WsSpace.s200),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Open details',
                  style: WsType.paragraphXsmall.copyWith(
                    color: c.contentAccent,
                  ),
                ),
                const SizedBox(width: WsSpace.s100),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: c.contentAccent,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.title = 'No matching records',
    this.description = 'New records will appear here.',
    this.icon = Icons.inbox_outlined,
    this.action,
  });
  final String title, description;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: WsSpace.s400),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WsEmptyState(icon: icon, title: title, message: description),
        ?action,
      ],
    ),
  );
}

class TableColumn {
  const TableColumn(this.label, this.cell, {this.numeric = false});
  final String label;
  final Widget Function(Json) cell;
  final bool numeric;
}

Widget cellText(dynamic data, {bool secondary = false}) => Text(
  value(data),
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(fontWeight: secondary ? FontWeight.w400 : FontWeight.w500),
);

class RecordTable extends StatefulWidget {
  const RecordTable({
    super.key,
    required this.rows,
    required this.columns,
    this.actions,
    this.emptyText = 'New records will appear here.',
  });
  final List<Json> rows;
  final List<TableColumn> columns;
  final Widget Function(Json)? actions;
  final String emptyText;
  @override
  State<RecordTable> createState() => _RecordTableState();
}

/// Desktop preserves the original data grid. Phone/tablet switches to a
/// field-labeled vertical list with a bounded visible window and all actions.
/// Known record identities keep status animation tied to the correct record.
class _RecordTableState extends State<RecordTable> {
  static const int _pageSize = 20;
  int _visible = _pageSize;
  int flex(TableColumn col) =>
      [
        'Route',
        'Notification',
        'Explanation',
        'Detail',
        'Driver',
        'Vehicle',
        'Email',
        'Fleet',
        'Progress',
        'Fulfillment',
      ].contains(col.label)
      ? 2
      : 1;

  String identity(Json r, int i) =>
      '${r['id'] ?? r['ride_id'] ?? r['order_id'] ?? r['delivery_id'] ?? r['user_id'] ?? r['currency'] ?? i}|${r['code'] ?? ''}';

  @override
  void didUpdateWidget(covariant RecordTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rows.length < oldWidget.rows.length) _visible = _pageSize;
  }

  Widget cell(Json r, int i, TableColumn c) => KeyedSubtree(
    key: ValueKey('${identity(r, i)}|${c.label}'),
    child: c.cell(r),
  );

  Widget mobile(BuildContext context) {
    final c = context.ws;
    final shown = widget.rows.take(_visible).toList();
    return WsStagger(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < shown.length; i++)
            WsStaggerItem(
              index: i,
              id: identity(shown[i], i),
              key: ValueKey('card-${identity(shown[i], i)}-$i'),
              child: Padding(
                padding: const EdgeInsets.only(bottom: WsSpace.s300),
                child: AdminPanel(
                  padding: const EdgeInsets.all(WsSpace.s300),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.columns.isNotEmpty) ...[
                        Text(
                          widget.columns.first.label,
                          style: WsType.labelSmall.copyWith(
                            color: c.contentSecondary,
                          ),
                        ),
                        const SizedBox(height: WsSpace.s100),
                        DefaultTextStyle(
                          style: WsType.headingSmall.copyWith(
                            color: c.contentPrimary,
                          ),
                          child: cell(shown[i], i, widget.columns.first),
                        ),
                        const WsDivider(),
                      ],
                      LayoutBuilder(
                        builder: (context, box) {
                          final colCount = box.maxWidth >= 460
                              ? 3
                              : box.maxWidth >= 260
                              ? 2
                              : 1;
                          final width =
                              (box.maxWidth - (colCount - 1) * WsSpace.s300) /
                              colCount;
                          return Wrap(
                            spacing: WsSpace.s300,
                            runSpacing: WsSpace.s300,
                            children: [
                              for (final col in widget.columns.skip(1))
                                SizedBox(
                                  width: width,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        col.label,
                                        style: WsType.paragraphXsmall.copyWith(
                                          color: c.contentSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: WsSpace.s100),
                                      cell(shown[i], i, col),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      if (widget.actions != null) ...[
                        const SizedBox(height: WsSpace.s300),
                        const WsDivider(),
                        const SizedBox(height: WsSpace.s200),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: widget.actions!(shown[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          Text(
            '${shown.length} of ${widget.rows.length} loaded records',
            style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary),
          ),
          if (shown.length < widget.rows.length) ...[
            const SizedBox(height: WsSpace.s200),
            WsButton(
              label: 'Show more records',
              kind: WsButtonKind.secondary,
              onPressed: () => setState(() => _visible += _pageSize),
            ),
          ],
        ],
      ),
    );
  }

  Widget desktop(BuildContext context, BoxConstraints box) {
    final wsColumns = <WsColumn>[
      for (final c in widget.columns)
        WsColumn(c.label, flex: flex(c), numeric: c.numeric),
      if (widget.actions != null) const WsColumn('Actions', flex: 2),
    ];
    final minimum =
        wsColumns.fold<int>(0, (sum, col) => sum + col.flex) * 112.0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: box.maxWidth < minimum ? minimum : box.maxWidth,
        child: WsDataTable(
          columns: wsColumns,
          rows: [
            for (var i = 0; i < widget.rows.length; i++)
              <Object>[
                for (final c in widget.columns) cell(widget.rows[i], i, c),
                if (widget.actions != null)
                  KeyedSubtree(
                    key: ValueKey('action-${identity(widget.rows[i], i)}'),
                    child: widget.actions!(widget.rows[i]),
                  ),
              ],
          ],
          emptyMessage: widget.emptyText,
          footer: Padding(
            padding: const EdgeInsets.all(WsSpace.s200),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                WsNumberTicker(
                  '${widget.rows.length}',
                  mode: WsTickerMode.fade,
                  style: WsType.paragraphXsmall.copyWith(
                    color: context.ws.contentSecondary,
                  ),
                ),
                Text(
                  ' loaded records',
                  style: WsType.paragraphXsmall.copyWith(
                    color: context.ws.contentSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final content = widget.rows.isEmpty
          ? EmptyState(description: widget.emptyText)
          : box.maxWidth < 680
          ? mobile(context)
          : desktop(context, box);
      return WsSwitcher(
        switchKey: widget.rows.isEmpty
            ? 'empty'
            : box.maxWidth < 680
            ? 'cards'
            : 'table',
        kind: WsSwitchKind.fade,
        child: content,
      );
    },
  );
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key, this.onRetry, this.onClose});
  final String message;
  final VoidCallback? onRetry, onClose;
  @override
  Widget build(BuildContext context) => WsBanner(
    title: 'Unable to complete the action',
    message: message,
    tone: WsTone.negative,
    actionLabel: onRetry == null ? null : 'Retry',
    onAction: onRetry,
    onDismiss: onClose,
  );
}

class FieldSpec {
  const FieldSpec(
    this.keyName,
    this.label, {
    this.initial = '',
    this.options,
    this.required = true,
    this.number = false,
    this.hint,
    this.multiline = false,
    this.secret = false,
    this.allowZero = false,
  });
  final String keyName, label, initial;
  final Map<String, String>? options;
  final String? hint;
  final bool required, number, multiline, secret, allowZero;
}

Future<Json?> editFields(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  String? subtitle,
  String action = 'Save',
  Future<void> Function(Json)? onSubmit,
}) async {
  return showWsDialog<Json>(
    context,
    barrierDismissible: false,
    builder: (_) => _FieldsDialog(
      title: title,
      fields: fields,
      subtitle: subtitle,
      action: action,
      onSubmit: onSubmit,
    ),
  );
}

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({
    required this.title,
    required this.fields,
    this.subtitle,
    required this.action,
    this.onSubmit,
  });
  final String title, action;
  final List<FieldSpec> fields;
  final String? subtitle;
  final Future<void> Function(Json)? onSubmit;
  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  final form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> ctrls;
  late final Map<String, String> choices;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    ctrls = {
      for (final f in widget.fields.where((f) => f.options == null))
        f.keyName: TextEditingController(text: f.initial),
    };
    choices = {
      for (final f in widget.fields.where((f) => f.options != null))
        f.keyName: f.options!.containsKey(f.initial)
            ? f.initial
            : f.options!.keys.first,
    };
  }

  @override
  void dispose() {
    for (final c in ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final data = <String, dynamic>{};
    for (final f in widget.fields) {
      final raw = f.options != null
          ? choices[f.keyName]!
          : (f.secret ? ctrls[f.keyName]!.text : ctrls[f.keyName]!.text.trim());
      data[f.keyName] = f.number ? int.tryParse(raw) : raw;
    }
    if (widget.onSubmit == null) {
      Navigator.pop(context, data);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSubmit!(data);
      if (mounted) Navigator.pop(context, data);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => WsAdminDialog(
    title: Text(widget.title),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.subtitle != null) ...[
            Text(
              widget.subtitle!,
              style: WsType.paragraphSmall.copyWith(
                color: context.ws.contentSecondary,
              ),
            ),
            const SizedBox(height: WsSpace.s400),
          ],
          if (error != null) ...[
            ErrorBanner(error!),
            const SizedBox(height: WsSpace.s400),
          ],
          for (final f in widget.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: WsSpace.s300),
              child: f.options != null
                  ? WsSelect<String>(
                      label: f.label,
                      value: choices[f.keyName],
                      options: [
                        for (final e in f.options!.entries)
                          WsSelectOption(value: e.key, label: e.value),
                      ],
                      onChanged: saving
                          ? null
                          : (v) => setState(() => choices[f.keyName] = v),
                    )
                  : WsAdminTextFormField(
                      controller: ctrls[f.keyName]!,
                      enabled: !saving,
                      multiline: f.multiline,
                      obscure: f.secret,
                      keyboardType: f.number
                          ? TextInputType.number
                          : TextInputType.text,
                      label: f.label,
                      hint: f.hint,
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (f.required && t.isEmpty) {
                          return 'This field is required';
                        }
                        if (f.number &&
                            t.isNotEmpty &&
                            (int.tryParse(t) == null ||
                                int.parse(t) < (f.allowZero ? 0 : 1))) {
                          return f.allowZero
                              ? 'Enter a non-negative whole number'
                              : 'Enter a positive whole number';
                        }
                        return null;
                      },
                    ),
            ),
        ],
      ),
    ),
    actions: [
      WsButton(
        label: 'Cancel',
        kind: WsButtonKind.secondary,
        onPressed: saving ? null : () => Navigator.pop(context),
      ),
      WsButton(
        label: widget.action,
        onPressed: saving ? null : submit,
        loading: saving,
      ),
    ],
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String text,
  String action,
) async =>
    await showWsDialog<bool>(
      context,
      builder: (ctx) => WsAdminDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          WsButton(
            label: 'Cancel',
            kind: WsButtonKind.secondary,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          WsButton(
            label: action,
            kind: WsButtonKind.danger,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    ) ??
    false;
