import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../widgets/liquid_glass.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _otpSent = false;
  bool _loading = false;
  bool _obscurePw = true;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showLiquidGlassSnackBar(context, "Vui lòng nhập email hợp lệ!", isError: true);
      return;
    }

    setState(() => _loading = true);
    final res = await AuthService.sendForgotPasswordOtp(email);
    if (!mounted) return;
    setState(() => _loading = false);

    if (res['success'] == true) {
      setState(() => _otpSent = true);
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Đã gửi mã OTP tới $email!",
        isSuccess: true,
      );
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Không thể gửi mã OTP",
        isError: true,
      );
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    final otp = _otpController.text.trim();
    final pw = _passwordController.text.trim();
    final confirm = _confirmController.text.trim();

    if (otp.length < 6) {
      showLiquidGlassSnackBar(context, "Vui lòng nhập đủ mã OTP 6 số!", isError: true);
      return;
    }
    if (pw.length < 6) {
      showLiquidGlassSnackBar(context, "Mật khẩu mới cần tối thiểu 6 ký tự!", isError: true);
      return;
    }
    if (pw != confirm) {
      showLiquidGlassSnackBar(context, "Mật khẩu xác nhận không khớp!", isError: true);
      return;
    }

    setState(() => _loading = true);
    final res = await AuthService.resetPasswordWithOtp(email, otp, pw);
    if (!mounted) return;
    setState(() => _loading = false);

    if (res['success'] == true) {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Đặt lại mật khẩu thành công!",
        isSuccess: true,
      );
      Navigator.pop(context);
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Đặt lại mật khẩu thất bại",
        isError: true,
      );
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
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: LiquidGlassButton(
                    borderRadius: 16,
                    padding: const EdgeInsets.all(10),
                    opacity: 0.14,
                    onTap: () => Navigator.pop(context),
                    child: const SizedBox(
                      width: 24,
                      child: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF818CF8).withValues(alpha: 0.42),
                            blurRadius: 48,
                            spreadRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    LiquidGlassBox(
                      borderRadius: 40,
                      blur: 24,
                      tint: const Color(0xFF818CF8),
                      opacity: 0.22,
                      padding: const EdgeInsets.all(26),
                      child: Icon(
                        _otpSent ? Icons.mark_email_read_rounded : Icons.lock_reset_rounded,
                        size: 52,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  _otpSent ? "Nhập mã OTP & Mật khẩu mới" : "Quên mật khẩu?",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _otpSent
                      ? "Kiểm tra hộp thư Gmail ${_emailController.text.trim()} để lấy mã OTP 6 số (hiệu lực 5 phút)."
                      : "Nhập email gắn với tài khoản của bạn để nhận mã OTP đặt lại mật khẩu qua Gmail.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 26),
                LiquidGlassBox(
                  borderRadius: 28,
                  blur: 24,
                  opacity: 0.13,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiquidGlassTextField(
                        controller: _emailController,
                        hintText: "vidu@gmail.com",
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      if (_otpSent) ...[
                        const SizedBox(height: 12),
                        LiquidGlassTextField(
                          controller: _otpController,
                          hintText: "Mã OTP 6 số",
                          prefixIcon: Icons.pin_outlined,
                          keyboardType: TextInputType.number,
                        ),
                        const SizedBox(height: 12),
                        LiquidGlassTextField(
                          controller: _passwordController,
                          hintText: "Mật khẩu mới (>= 6 ký tự)",
                          prefixIcon: Icons.lock_outline_rounded,
                          obscureText: _obscurePw,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePw
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: Colors.white60,
                              size: 20,
                            ),
                            onPressed: () => setState(() => _obscurePw = !_obscurePw),
                          ),
                        ),
                        const SizedBox(height: 12),
                        LiquidGlassTextField(
                          controller: _confirmController,
                          hintText: "Nhập lại mật khẩu mới",
                          prefixIcon: Icons.lock_reset_rounded,
                          obscureText: _obscurePw,
                        ),
                      ],
                      const SizedBox(height: 18),
                      LiquidGlassButton(
                        tint: const Color(0xFF818CF8),
                        opacity: 0.34,
                        borderRadius: 20,
                        isLoading: _loading,
                        onTap: _otpSent ? _resetPassword : _sendOtp,
                        child: Text(
                          _otpSent ? "Xác nhận đổi mật khẩu" : "Gửi mã OTP qua Gmail",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (_otpSent) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: GestureDetector(
                            onTap: _loading ? null : _sendOtp,
                            child: const Text(
                              "Gửi lại mã OTP",
                              style: TextStyle(
                                color: Color(0xFF7DD3FC),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      "Bạn nhớ mật khẩu? ",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.68)),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Text(
                        "Đăng nhập ngay",
                        style: TextStyle(
                          color: Color(0xFF7DD3FC),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
