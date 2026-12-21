import 'package:material_ui/material_ui.dart';

class LCResponsive {
  static const double tabletBreakpoint = 680;
  static const double largeTabletBreakpoint = 980;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tabletBreakpoint;

  static bool isLargeTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= largeTabletBreakpoint;

  static int wordbookColumns(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= largeTabletBreakpoint) return 4;
    if (w >= tabletBreakpoint) return 3;
    return 2;
  }
}

/// Centers content cleanly on tablets while remaining edge-to-edge on phones.
class LCConstrainedBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const LCConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 760,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
