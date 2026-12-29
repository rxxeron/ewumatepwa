import 'package:flutter/material.dart';

/// Short fade with a slight rise, for every route.
///
/// Replaces Android's default zoom. The page underneath fades out first: the
/// bottom-bar screens have no background of their own, so without that both
/// pages would show through each other.
class EwuPageTransitionsBuilder extends PageTransitionsBuilder {
  const EwuPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  static final _fadeIn = CurveTween(curve: const Interval(0.15, 1, curve: Curves.easeOut));
  static final _fadeOut = Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: const Interval(0, 0.5)));
  static final _rise =
      Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: secondaryAnimation.drive(_fadeOut),
      child: FadeTransition(
        opacity: animation.drive(_fadeIn),
        child: SlideTransition(position: animation.drive(_rise), child: child),
      ),
    );
  }
}
