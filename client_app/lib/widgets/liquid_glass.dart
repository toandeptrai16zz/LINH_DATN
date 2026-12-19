import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';

/// Nền chuyển sắc động (Aurora/Mesh) giúp lớp kính phía trên khúc xạ mượt kiểu iOS Liquid Glass
class LiquidMeshBackground extends StatefulWidget {
  final Widget child;
  final bool isDark;

  const LiquidMeshBackground({
    super.key,
    required this.child,
    this.isDark = true,
  });

  @override
  State<LiquidMeshBackground> createState() => _LiquidMeshBackgroundState();
}

class _LiquidMeshBackgroundState extends State<LiquidMeshBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bgColors = widget.isDark
        ? const [Color(0xFF070B14), Color(0xFF0E172A), Color(0xFF0A0F1E)]
        : const [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF172554)];

    return Stack(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: bgColors,
            ),
          ),
        ),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value * 2 * math.pi;
              return Stack(
                children: [
                  _GlowOrb(
                    alignment: Alignment(
                      -0.75 + 0.25 * math.sin(t),
                      -0.75 + 0.20 * math.cos(t),
                    ),
                    size: 300,
                    color: const Color(0xFF38BDF8).withValues(alpha: widget.isDark ? 0.30 : 0.40),
                  ),
                  _GlowOrb(
                    alignment: Alignment(
                      0.80 + 0.20 * math.cos(t * 0.8),
                      -0.10 + 0.28 * math.sin(t * 0.8),
                    ),
                    size: 280,
                    color: const Color(0xFF818CF8).withValues(alpha: widget.isDark ? 0.26 : 0.34),
                  ),
                  _GlowOrb(
                    alignment: Alignment(
                      -0.25 + 0.30 * math.sin(t * 0.6),
                      0.85 + 0.15 * math.cos(t * 0.6),
                    ),
                    size: 310,
                    color: const Color(0xFF2DD4BF).withValues(alpha: widget.isDark ? 0.20 : 0.28),
                  ),
                ],
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final Alignment alignment;
  final double size;
  final Color color;

  const _GlowOrb({
    required this.alignment,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
            stops: const [0.0, 0.72],
          ),
        ),
      ),
    );
  }
}

/// Khối kính lỏng với hiệu ứng blur + độ bóng specular ở góc trên-trái
class LiquidGlassBox extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final Color tint;
  final double opacity;
  final bool highlightBorder;

  const LiquidGlassBox({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.blur = 16,
    this.padding,
    this.tint = Colors.white,
    this.opacity = 0.14,
    this.highlightBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBlur = blur.clamp(0.0, 20.0);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: effectiveBlur, sigmaY: effectiveBlur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: (opacity + 0.08).clamp(0.0, 1.0)),
                  tint.withValues(alpha: (opacity * 0.35).clamp(0.0, 1.0)),
                ],
              ),
              border: Border.all(
                color: highlightBorder
                    ? Colors.white.withValues(alpha: 0.28)
                    : Colors.white.withValues(alpha: 0.14),
                width: 1.15,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Nút bấm kính có độ nhún vật lý lò xo kiểu iOS
class LiquidGlassButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color tint;
  final double opacity;
  final bool isLoading;

  const LiquidGlassButton({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = 20,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
    this.tint = Colors.white,
    this.opacity = 0.18,
    this.isLoading = false,
  });

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.isLoading || widget.onTap == null;
    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: disabled
          ? null
          : (_) {
              setState(() => _pressed = false);
              widget.onTap?.call();
            },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: disabled ? 0.65 : (_pressed ? 0.85 : 1.0),
          duration: const Duration(milliseconds: 120),
          child: LiquidGlassBox(
            borderRadius: widget.borderRadius,
            blur: 20,
            padding: widget.padding,
            tint: widget.tint,
            opacity: widget.opacity,
            child: Center(
              child: widget.isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô nhập liệu kính mờ có viền phát sáng khi focus
class LiquidGlassTextField extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final bool obscureText;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final bool readOnly;

  const LiquidGlassTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.obscureText = false,
    this.suffixIcon,
    this.keyboardType,
    this.onChanged,
    this.readOnly = false,
  });

  @override
  State<LiquidGlassTextField> createState() => _LiquidGlassTextFieldState();
}

class _LiquidGlassTextFieldState extends State<LiquidGlassTextField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => _focused = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: _focused ? 0.14 : 0.08),
        border: Border.all(
          color: _focused
              ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.18),
          width: _focused ? 1.4 : 1.0,
        ),
        boxShadow: _focused
            ? [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.22),
                  blurRadius: 16,
                ),
              ]
            : [],
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        obscureText: widget.obscureText,
        keyboardType: widget.keyboardType,
        onChanged: widget.onChanged,
        readOnly: widget.readOnly,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        cursorColor: const Color(0xFF38BDF8),
        decoration: InputDecoration(
          hintText: widget.hintText,
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
          prefixIcon: Icon(
            widget.prefixIcon,
            color: _focused ? const Color(0xFF38BDF8) : Colors.white70,
            size: 20,
          ),
          suffixIcon: widget.suffixIcon,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }
}

/// Hiển thị thông báo nổi dạng Liquid Glass đồng bộ cho toàn bộ ứng dụng
void showLiquidGlassSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isSuccess = false,
  Duration duration = const Duration(seconds: 3),
}) {
  final color = isError
      ? const Color(0xFFFB7185)
      : isSuccess
          ? const Color(0xFF34D399)
          : const Color(0xFF38BDF8);

  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      content: LiquidGlassBox(
        borderRadius: 18,
        blur: 20,
        tint: color,
        opacity: 0.24,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : isSuccess
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
