/// Ride-domain motion compositions. Timing comes exclusively from the existing Wall Street
/// motion system and follows the platform reduce-motion preference.
library;

import 'package:flutter/material.dart';

import 'src/motion/motion_specs.dart';
import 'src/motion/primitives.dart';
import 'src/motion/transitions.dart';

/// Meaningful sheet/content expansion or collapse. Keep interactive elements stable.
class RideMotionPanel extends StatelessWidget {
  const RideMotionPanel({super.key, required this.child, this.alignment = Alignment.topCenter});
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final spec = WsMotion.expand.resolve(context);
    return AnimatedSize(
      duration: spec.duration,
      reverseDuration: spec.exitDuration,
      curve: spec.curve,
      alignment: alignment,
      clipBehavior: Clip.hardEdge,
      child: child,
    );
  }
}

/// A distinct page, step or tab replaces content using the shared-axis Wall Street transition.
/// The identity must be stable across polling and unrelated data refreshes.
class RideMotionPage extends StatelessWidget {
  const RideMotionPage({super.key, required this.identity, required this.child, this.reverse = false});
  final Object identity;
  final Widget child;
  final bool reverse;

  @override
  Widget build(BuildContext context) => WsSwitcher(
    switchKey: identity,
    kind: WsSwitchKind.axisX,
    reverse: reverse,
    child: child,
  );
}

/// First entrance of an important surface; reuse a stable key and avoid wrapping every row.
class RideMotionEntrance extends StatelessWidget {
  const RideMotionEntrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) => WsAppear(
    delay: WsMotion.staggerDelay(index < 0 ? 0 : index),
    child: child,
  );
}
