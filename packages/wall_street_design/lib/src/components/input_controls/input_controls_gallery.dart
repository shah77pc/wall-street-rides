import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../action/buttons.dart';
import 'choice_controls.dart';
import 'text_inputs.dart';

void _noop() {}
void _set<T>(T _) {}

// Gives an example a text controller created once and disposed with it, so rebuilding the gallery
// neither leaks controllers nor resets what the field shows.
class _WithText extends StatefulWidget {
  const _WithText(this.text, this.builder);

  final String text;
  final Widget Function(TextEditingController controller) builder;

  @override
  State<_WithText> createState() => _WithTextState();
}

class _WithTextState extends State<_WithText> {
  late final TextEditingController _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}

/// Gallery entries for the 'input_controls' section, in display order.
final List<WsGalleryEntry> inputControlsGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsCheck',
    group: 'Input & control',
    summary: 'Checkbox with label and description; checked, unchecked, indeterminate, error and disabled.',
    examples: [
      WsGalleryExample('States', (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsCheck(value: true, onChanged: _set, label: 'Gift wrap this order', description: r'Adds a note card. $4.99'),
            WsCheck(value: false, onChanged: _set, label: 'Save this address for next time'),
            WsCheck(value: null, onChanged: _set, label: 'Select all items in bag'),
            WsCheck(value: false, onChanged: _set, label: 'I agree to the return policy', error: true),
            WsCheck(value: true, onChanged: null, label: 'Email receipt (required)'),
          ]), height: 270),
      WsGalleryExample('Group', (_) => const WsCheckGroup(
            legend: 'Notify me about',
            description: 'We send at most one message per order update.',
            errorText: 'Choose at least one',
            children: [
              WsCheck(value: false, onChanged: _set, label: 'Out for delivery'),
              WsCheck(value: false, onChanged: _set, label: 'Delivered'),
            ],
          ), height: 190),
    ],
  ),
  WsGalleryEntry(
    name: 'WsRadioGroup',
    group: 'Input & control',
    summary: 'Single choice from a short list, with descriptions and arrow-key navigation.',
    examples: [
      WsGalleryExample('Vertical with descriptions', (_) => const WsRadioGroup<String>(
            label: 'Return method',
            value: 'drop',
            onChanged: _set,
            options: [
              WsRadioOption(value: 'drop', label: 'Drop off at UPS', description: 'Free. Print-free QR code.'),
              WsRadioOption(value: 'pickup', label: 'Schedule a pickup', description: r'$5.99, deducted from your refund.'),
              WsRadioOption(value: 'store', label: 'Return in store', description: 'Not available in your area', enabled: false),
            ],
          ), height: 230),
      WsGalleryExample('Horizontal', (_) => const WsRadioGroup<String>(
            value: 'm',
            onChanged: _set,
            axis: Axis.horizontal,
            options: [WsRadioOption(value: 'm', label: 'Men'), WsRadioOption(value: 'w', label: 'Women'), WsRadioOption(value: 'u', label: 'Unisex')],
          ), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSwitch',
    group: 'Input & control',
    summary: 'On/off setting that takes effect immediately.',
    examples: [
      WsGalleryExample('Settings', (_) => const Column(children: [
            WsSwitch(value: true, onChanged: _set, label: 'Delivery notifications', description: 'Out for delivery and delivered alerts'),
            WsSwitch(value: false, onChanged: _set, label: 'Dark map at night'),
            WsSwitch(value: true, onChanged: null, label: 'Order emails', description: 'Required for receipts'),
          ]), height: 200),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTextField',
    group: 'Input & control',
    summary: 'Text input with label, hint, validation, prefix and suffix, clear, counter, password and multiline.',
    examples: [
      WsGalleryExample('Default and hint', (_) => WsTextField(label: 'Street address', placeholder: '123 Main St', hint: 'We deliver to US addresses only')),
      WsGalleryExample('Error', (_) => _WithText('9021', (c) => WsTextField(label: 'ZIP code', controller: c, errorText: 'Enter all 5 digits of your ZIP code', keyboardType: TextInputType.number))),
      WsGalleryExample('Success with clear', (_) => _WithText('WELCOME15', (c) => WsTextField(label: 'Promo code', controller: c, successText: '15% off applied to your bag', clearable: true))),
      WsGalleryExample('Prefix and suffix', (_) => _WithText('120', (c) => WsTextField(label: 'Max price', prefixText: r'$', suffixText: 'USD', controller: c)), height: 90),
      WsGalleryExample('Password', (_) => _WithText('hunter22', (c) => WsTextField(label: 'Password', obscure: true, controller: c)), height: 90),
      WsGalleryExample('Multiline with counter', (_) => WsTextField(label: 'Note for the courier', placeholder: 'Gate code, building entrance…', multiline: true, maxLength: 140), height: 170),
      WsGalleryExample('Disabled', (_) => _WithText('jordan@example.com', (c) => WsTextField(label: 'Email', controller: c, enabled: false)), height: 90),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPinCode',
    group: 'Input & control',
    summary: 'One-time code boxes with paste and autofill support.',
    examples: [
      WsGalleryExample('Six digits', (_) => const WsPinCode(label: 'Enter the code we texted to (•••) •••-4821'), height: 100),
      WsGalleryExample('Error', (_) => const WsPinCode(length: 4, errorText: "That code didn't match. Try again or resend it."), height: 100),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSelect',
    group: 'Input & control',
    summary: 'Choose one option from a list that opens below the field.',
    examples: [
      WsGalleryExample('Placeholder', (_) => WsSelect<String>(label: 'State', placeholder: 'Choose a state', value: null, onChanged: _set, options: const [
            WsSelectOption(value: 'CA', label: 'California'),
            WsSelectOption(value: 'NY', label: 'New York'),
          ]), height: 90),
      WsGalleryExample('Selected', (_) => WsSelect<String>(label: 'Sort by', value: 'new', onChanged: _set, options: const [
            WsSelectOption(value: 'new', label: 'Newest', icon: Icons.schedule_rounded),
            WsSelectOption(value: 'low', label: 'Price: low to high', icon: Icons.south_rounded),
          ]), height: 90),
      WsGalleryExample('Error', (_) => WsSelect<String>(label: 'Size', value: null, onChanged: _set, errorText: 'Choose a size to add this to your bag', options: const [WsSelectOption(value: 'M', label: 'M')])),
      WsGalleryExample('Disabled', (_) => WsSelect<String>(label: 'Country', value: 'US', onChanged: null, hint: 'We ship within the United States', options: const [WsSelectOption(value: 'US', label: 'United States')])),
    ],
  ),
  WsGalleryEntry(
    name: 'WsMenu',
    group: 'Input & control',
    summary: 'A list of actions anchored to a trigger, with icons, dividers, submenus and destructive items.',
    examples: [
      WsGalleryExample('Order actions (open it to see the list)', (_) => WsMenu(
            items: const [
              WsMenuItem(label: 'Track order', icon: Icons.location_on_rounded, onPressed: _noop),
              WsMenuItem(label: 'Copy tracking number', icon: Icons.content_copy_rounded, onPressed: _noop),
              WsMenuItem(label: 'Share', icon: Icons.ios_share_rounded, children: [WsMenuItem(label: 'Copy link', onPressed: _noop)]),
              WsMenuItem.divider(),
              WsMenuItem(label: 'Cancel order', icon: Icons.cancel_rounded, onPressed: _noop, destructive: true),
            ],
            builder: (context, controller) => WsButton(label: 'More', onPressed: controller.open, kind: WsButtonKind.secondary, size: WsButtonSize.small, trailingIcon: Icons.expand_more_rounded),
          ), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSegmentedControl',
    group: 'Input & control',
    summary: 'Switch between 2–5 views of the same content with an animated indicator.',
    examples: [
      WsGalleryExample('Two segments', (_) => const WsSegmentedControl<String>(value: 'm', onChanged: _set, segments: [WsSegment(value: 'm', label: 'Men'), WsSegment(value: 'w', label: 'Women')]), height: 60),
      WsGalleryExample('With icons', (_) => const WsSegmentedControl<int>(value: 1, onChanged: _set, segments: [
            WsSegment(value: 0, label: 'Map', icon: Icons.map_rounded),
            WsSegment(value: 1, label: 'List', icon: Icons.view_list_rounded),
            WsSegment(value: 2, label: 'Grid', icon: Icons.grid_view_rounded),
          ]), height: 60),
      WsGalleryExample('With paragraph', (_) => const WsSegmentedControl<String>(value: 'std', onChanged: _set, segments: [
            WsSegment(value: 'std', label: 'Standard', paragraph: '3–5 days', icon: Icons.local_shipping_rounded),
            WsSegment(value: 'exp', label: 'Express', paragraph: 'Tomorrow', icon: Icons.bolt_rounded),
          ]), height: 70),
      WsGalleryExample('Spoken group label and tapTargetSize: 48', (_) => const WsSegmentedControl<String>(value: 'list', onChanged: _set, semanticLabel: 'Show orders as', tapTargetSize: 48, segments: [
            WsSegment(value: 'map', label: 'Map', icon: Icons.map_rounded),
            WsSegment(value: 'list', label: 'List', icon: Icons.view_list_rounded),
          ]), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSearchField',
    group: 'Input & control',
    summary: 'Catalog search pill with a search header, recent searches, query and product suggestions, and loading.',
    examples: [
      WsGalleryExample('Field', (_) => const Align(alignment: Alignment.topCenter, child: WsSearchField()), height: 60),
      WsGalleryExample('Typing, with clear', (_) => Align(alignment: Alignment.topCenter, child: _WithText('linen', (c) => WsSearchField(controller: c))), height: 60),
      WsGalleryExample('Typing, loading', (_) => Align(alignment: Alignment.topCenter, child: _WithText('linen', (c) => WsSearchField(controller: c, loading: true))), height: 60),
      WsGalleryExample('Search header', (_) => Align(alignment: Alignment.topCenter, child: _WithText('linen', (c) => WsSearchHeader(onBack: _noop, autofocus: false, controller: c, divider: true))), height: 80),
      WsGalleryExample('Queries and products', (_) => const Align(alignment: Alignment.topCenter, child: WsSearchSuggestions(
            query: 'linen',
            highlighted: 2,
            onSelected: _set,
            items: [
              WsSearchSuggestion(label: 'linen shirt', category: 'Men'),
              WsSearchSuggestion(label: 'linen pants', category: 'Women'),
              // Product design colors as data: they stand in for photos until the images load.
              WsSearchSuggestion(label: 'Linen wrap dress', detail: r'Women · $58', swatch: Color(0xFFC8B79E)),
              WsSearchSuggestion(label: 'Linen camp shirt', detail: r'Men · $64', swatch: Color(0xFF2F5D50)),
            ],
          )), height: 300),
      WsGalleryExample('Recent and loading', (_) => const Align(alignment: Alignment.topCenter, child: WsSearchSuggestions(
            loading: true,
            onSelected: _set,
            onClearRecent: _noop,
            items: [WsSearchSuggestion(label: 'linen shirt', recent: true), WsSearchSuggestion(label: 'noise cancelling headphones', recent: true)],
          )), height: 230),
    ],
  ),
];
