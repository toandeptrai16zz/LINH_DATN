import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../services/biometric_service.dart';
import '../../services/credential_storage_service.dart';
import '../../utils/constants.dart';
import '../../widgets/liquid_glass.dart';
import '../home/dashboard_screen.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passController = TextEditingController();

  late final AnimationController _entryCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isBiometricLoading = false;
  bool _cancelGoogleFlow = false;
  bool _obscurePassword = true;
  bool _rememberMe = true;

  List<SavedAccount> _savedAccounts = [];
  SavedAccount? _selectedSavedAccount;
  String _biometricLabel = 'Face ID';

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _fadeAnim = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutCubic);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutCubic));
    _entryCtrl.forward();
    _loadSavedAccounts();
  }

  Future<void> _loadSavedAccounts() async {
    final accounts = await CredentialStorageService.getSavedAccounts();
    final bioLabel = await BiometricService.getDisplayLabel();
    if (!mounted) return;
    setState(() {
      _savedAccounts = accounts;
      _biometricLabel = bioLabel;
      if (accounts.isNotEmpty) {
        _selectSavedAccount(accounts.first, updateState: false);
      } else {
        _selectedSavedAccount = null;
      }
    });
  }

  void _selectSavedAccount(SavedAccount account, {bool updateState = true}) {
    _selectedSavedAccount = account;
    _emailController.text = account.email;
    _passController.text = account.password ?? '';
    if (updateState && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _cancelGoogleFlow = true;
    _entryCtrl.dispose();
    _emailController.dispose();
    _passController.dispose();
    super.dispose();
  }

  void _goToDashboard() {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 480),
        pageBuilder: (_, __, ___) => const DashboardScreen(),
        transitionsBuilder: (_, animation, __, child) {
          final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curve,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(curve),
              child: child,
            ),
          );
        },
      ),
    );
  }

  void _showServerConfigDialog() {
    final TextEditingController urlController = TextEditingController(text: Constants.baseUrl);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ServerConfig',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(curved), child: child),
        );
      },
      pageBuilder: (dialogCtx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LiquidGlassBox(
              borderRadius: 28,
              blur: 28,
              opacity: 0.18,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.dns_rounded, color: Color(0xFF38BDF8), size: 22),
                      SizedBox(width: 10),
                      Text(
                        "Cấu hình Backend",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "Nhập URL Server (Local / Ngrok / Domain)",
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  LiquidGlassTextField(
                    controller: urlController,
                    hintText: "http://127.0.0.1:8000",
                    prefixIcon: Icons.link_rounded,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    "⚠️ Ví dụ: http://127.0.0.1:8000 hoặc https://domain.com",
                    style: TextStyle(color: Color(0xFFFBBF24), fontSize: 11.5),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          opacity: 0.10,
                          onTap: () => Navigator.pop(dialogCtx),
                          child: const Text(
                            "Hủy",
                            style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          tint: const Color(0xFF38BDF8),
                          opacity: 0.32,
                          onTap: () async {
                            await Constants.updateBaseUrl(urlController.text);
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (mounted) {
                              showLiquidGlassSnackBar(
                                context,
                                "Đã cập nhật: ${Constants.baseUrl}",
                                isSuccess: true,
                              );
                            }
                          },
                          child: const Text(
                            "Lưu lại",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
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
      ),
    );
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final pass = _passController.text.trim();

    // Nếu người dùng đã nhớ tài khoản Google mà chưa nhập mật khẩu -> cho phép đăng nhập nhanh bằng phiên đã nhớ
    if (pass.isEmpty &&
        _selectedSavedAccount != null &&
        _selectedSavedAccount!.email.toLowerCase() == email.toLowerCase()) {
      await _quickLoginAccount(_selectedSavedAccount!, useFaceId: false);
      return;
    }

    if (email.isEmpty || pass.isEmpty) {
      showLiquidGlassSnackBar(
        context,
        "Vui lòng nhập đầy đủ Email và Mật khẩu",
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);
    final result = await AuthService.login(
      email,
      pass,
      rememberAccount: _rememberMe,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      showLiquidGlassSnackBar(
        context,
        result['message'] ?? 'Đăng nhập thành công',
        isSuccess: true,
      );
      _goToDashboard();
    } else {
      showLiquidGlassSnackBar(
        context,
        result['message'] ?? 'Lỗi đăng nhập',
        isError: true,
      );
    }
  }

  Future<void> _quickLoginAccount(
    SavedAccount account, {
    required bool useFaceId,
  }) async {
    if (_isLoading || _isGoogleLoading || _isBiometricLoading) return;

    if (useFaceId) {
      setState(() => _isBiometricLoading = true);
      final bioResult = await BiometricService.authenticate(
        context,
        accountLabel: account.email,
      );
      if (!mounted) return;
      if (!bioResult.authenticated) {
        setState(() => _isBiometricLoading = false);
        showLiquidGlassSnackBar(context, bioResult.message);
        return;
      }
    } else {
      setState(() => _isLoading = true);
    }

    final res = await AuthService.quickLoginWithSavedAccount(account);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isBiometricLoading = false;
    });

    if (res['success'] == true) {
      showLiquidGlassSnackBar(
        context,
        res['message'] ?? 'Đăng nhập nhanh thành công!',
        isSuccess: true,
      );
      _goToDashboard();
    } else if (res['requiresReauth'] == true && account.isGoogle) {
      showLiquidGlassSnackBar(
        context,
        "Phiên đã hết hạn, đang mở lại Google để xác thực...",
      );
      await _startGoogleBrowserOAuth();
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message'] ?? 'Đăng nhập nhanh thất bại',
        isError: true,
      );
    }
  }

  Future<void> _handleGoogleButtonTap() async {
    if (_isGoogleLoading || _isLoading || _isBiometricLoading) return;

    final savedGoogle = await CredentialStorageService.getLastGoogleAccount();
    if (!mounted) return;

    if (savedGoogle != null) {
      _showSavedGooglePicker(savedGoogle);
    } else {
      await _startGoogleBrowserOAuth();
    }
  }

  void _showSavedGooglePicker(SavedAccount googleAccount) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: LiquidGlassBox(
          borderRadius: 30,
          blur: 28,
          opacity: 0.18,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    backgroundImage: googleAccount.avatarUrl.isNotEmpty
                        ? NetworkImage(googleAccount.avatarUrl)
                        : null,
                    child: googleAccount.avatarUrl.isEmpty
                        ? const Icon(Icons.person_rounded, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          googleAccount.fullName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          googleAccount.email,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (googleAccount.hasPassword)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF34D399).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "Đã nhớ MK",
                        style: TextStyle(
                          color: Color(0xFF6EE7B7),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              LiquidGlassButton(
                tint: const Color(0xFF38BDF8),
                opacity: 0.34,
                borderRadius: 18,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _quickLoginAccount(
                    googleAccount,
                    useFaceId: googleAccount.biometricEnabled,
                  );
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      googleAccount.biometricEnabled
                          ? Icons.face_retouching_natural_rounded
                          : Icons.flash_on_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      googleAccount.biometricEnabled
                          ? "Đăng nhập nhanh bằng $_biometricLabel"
                          : "Tiếp tục với Gmail đã nhớ",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              LiquidGlassButton(
                tint: Colors.white,
                opacity: 0.14,
                borderRadius: 18,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _startGoogleBrowserOAuth();
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.switch_account_rounded, color: Colors.white70, size: 19),
                    SizedBox(width: 8),
                    Text(
                      "Dùng tài khoản Google khác",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startGoogleBrowserOAuth() async {
    if (_isGoogleLoading || _isLoading) return;

    setState(() {
      _isGoogleLoading = true;
      _cancelGoogleFlow = false;
    });

    final result = await AuthService.loginWithGoogle(
      isCancelled: () => _cancelGoogleFlow || !mounted,
    );

    if (!mounted) return;
    setState(() => _isGoogleLoading = false);

    if (result['cancelled'] == true) {
      showLiquidGlassSnackBar(context, "Đã hủy đăng nhập Google");
      return;
    }

    if (result['success'] == true) {
      showLiquidGlassSnackBar(
        context,
        result['message'] ?? 'Đăng nhập Google thành công!',
        isSuccess: true,
      );
      _goToDashboard();
    } else {
      showLiquidGlassSnackBar(
        context,
        result['message'] ?? 'Đăng nhập Google thất bại',
        isError: true,
      );
    }
  }

  Future<void> _forgetAccount(SavedAccount account) async {
    await CredentialStorageService.removeAccount(account.email);
    await _loadSavedAccounts();
    if (!mounted) return;
    if (_savedAccounts.isEmpty) {
      _emailController.clear();
      _passController.clear();
    }
    showLiquidGlassSnackBar(context, "Đã xóa tài khoản đã nhớ: ${account.email}");
  }

  Widget _buildRememberedAccountCard() {
    final account = _selectedSavedAccount;
    if (account == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LiquidGlassBox(
        borderRadius: 26,
        blur: 26,
        tint: const Color(0xFF38BDF8),
        opacity: 0.16,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.75),
                      width: 1.5,
                    ),
                  ),
                  child: ClipOval(
                    child: account.avatarUrl.isNotEmpty
                        ? Image.network(
                            account.avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.person_rounded, color: Colors.white),
                          )
                        : const Icon(Icons.person_rounded, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              account.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              account.isGoogle ? "Google" : "Saved",
                              style: const TextStyle(
                                color: Color(0xFF7DD3FC),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        account.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (account.hasPassword)
                            const Text(
                              "• Đã lưu mật khẩu",
                              style: TextStyle(
                                color: Color(0xFF6EE7B7),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (account.biometricEnabled)
                            Text(
                              "• $_biometricLabel sẵn sàng",
                              style: const TextStyle(
                                color: Color(0xFF7DD3FC),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: "Quên tài khoản này",
                  onPressed: () => _forgetAccount(account),
                  icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 19),
                ),
              ],
            ),
            if (_savedAccounts.length > 1) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 30,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _savedAccounts.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final item = _savedAccounts[idx];
                    final selected = item.email == account.email;
                    return GestureDetector(
                      onTap: () => _selectSavedAccount(item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: selected
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF38BDF8)
                                : Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Text(
                          item.email,
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            LiquidGlassButton(
              tint: const Color(0xFF38BDF8),
              opacity: 0.34,
              borderRadius: 16,
              padding: const EdgeInsets.symmetric(vertical: 12),
              isLoading: _isBiometricLoading,
              onTap: (_isLoading || _isGoogleLoading)
                  ? null
                  : () => _quickLoginAccount(
                        account,
                        useFaceId: account.biometricEnabled,
                      ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    account.biometricEnabled
                        ? Icons.face_retouching_natural_rounded
                        : Icons.login_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    account.biometricEnabled
                        ? "Mở khóa nhanh bằng $_biometricLabel"
                        : "Đăng nhập nhanh 1 chạm",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: LiquidMeshBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: Column(
                      children: [
                        // Logo kính nổi — nhấn giữ để cấu hình Backend URL
                        GestureDetector(
                          onLongPress: _showServerConfigDialog,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 92,
                                height: 92,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                                      blurRadius: 36,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                              const LiquidGlassBox(
                                borderRadius: 28,
                                blur: 24,
                                tint: Color(0xFF38BDF8),
                                opacity: 0.22,
                                padding: EdgeInsets.all(19),
                                child: Icon(
                                  Icons.hub_rounded,
                                  size: 40,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "AIoT SmartHome",
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          "Không gian điều khiển thông minh chuẩn kính lỏng",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.68),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 22),

                        // Thẻ tài khoản đã ghi nhớ + nút Face ID
                        _buildRememberedAccountCard(),

                        // Khối Form Liquid Glass chính
                        LiquidGlassBox(
                          borderRadius: 30,
                          blur: 26,
                          opacity: 0.13,
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LiquidGlassTextField(
                                controller: _emailController,
                                hintText: "Email của bạn",
                                prefixIcon: Icons.mail_outline_rounded,
                                keyboardType: TextInputType.emailAddress,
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
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: () => setState(() => _rememberMe = !_rememberMe),
                                    child: Row(
                                      children: [
                                        Transform.scale(
                                          scale: 0.78,
                                          child: CupertinoSwitch(
                                            value: _rememberMe,
                                            activeTrackColor: const Color(0xFF38BDF8),
                                            onChanged: (v) => setState(() => _rememberMe = v),
                                          ),
                                        ),
                                        Text(
                                          "Nhớ tài khoản",
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.78),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        CupertinoPageRoute(
                                          builder: (_) => const ForgotPasswordScreen(),
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      "Quên mật khẩu?",
                                      style: TextStyle(
                                        color: Color(0xFF7DD3FC),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Nút Đăng nhập chính + Nút Face ID nhanh cạnh bên nếu đã có tài khoản nhớ
                              Row(
                                children: [
                                  Expanded(
                                    child: LiquidGlassButton(
                                      tint: const Color(0xFF38BDF8),
                                      opacity: 0.34,
                                      borderRadius: 20,
                                      isLoading: _isLoading,
                                      onTap: (_isGoogleLoading || _isBiometricLoading)
                                          ? null
                                          : _login,
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            "Đăng nhập",
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                          SizedBox(width: 8),
                                          Icon(
                                            Icons.arrow_forward_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_selectedSavedAccount != null) ...[
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 56,
                                      child: LiquidGlassButton(
                                        tint: const Color(0xFF818CF8),
                                        opacity: 0.30,
                                        borderRadius: 20,
                                        padding: const EdgeInsets.symmetric(vertical: 15),
                                        isLoading: _isBiometricLoading,
                                        onTap: (_isLoading || _isGoogleLoading)
                                            ? null
                                            : () => _quickLoginAccount(
                                                  _selectedSavedAccount!,
                                                  useFaceId: true,
                                                ),
                                        child: const Icon(
                                          Icons.face_retouching_natural_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),

                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: Divider(color: Colors.white.withValues(alpha: 0.18)),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    child: Text(
                                      "hoặc tiếp tục với",
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.55),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Divider(color: Colors.white.withValues(alpha: 0.18)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),

                              // Nút Google Login (hỗ trợ nhớ Gmail & đăng nhập nhanh)
                              LiquidGlassButton(
                                tint: Colors.white,
                                opacity: 0.16,
                                borderRadius: 20,
                                isLoading: _isGoogleLoading,
                                onTap: (_isLoading || _isBiometricLoading)
                                    ? null
                                    : _handleGoogleButtonTap,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Image.network(
                                        "https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_%22G%22_logo.svg/768px-Google_%22G%22_logo.svg.png",
                                        height: 18,
                                        width: 18,
                                        errorBuilder: (_, __, ___) => const Icon(
                                          Icons.g_mobiledata,
                                          color: Colors.redAccent,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    const Text(
                                      "Tiếp tục với Google",
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Trạng thái đang đợi người dùng xác nhận trên trình duyệt
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 260),
                                child: _isGoogleLoading
                                    ? Padding(
                                        key: const ValueKey('google_wait'),
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              "Đang chờ xác nhận trên trình duyệt...",
                                              style: TextStyle(
                                                color: Colors.white.withValues(alpha: 0.75),
                                                fontSize: 12.5,
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () {
                                                setState(() {
                                                  _cancelGoogleFlow = true;
                                                  _isGoogleLoading = false;
                                                });
                                              },
                                              child: const Text(
                                                "Hủy",
                                                style: TextStyle(
                                                  color: Color(0xFFFB7185),
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              "Chưa có tài khoản?",
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute(builder: (_) => const RegisterScreen()),
                                );
                              },
                              child: const Text(
                                "Đăng ký ngay",
                                style: TextStyle(
                                  color: Color(0xFF7DD3FC),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          "Mẹo: Nhấn giữ biểu tượng phía trên để đổi URL Server",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
