// Helpers shared by the data display and data tracking components. Not exported: the barrels
// export the components only.
import 'package:flutter/widgets.dart';

import '../../foundation/theme.dart';

/// [s], or null when it is null or only whitespace, so an empty name, place or label reads and
/// renders as no value at all.
String? wsNonBlank(String? s) => (s == null || s.trim().isEmpty) ? null : s;

/// Joins the non-blank [parts] with [separator], e.g. a spoken label from optional fields.
String wsJoinLabel(Iterable<String?> parts, {String separator = ', '}) => parts.map(wsNonBlank).whereType<String>().join(separator);

/// "1 row", "3 rows": [count] followed by [noun], with an "s" unless the count is one.
String wsCountLabel(int count, String noun) => '$count $noun${count == 1 ? '' : 's'}';

/// The standard 2px `focus-ring` outline, offset 2px outside a control with corners [radius]: the
/// same ring every `WsPressable` draws. Place it last in a [Stack] with `clipBehavior: Clip.none`.
Widget wsFocusRing(BuildContext context, BorderRadius radius) => Positioned(
      left: -_ringOutset,
      top: -_ringOutset,
      right: -_ringOutset,
      bottom: -_ringOutset,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: context.ws.focusRing, width: _ringWidth), borderRadius: radius.add(BorderRadius.circular(_ringOutset))),
        ),
      ),
    );

// The focus ring is a 2px stroke drawn 2px outside the control, so its outer edge sits 4px out.
const double _ringWidth = 2;
const double _ringOutset = _ringWidth + 2;
