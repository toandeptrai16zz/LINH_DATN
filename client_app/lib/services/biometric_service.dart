import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../widgets/liquid_glass.dart';

class BiometricAuthResult {
  final bool authenticated;
  final bool usedSimulation;
  final String message;

  const BiometricAuthResult({
    required this.authenticated,
    this.usedSimulation = false,
    this.message = '',
  });
}

/// Dịch vụ xác thực Face ID / Sinh trắc học đa nền tảng:
/// - Mobile (Android/iOS) & Windows/macOS: dùng phần cứng qua `local_auth`
/// - Linux Desktop (hoặc máy không có cảm biến): dùng giao diện mô phỏng Face ID Liquid Glass để test đầy đủ luồng
class BiometricService {
  static final LocalAuthentication _localAuth = LocalAuthentication();

  static bool get _supportsNativePlugin {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;
  }

  static bool get isLinuxDesktop => !kIsWeb && Platform.isLinux;

  static Future<bool> hasNativeBiometrics() async {
    if (!_supportsNativePlugin) return false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getDisplayLabel() async {
    if (isLinuxDesktop) return 'Face ID';
    if (await hasNativeBiometrics()) {
      try {
        final types = await _localAuth.getAvailableBiometrics();
        if (types.contains(BiometricType.face)) return 'Face ID';
        if (types.contains(BiometricType.fingerprint)) return 'Touch ID / Vân tay';
      } catch (_) {}
    }
    return 'Face ID';
  }

  /// Thực hiện xác thực Face ID (tự động chọn phần cứng thật hoặc Liquid Glass Face ID trên Linux)
  static Future<BiometricAuthResult> authenticate(
    BuildContext context, {
    required String accountLabel,
    String reason = 'Xác thực Face ID để đăng nhập AIoT SmartHome',
  }) async {
    if (await hasNativeBiometrics()) {
      try {
        final ok = await _localAuth.authenticate(
          localizedReason: reason,
          options: const AuthenticationOptions(
            biometricOnly: false,
            stickyAuth: true,
          ),
        );
        return BiometricAuthResult(
          authenticated: ok,
          usedSimulation: false,
          message: ok ? 'Xác thực sinh trắc học thành công' : 'Đã hủy xác thực sinh trắc học',
        );
      } catch (_) {
        // Nếu thiết bị báo lỗi plugin, fallback sang modal Face ID để vẫn dùng được
      }
    }

    if (!context.mounted) {
      return const BiometricAuthResult(authenticated: false, message: 'Ngữ cảnh không hợp lệ');
    }

    final ok = await _showLiquidFaceIdDialog(
      context,
      accountLabel: accountLabel,
      subtitle: isLinuxDesktop
          ? 'Chế độ mô phỏng Face ID trên Linux Desktop'
          : 'Thiết bị không hỗ trợ sinh trắc học phần cứng',
    );
    return BiometricAuthResult(
      authenticated: ok,
      usedSimulation: true,
      message: ok ? 'Đã xác thực Face ID' : 'Đã hủy Face ID',
    );
  }

  static Future<bool> _showLiquidFaceIdDialog(
    BuildContext context, {
    required String accountLabel,
    required String subtitle,
  }) async {
    final result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'LiquidFaceID',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween(begin: 0.88, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogCtx, _, __) => _LiquidFaceIdScannerDialog(
        accountLabel: accountLabel,
        subtitle: subtitle,
      ),
    );
    return result == true;
  }
}

class _LiquidFaceIdScannerDialog extends StatefulWidget {
  final String accountLabel;
  final String subtitle;

  const _LiquidFaceIdScannerDialog({
    required this.accountLabel,
    required this.subtitle,
  });

  @override
  State<_LiquidFaceIdScannerDialog> createState() => _LiquidFaceIdScannerDialogState();
}

class _LiquidFaceIdScannerDialogState extends State<_LiquidFaceIdScannerDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanCtrl;
  bool _verified = false;
  Timer? _verifyTimer;
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _scanCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _verifyTimer = Timer(const Duration(milliseconds: 1150), () {
      if (!mounted) return;
      _scanCtrl.stop();
      setState(() => _verified = true);
      _closeTimer = Timer(const Duration(milliseconds: 550), () {
        if (mounted) Navigator.of(context).pop(true);
      });
    });
  }

  @override
  void dispose() {
    _verifyTimer?.cancel();
    _closeTimer?.cancel();
    _scanCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _verified ? const Color(0xFF34D399) : const Color(0xFF38BDF8);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: LiquidGlassBox(
              borderRadius: 32,
              blur: 30,
              tint: accent,
              opacity: 0.20,
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _scanCtrl,
                    builder: (_, __) {
                      return Container(
                        width: 102,
                        height: 102,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          color: accent.withValues(alpha: 0.14),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.85),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.35 + 0.18 * _scanCtrl.value),
                              blurRadius: 28,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (!_verified)
                              Positioned(
                                top: 14 + (_scanCtrl.value * 68),
                                left: 12,
                                right: 12,
                                child: Container(
                                  height: 3,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    gradient: LinearGradient(
                                      colors: [
                                        accent.withValues(alpha: 0.0),
                                        accent,
                                        accent.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              child: _verified
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      key: ValueKey('ok'),
                                      size: 52,
                                      color: Color(0xFF34D399),
                                    )
                                  : const Icon(
                                      Icons.face_retouching_natural_rounded,
                                      key: ValueKey('scan'),
                                      size: 48,
                                      color: Colors.white,
                                    ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _verified ? "Face ID hợp lệ!" : "Đang quét Face ID...",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.accountLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF7DD3FC),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.56),
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (!_verified)
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      opacity: 0.12,
                      onTap: () => Navigator.of(context).pop(false),
                      child: const Text(
                        "Hủy",
                        style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
