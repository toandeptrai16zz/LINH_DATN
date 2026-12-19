import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'liquid_glass.dart';

class DeviceCard extends StatelessWidget {
  final String name;
  final String room;
  final IconData icon;
  final bool isOn;
  final bool isOffline;
  final String statusText;
  final String? badgeText;
  final Color? badgeColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onToggle;
  final Color activeColor;

  const DeviceCard({
    super.key,
    required this.name,
    required this.room,
    required this.icon,
    this.isOn = false,
    this.isOffline = false,
    required this.statusText,
    this.badgeText,
    this.badgeColor,
    required this.onTap,
    this.onLongPress,
    this.onToggle,
    this.activeColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    final active = isOn && !isOffline;
    return GestureDetector(
      onTap: isOffline ? null : onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: active
              ? [BoxShadow(color: activeColor.withValues(alpha: 0.32), blurRadius: 22, spreadRadius: 1)]
              : [],
        ),
        child: LiquidGlassBox(
          borderRadius: 24,
          blur: 22,
          tint: active ? activeColor : Colors.white,
          opacity: active ? 0.24 : 0.11,
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: active
                          ? activeColor.withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      icon,
                      color: isOffline ? Colors.white38 : (active ? activeColor : Colors.white70),
                      size: 20,
                    ),
                  ),
                  if (!isOffline)
                    Transform.scale(
                      scale: 0.82,
                      child: CupertinoSwitch(
                        value: isOn,
                        activeTrackColor: activeColor,
                        onChanged: onToggle,
                      ),
                    )
                  else
                    const Icon(Icons.wifi_off_rounded, color: AppColors.offline, size: 20),
                ],
              ),
              const SizedBox(height: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      color: isOffline ? Colors.white38 : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          room,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.58), fontSize: 11.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badgeText != null && badgeText!.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: (badgeColor ?? activeColor).withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badgeText!,
                            style: TextStyle(
                              color: badgeColor ?? activeColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                isOffline ? "Offline" : statusText,
                style: TextStyle(
                  color: isOffline ? AppColors.offline : (active ? activeColor : Colors.white54),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
