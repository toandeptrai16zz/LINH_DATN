import 'package:flutter/material.dart';
import '../../widgets/liquid_glass.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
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
                const SizedBox(height: 26),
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
                    const LiquidGlassBox(
                      borderRadius: 40,
                      blur: 24,
                      tint: Color(0xFF818CF8),
                      opacity: 0.22,
                      padding: EdgeInsets.all(26),
                      child: Icon(Icons.lock_reset_rounded, size: 52, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                const Text(
                  "Quên mật khẩu?",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  "Nhập email gắn với tài khoản của bạn để nhận mã xác nhận đặt lại mật khẩu.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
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
                        hintText: "vidu@email.com",
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 18),
                      LiquidGlassButton(
                        tint: const Color(0xFF818CF8),
                        opacity: 0.34,
                        borderRadius: 20,
                        onTap: () {
                          final email = _emailController.text.trim();
                          if (email.isEmpty || !email.contains('@')) {
                            showLiquidGlassSnackBar(
                              context,
                              "Vui lòng nhập email hợp lệ!",
                              isError: true,
                            );
                            return;
                          }
                          showLiquidGlassSnackBar(
                            context,
                            "Đã gửi mã xác nhận tới $email!",
                            isSuccess: true,
                          );
                        },
                        child: const Text(
                          "Gửi mã xác nhận",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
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
