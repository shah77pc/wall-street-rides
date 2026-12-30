import 'package:flutter/widgets.dart';

/// One component in the design gallery (`/design` route) and the generated design-system previews.
@immutable
class WsGalleryEntry {
  /// Creates a gallery entry.
  const WsGalleryEntry({required this.name, required this.group, required this.summary, required this.examples});

  /// Component class name, e.g. `WsButton`.
  final String name;

  /// Gallery section: Action, Input & control, Commerce, Data display, Feedback & status,
  /// Surfaces, Navigation, Data & tables, Tracking, Messaging, Motion.
  final String group;

  /// One sentence: what it is for.
  final String summary;

  /// Labeled examples covering the variants and states.
  final List<WsGalleryExample> examples;
}

/// A labeled example. [height] and [width] are the space the gallery reserves for it (logical px).
@immutable
class WsGalleryExample {
  /// Creates an example; [height] and [width] must be positive.
  const WsGalleryExample(this.label, this.builder, {this.height = 120, this.width = 440})
      : assert(height > 0 && width > 0, 'a gallery example needs a positive size');

  /// Caption shown above the example.
  final String label;

  /// Builds the example.
  final WidgetBuilder builder;

  /// Reserved height, logical px.
  final double height;

  /// Reserved width, logical px.
  final double width;
}
