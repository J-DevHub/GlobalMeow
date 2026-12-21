import 'package:material_ui/material_ui.dart';

/// Renders the GlobalMeow mascot icon.
/// Uses the matching Golden Legend icon asset when the user holds an active 21-day streak medal.
class GlobalMeowMascotIcon extends StatelessWidget {
  final double size;
  final double borderRadius;
  final bool hasMedal;

  const GlobalMeowMascotIcon({
    super.key,
    this.size = 42,
    this.borderRadius = 13,
    this.hasMedal = false,
  });

  @override
  Widget build(BuildContext context) {
    final asset = hasMedal
        ? 'assets/images/globalmeow_icon_gold.png'
        : 'assets/images/globalmeow_icon.png';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: hasMedal
            ? [
                BoxShadow(
                  color: const Color(0xFFF5B935).withValues(alpha: 0.42),
                  blurRadius: size * 0.28,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
