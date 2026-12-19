import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../widgets/liquid_glass.dart';
import '../home/dashboard_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final TextEditingController _passController = TextEditingController();

  bool _isLoading = false;
  bool _isSendingOtp = false;
  bool _otpSent = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _otpController.dispose();
    _passController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showLiquidGlassSnackBar(
        context,
        "Vui lòng nhập Email hợp lệ để nhận mã.",
        isError: true,
      );
      return;
    }

    setState(() => _isSendingOtp = true);
    final result = await AuthService.sendOtp(email);
    if (!mounted) return;

    setState(() {
      _isSendingOtp = false;
      if (result['success'] == true) _otpSent = true;
    });

    showLiquidGlassSnackBar(
      context,
      result['message'] ?? (result['success'] == true ? "Đã gửi mã OTP!" : "Lỗi gửi OTP"),
      isSuccess: result['success'] == true,
      isError: result['success'] != true,
    );
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final otp = _otpController.text.trim();
    final pass = _passController.text.trim();

    if (name.isEmpty || email.isEmpty || otp.isEmpty || pass.isEmpty) {
      showLiquidGlassSnackBar(
        context,
        "Vui lòng điền đầy đủ tất cả các trường!",
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);
    final result = await AuthService.register(email, name, pass, otp);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      showLiquidGlassSnackBar(context, "Đăng ký thành công!", isSuccess: true);
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
        (route) => false,
      );
    } else {
      showLiquidGlassSnackBar(context, result['message'] ?? "Lỗi đăng ký", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: LiquidMeshBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LiquidGlassButton(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(10),
                  opacity: 0.14,
                  onTap: () => Navigator.pop(context),
                  child: const SizedBox(
                    width: 24,
                    child: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  "Tạo Tài Khoản",
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  "Kết nối và quản lý toàn bộ thiết bị AIoT trong một chạm.",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 13.5),
                ),
                const SizedBox(height: 24),
                LiquidGlassBox(
                  borderRadius: 30,
                  blur: 26,
                  opacity: 0.13,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiquidGlassTextField(
                        controller: _nameController,
                        hintText: "Họ và Tên",
                        prefixIcon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: LiquidGlassTextField(
                              controller: _emailController,
                              hintText: "Email nhận OTP",
                              prefixIcon: Icons.mail_outline_rounded,
                              keyboardType: TextInputType.emailAddress,
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 104,
                            child: LiquidGlassButton(
                              tint: const Color(0xFF38BDF8),
                              opacity: 0.30,
                              borderRadius: 18,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              isLoading: _isSendingOtp,
                              onTap: _sendOtp,
                              child: Text(
                                _otpSent ? "Gửi lại" : "Gửi OTP",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        child: _otpSent
                            ? Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: LiquidGlassTextField(
                                  controller: _otpController,
                                  hintText: "Mã OTP (6 chữ số)",
                                  prefixIcon: Icons.verified_user_outlined,
                                  keyboardType: TextInputType.number,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 14),
                      LiquidGlassTextField(
                        controller: _passController,
                        hintText: "Mật khẩu",
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: Colors.white60,
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      const SizedBox(height: 24),
                      LiquidGlassButton(
                        tint: const Color(0xFF38BDF8),
                        opacity: 0.34,
                        borderRadius: 20,
                        isLoading: _isLoading,
                        onTap: _register,
                        child: const Text(
                          "Hoàn Tất Đăng Ký",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
