import 'package:flutter/material.dart';
import '../theme.dart';

class AvatarWidget extends StatelessWidget {
  final String name;
  final String? colorHex;
  final double radius;
  final bool showStatus;
  final bool isOnline;

  const AvatarWidget({
    super.key,
    required this.name,
    this.colorHex,
    this.radius = 22,
    this.showStatus = false,
    this.isOnline = false,
  });

  Color get _color {
    final hex = colorHex;
    if (hex != null && hex.startsWith('#') && hex.length == 7) {
      return Color(int.parse('FF${hex.substring(1)}', radix: 16));
    }
    return AppColors.accentPrimary;
  }

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Stack(
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: _color,
          child: Text(
            initial,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: radius * 0.8,
            ),
          ),
        ),
        if (showStatus)
          Positioned(
            bottom: 1,
            right: 1,
            child: Container(
              width: radius * 0.55,
              height: radius * 0.55,
              decoration: BoxDecoration(
                color: isOnline ? AppColors.online : AppColors.offline,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.bgSecondary, width: 2),
                boxShadow: isOnline
                    ? [BoxShadow(color: AppColors.online.withValues(alpha: 0.5), blurRadius: 4)]
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}
