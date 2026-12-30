import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/input_controls/input_controls_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) => wsTestApp(child, brightness: Brightness.dark, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in inputControlsGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('WsCheck toggles and indeterminate goes to checked', (t) async {
    bool? value;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsCheck(value: value, label: 'All', onChanged: (v) => set(() => value = v)))));
    await t.tap(find.text('All'));
    await t.pump();
    expect(value, isTrue);
    await t.tap(find.text('All'));
    await t.pump();
    expect(value, isFalse);
  });

  testWidgets('WsRadioGroup selects on tap and moves with arrow keys, skipping disabled options', (t) async {
    String? value = 'a';
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsRadioGroup<String>(
          value: value,
          onChanged: (v) => set(() => value = v),
          options: const [WsRadioOption(value: 'a', label: 'A'), WsRadioOption(value: 'b', label: 'B', enabled: false), WsRadioOption(value: 'c', label: 'C')],
        ))));
    await t.tap(find.text('C'));
    await t.pump();
    expect(value, 'c');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(value, 'a');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(value, 'c');
  });

  testWidgets('WsSwitch toggles', (t) async {
    var on = false;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSwitch(value: on, label: 'Alerts', onChanged: (v) => set(() => on = v)))));
    await t.tap(find.text('Alerts'));
    await t.pump();
    expect(on, isTrue);
  });

  testWidgets('WsTextField clears, counts and reveals passwords', (t) async {
    final ctrl = TextEditingController(text: 'abc');
    final secret = TextEditingController(text: 'secret');
    addTearDown(ctrl.dispose);
    addTearDown(secret.dispose);
    await t.pumpWidget(_host(Column(children: [
      WsTextField(controller: ctrl, clearable: true, maxLength: 10, label: 'Code'),
      WsTextField(controller: secret, obscure: true, label: 'Password'),
    ])));
    expect(find.text('3/10'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Clear'));
    await t.pump();
    expect(ctrl.text, isEmpty);
    expect(find.text('0/10'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).last).obscureText, isTrue);
    await t.tap(find.bySemanticsLabel('Show password'));
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField).last).obscureText, isFalse);
  });

  testWidgets('WsPinCode reports completion with digits only', (t) async {
    String? done;
    await t.pumpWidget(_host(WsPinCode(length: 4, onCompleted: (v) => done = v)));
    await t.enterText(find.byType(TextField), '12a34');
    await t.pump();
    expect(done, '1234');
  });

  testWidgets('WsSelect opens and picks an option', (t) async {
    String? value;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSelect<String>(
          label: 'State',
          value: value,
          onChanged: (v) => set(() => value = v),
          options: const [WsSelectOption(value: 'CA', label: 'California'), WsSelectOption(value: 'NY', label: 'New York')],
        ))));
    await t.tap(find.text('Select'));
    await t.pumpAndSettle();
    await t.tap(find.text('New York'));
    await t.pumpAndSettle();
    expect(value, 'NY');
  });

  testWidgets('WsCheck exposes checked and mixed states and ignores taps when disabled', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(Column(children: [
      WsCheck(value: true, label: 'Gift wrap', onChanged: (_) => n++),
      WsCheck(value: null, label: 'Select all', onChanged: (_) => n++),
      const WsCheck(value: false, label: 'Email receipt', onChanged: null),
    ])));
    expect(t.getSemantics(find.bySemanticsLabel('Gift wrap')), isSemantics(hasCheckedState: true, isChecked: true, hasTapAction: true, isFocusable: true));
    expect(t.getSemantics(find.bySemanticsLabel('Select all')), isSemantics(hasCheckedState: true, isCheckStateMixed: true));
    await t.tap(find.text('Email receipt'), warnIfMissed: false);
    expect(n, 0);
    handle.dispose();
  });

  testWidgets('WsRadioGroup is one Tab stop on the selected option', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(Column(children: [
      WsRadioGroup<String>(
        value: 'b',
        onChanged: (_) {},
        options: const [WsRadioOption(value: 'a', label: 'Drop off'), WsRadioOption(value: 'b', label: 'Pickup'), WsRadioOption(value: 'c', label: 'In store')],
      ),
      WsButton(label: 'Continue', onPressed: () {}),
    ])));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(t.getSemantics(find.bySemanticsLabel('Pickup')), isSemantics(isFocused: true, isInMutuallyExclusiveGroup: true, isChecked: true, hasCheckedState: true));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(t.getSemantics(find.bySemanticsLabel('Continue')), isSemantics(isFocused: true));
    handle.dispose();
  });

  testWidgets('WsSwitch toggles from the keyboard and announces its state', (t) async {
    final handle = t.ensureSemantics();
    var on = false;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSwitch(value: on, label: 'Delivery alerts', onChanged: (v) => set(() => on = v)))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(on, isTrue);
    expect(t.getSemantics(find.bySemanticsLabel('Delivery alerts')), isSemantics(hasToggledState: true, isToggled: true));
    handle.dispose();
  });

  testWidgets('WsTextField shows the error over the hint and keeps one labeled text node', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsTextField(label: 'ZIP code', hint: 'US only', errorText: 'Enter all 5 digits')));
    expect(find.text('Enter all 5 digits'), findsOneWidget);
    expect(find.text('US only'), findsNothing);
    expect(find.byIcon(Icons.error_rounded), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('ZIP code')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsSelect opens from the keyboard, closes on Escape and reports expanded', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsSelect<String>(
      label: 'State',
      value: 'CA',
      onChanged: (_) {},
      options: const [WsSelectOption(value: 'CA', label: 'California'), WsSelectOption(value: 'NY', label: 'New York')],
    )));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('New York'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('State, California')), isSemantics(hasExpandedState: true, isExpanded: true));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('New York'), findsNothing);
    handle.dispose();
  });

  testWidgets('WsMenu opens from its trigger and runs an item', (t) async {
    var copied = 0;
    await t.pumpWidget(_host(WsMenu(
      items: [WsMenuItem(label: 'Copy tracking number', onPressed: () => copied++), const WsMenuItem.divider(), WsMenuItem(label: 'Cancel order', destructive: true, onPressed: () {})],
      builder: (context, controller) => WsButton(label: 'More', onPressed: controller.open),
    )));
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('Copy tracking number'));
    await t.pumpAndSettle();
    expect(copied, 1);
  });

  testWidgets('WsSearchField shows recent searches when focused and reports a pick', (t) async {
    WsSearchSuggestion? picked;
    await t.pumpWidget(_host(WsSearchField(recent: const ['linen shirt'], onSuggestionSelected: (s) => picked = s)));
    await t.tap(find.byType(TextField));
    await t.pumpAndSettle();
    expect(find.text('RECENT SEARCHES'), findsOneWidget);
    await t.tap(find.text('linen shirt'));
    await t.pumpAndSettle();
    expect(picked?.label, 'linen shirt');
    expect(find.bySemanticsLabel('Clear search'), findsOneWidget);
  });

  testWidgets('WsSegmentedControl moves focus with the selection and supports Home and End', (t) async {
    final handle = t.ensureSemantics();
    var v = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSegmentedControl<int>(
          value: v,
          onChanged: (n) => set(() => v = n),
          segments: const [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List'), WsSegment(value: 2, label: 'Grid')],
        ))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.end);
    await t.pump();
    expect(v, 2);
    expect(t.getSemantics(find.bySemanticsLabel('Grid')), isSemantics(isFocused: true, isSelected: true));
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pump();
    expect(v, 0);
    handle.dispose();
  });

  testWidgets('WsSegmentedControl keeps its own track height inside a fixed-height parent', (t) async {
    await t.pumpWidget(_host(SizedBox(
      width: 240,
      height: 120,
      child: WsSegmentedControl<int>(value: 0, onChanged: (_) {}, segments: const [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List')]),
    )));
    final track = find.descendant(
      of: find.byType(WsSegmentedControl<int>),
      matching: find.byWidgetPredicate((w) => w is Container && w.padding == const EdgeInsets.all(WsSpace.s100)),
    );
    expect(track, findsOneWidget);
    expect(t.getSize(track).height, 44);
    expect(t.getSize(track).width, 240);
  });

  testWidgets('WsSegmentedControl changes with taps and arrow keys', (t) async {
    var v = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSegmentedControl<int>(
          value: v,
          onChanged: (n) => set(() => v = n),
          segments: const [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List')],
        ))));
    await t.tap(find.text('List'));
    await t.pumpAndSettle();
    expect(v, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(v, 0);
  });

  group('conventions', () {
    testWidgets('WsTextField grows its clear and reveal hit areas to tapTargetSize and defaults to wsMinTapTarget', (t) async {
      final ctrl = TextEditingController(text: 'abc');
      addTearDown(ctrl.dispose);
      final clear = find.ancestor(of: find.byIcon(Icons.cancel_rounded), matching: find.byType(WsPressable));
      final reveal = find.ancestor(of: find.byIcon(Icons.visibility_rounded), matching: find.byType(WsPressable));
      await t.pumpWidget(_host(WsTextField(controller: ctrl, clearable: true, obscure: true, label: 'Password')));
      expect(t.getSize(clear), const Size.square(wsMinTapTarget));
      expect(t.getSize(reveal), const Size.square(wsMinTapTarget));
      await t.pumpWidget(_host(WsTextField(controller: ctrl, clearable: true, obscure: true, label: 'Password', tapTargetSize: 56)));
      expect(t.getSize(clear), const Size.square(56));
      expect(t.getSize(reveal), const Size.square(56));
    });

    testWidgets('WsSegmentedControl grows each segment hit area to tapTargetSize', (t) async {
      const segments = [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List')];
      await t.pumpWidget(_host(SizedBox(width: 240, child: WsSegmentedControl<int>(value: 0, onChanged: (_) {}, segments: segments, tapTargetSize: 56))));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size!.height, 56);
        expect(e.size!.width, greaterThanOrEqualTo(56));
      }
      var v = 0;
      await t.pumpWidget(_host(SizedBox(width: 240, child: WsSegmentedControl<int>(value: 0, onChanged: (n) => v = n, segments: segments, tapTargetSize: 56))));
      await t.tapAt(t.getTopLeft(find.byType(WsPressable).last) + const Offset(WsSpace.s400, 1));
      expect(v, 1, reason: 'the top edge of the grown hit area takes the tap');
    });

    testWidgets('WsCheck and WsSwitch without onChanged take no focus and report enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const Column(mainAxisSize: MainAxisSize.min, children: [
        WsCheck(value: false, label: 'Email receipt', onChanged: null),
        WsSwitch(value: true, label: 'Delivery alerts', onChanged: null),
      ])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsPressable>(), isNull);
      expect(t.getSemantics(find.bySemanticsLabel('Email receipt')), isSemantics(hasCheckedState: true, isChecked: false, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Delivery alerts')), isSemantics(hasToggledState: true, isToggled: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsRadioGroup without onChanged ignores taps and arrows and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsRadioGroup<String>(
        value: 'a',
        onChanged: null,
        options: [WsRadioOption(value: 'a', label: 'Drop off'), WsRadioOption(value: 'b', label: 'Pickup')],
      )));
      await t.tap(find.text('Pickup'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(t.getSemantics(find.bySemanticsLabel('Drop off')), isSemantics(isChecked: true, hasCheckedState: true, hasEnabledState: true, isEnabled: false, hasTapAction: false, isFocused: false));
      expect(t.getSemantics(find.bySemanticsLabel('Pickup')), isSemantics(isChecked: false, hasCheckedState: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsRadioGroup disabled option ignores taps and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final picked = <String>[];
      await t.pumpWidget(_host(WsRadioGroup<String>(
        value: 'a',
        onChanged: picked.add,
        options: const [WsRadioOption(value: 'a', label: 'Drop off'), WsRadioOption(value: 'b', label: 'Pickup', enabled: false)],
      )));
      await t.tap(find.text('Pickup'), warnIfMissed: false);
      await t.tap(find.text('Drop off'));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(picked, ['a'], reason: 'the arrow finds no other enabled option');
      expect(t.getSemantics(find.bySemanticsLabel('Pickup')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsSegmentedControl without onChanged ignores taps and keys and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsSegmentedControl<int>(value: 0, onChanged: null, segments: [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List')])));
      await t.tap(find.text('List'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(t.getSemantics(find.bySemanticsLabel('Map')), isSemantics(isSelected: true, hasEnabledState: true, isEnabled: false, hasTapAction: false, isFocused: false));
      expect(t.getSemantics(find.bySemanticsLabel('List')), isSemantics(isSelected: false, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsTextField disabled takes no focus, hides the clear button and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final ctrl = TextEditingController(text: 'abc');
      final focus = FocusNode();
      addTearDown(ctrl.dispose);
      addTearDown(focus.dispose);
      await t.pumpWidget(_host(WsTextField(controller: ctrl, focusNode: focus, clearable: true, enabled: false, label: 'Code')));
      await t.tap(find.byType(TextField), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(focus.hasFocus, isFalse);
      expect(find.byIcon(Icons.cancel_rounded), findsNothing);
      expect(t.getSemantics(find.bySemanticsLabel(RegExp('Code'))), isSemantics(isTextField: true, hasEnabledState: true, isEnabled: false));
      handle.dispose();
    });

    testWidgets('WsSelect without onChanged does not open and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsSelect<String>(label: 'State', value: 'CA', onChanged: null, options: [WsSelectOption(value: 'CA', label: 'California'), WsSelectOption(value: 'NY', label: 'New York')])));
      await t.tap(find.text('California'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('New York'), findsNothing);
      expect(t.getSemantics(find.bySemanticsLabel('State, California')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsRadioGroup in a row moves to the next option with ArrowLeft in RTL', (t) async {
      String? value = 'a';
      await t.pumpWidget(_host(
        StatefulBuilder(builder: (c, set) => WsRadioGroup<String>(
              value: value,
              axis: Axis.horizontal,
              onChanged: (v) => set(() => value = v),
              options: const [WsRadioOption(value: 'a', label: 'A'), WsRadioOption(value: 'b', label: 'B'), WsRadioOption(value: 'c', label: 'C')],
            )),
        textDirection: TextDirection.rtl,
      ));
      expect(t.getCenter(find.text('A')).dx, greaterThan(t.getCenter(find.text('B')).dx));
      await t.tap(find.text('A'));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(value, 'b');
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(value, 'a');
    });

    testWidgets('WsSegmentedControl lays out right to left and moves next with ArrowLeft in RTL', (t) async {
      var v = 0;
      await t.pumpWidget(_host(
        StatefulBuilder(builder: (c, set) => WsSegmentedControl<int>(
              value: v,
              onChanged: (n) => set(() => v = n),
              segments: const [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List'), WsSegment(value: 2, label: 'Grid')],
            )),
        textDirection: TextDirection.rtl,
      ));
      expect(t.getCenter(find.text('Map')).dx, greaterThan(t.getCenter(find.text('List')).dx));
      await t.tap(find.text('Map'));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pumpAndSettle();
      expect(v, 1);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(v, 0);
    });

    testWidgets('WsCheck puts its glyph at the right of the label in RTL', (t) async {
      await t.pumpWidget(_host(WsCheck(value: true, label: 'Gift wrap', onChanged: (_) {}), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.byType(WsCheckGlyph)).dx, greaterThan(t.getCenter(find.text('Gift wrap')).dx));
    });

    testWidgets('WsPinCode keeps the digits left to right in RTL', (t) async {
      await t.pumpWidget(_host(WsPinCode(length: 4, onCompleted: (_) {}), textDirection: TextDirection.rtl));
      await t.enterText(find.byType(TextField), '12');
      await t.pump();
      expect(t.getCenter(find.text('1')).dx, lessThan(t.getCenter(find.text('2')).dx));
    });

    testWidgets('WsSegmentedControl with no segments renders without error', (t) async {
      await t.pumpWidget(_host(WsSegmentedControl<int>(value: 0, onChanged: (_) {}, segments: const [])));
      expect(t.takeException(), isNull);
      expect(find.byType(WsPressable), findsNothing);
    });

    testWidgets('WsSegmentedControl with a value outside its segments selects the first', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(WsSegmentedControl<int>(value: 9, onChanged: (_) {}, segments: const [WsSegment(value: 0, label: 'Map'), WsSegment(value: 1, label: 'List')])));
      expect(t.takeException(), isNull);
      expect(t.getSemantics(find.bySemanticsLabel('Map')), isSemantics(isSelected: true));
      handle.dispose();
    });

    testWidgets('WsRadioGroup with no options renders and ignores arrows', (t) async {
      await t.pumpWidget(_host(WsRadioGroup<String>(value: null, onChanged: (_) {}, options: const [])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('WsPinCode keeps only digits up to its length and trims when the length shrinks', (t) async {
      final changes = <String>[];
      final done = <String>[];
      await t.pumpWidget(_host(WsPinCode(length: 6, onChanged: changes.add, onCompleted: done.add)));
      await t.enterText(find.byType(TextField), 'ab');
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await t.enterText(find.byType(TextField), '12-34 5678');
      await t.pump();
      expect(done, ['123456']);
      await t.pumpWidget(_host(WsPinCode(length: 4, onChanged: changes.add, onCompleted: done.add)));
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '1234');
      expect(find.text('5'), findsNothing);
      await t.pump();
      expect(changes.last, '1234');
      expect(done, ['123456']);
      expect(t.takeException(), isNull);
    });

    testWidgets('WsTextField with maxLength cuts longer input and counts to the limit', (t) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      await t.pumpWidget(_host(WsTextField(controller: ctrl, maxLength: 5, label: 'ZIP code')));
      await t.enterText(find.byType(TextField), '1234567');
      await t.pump();
      expect(ctrl.text, '12345');
      expect(find.text('5/5'), findsOneWidget);
    });

    testWidgets('WsSelect with a value outside its options shows the placeholder', (t) async {
      await t.pumpWidget(_host(WsSelect<String>(label: 'State', value: 'TX', placeholder: 'Choose a state', onChanged: (_) {}, options: const [WsSelectOption(value: 'CA', label: 'California')])));
      expect(find.text('Choose a state'), findsOneWidget);
      await t.pumpWidget(_host(WsSelect<String>(label: 'State', value: null, onChanged: (_) {}, options: const [])));
      await t.tap(find.text('Select'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('WsSwitch puts its thumb at the end of the track when on, in RTL too', (t) async {
      Future<void> check(TextDirection dir) async {
        await t.pumpWidget(_host(Center(child: WsSwitch(value: true, semanticLabel: 'Alerts', onChanged: (_) {})), textDirection: dir));
        await t.pumpAndSettle();
        final track = t.getRect(find.byType(AnimatedAlign));
        final thumb = t.getCenter(find.descendant(of: find.byType(AnimatedAlign), matching: find.byType(AnimatedContainer)));
        expect(dir == TextDirection.rtl ? thumb.dx < track.center.dx : thumb.dx > track.center.dx, isTrue, reason: '$dir');
      }

      await check(TextDirection.ltr);
      await check(TextDirection.rtl);
    });

    testWidgets('WsTextField hides a revealed password again when it becomes a password field again', (t) async {
      Widget field(bool obscure) => _host(WsTextField(label: 'Password', obscure: obscure));
      await t.pumpWidget(field(true));
      await t.tap(find.bySemanticsLabel('Show password'));
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
      await t.pumpWidget(field(false));
      await t.pumpWidget(field(true));
      expect(t.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
      expect(find.bySemanticsLabel('Show password'), findsOneWidget);
    });

    testWidgets('WsSelect closes its open list when it becomes disabled', (t) async {
      Widget select(ValueChanged<String>? onChanged) =>
          _host(WsSelect<String>(label: 'State', value: null, onChanged: onChanged, options: const [WsSelectOption(value: 'CA', label: 'California')]));
      await t.pumpWidget(select((_) {}));
      await t.tap(find.text('Select'));
      await t.pumpAndSettle();
      expect(find.text('California'), findsOneWidget);
      await t.pumpWidget(select(null));
      await t.pumpAndSettle();
      expect(find.text('California'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('WsSearchSuggestions cuts a long category instead of overflowing', (t) async {
      await t.pumpWidget(_host(const SizedBox(
        width: 320,
        child: WsSearchSuggestions(
          onSelected: _ignore,
          items: [WsSearchSuggestion(label: 'Running shoes', category: "Men's trail and road running shoes and accessories")],
        ),
      )));
      expect(t.takeException(), isNull);
      expect(t.getSize(find.textContaining("Men's trail")).width, lessThanOrEqualTo(320 / 3));
    });
  });
}

void _ignore(WsSearchSuggestion _) {}
