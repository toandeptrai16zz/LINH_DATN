import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/liquid_glass.dart';
import 'home_members_screen.dart';

class ShareDeviceScreen extends StatefulWidget {
  final String deviceId;
  final String deviceName;
  final String roomName;

  const ShareDeviceScreen({
    super.key,
    required this.deviceId,
    required this.deviceName,
    this.roomName = "Phòng Khách",
  });

  @override
  State<ShareDeviceScreen> createState() => _ShareDeviceScreenState();
}

class _ShareDeviceScreenState extends State<ShareDeviceScreen> {
  String _selectedRole = 'control';
  final TextEditingController _emailController = TextEditingController();
  bool _loading = true;
  bool _inviting = false;
  bool _canManage = true;
  List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    _loadShares();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadShares() async {
    setState(() => _loading = true);
    final res = await ApiService.getDeviceShares(widget.deviceId);
    if (!mounted) return;
    if (res != null) {
      final list = (res['members'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _members = list;
        _canManage = res['can_manage'] == true;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
      showLiquidGlassSnackBar(
        context,
        "Không tải được danh sách chia sẻ thiết bị",
        isError: true,
      );
    }
  }

  Future<void> _inviteMember() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      showLiquidGlassSnackBar(context, "Vui lòng nhập địa chỉ Gmail hợp lệ!", isError: true);
      return;
    }

    setState(() => _inviting = true);
    final res = await ApiService.inviteDeviceShare(widget.deviceId, email, _selectedRole);
    if (!mounted) return;
    setState(() => _inviting = false);

    if (res['success'] == true) {
      _emailController.clear();
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Đã gửi email mời chia sẻ tới $email!",
        isSuccess: true,
      );
      _loadShares();
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Không thể gửi lời mời",
        isError: true,
      );
    }
  }

  Future<void> _changeRole(Map<String, dynamic> member) async {
    if (!_canManage || member['is_owner'] == true) return;
    final email = member['email']?.toString() ?? '';
    String pickedRole = member['role']?.toString() ?? 'view';

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: LiquidGlassBox(
            borderRadius: 28,
            blur: 28,
            opacity: 0.18,
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Đổi quyền hạn",
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(email, style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13)),
                const SizedBox(height: 16),
                ...[
                  ('view', 'Chỉ xem', 'Chỉ theo dõi trạng thái, không thể bật/tắt'),
                  ('control', 'Điều khiển', 'Bật/tắt và chỉnh nhiệt độ điều hòa'),
                  ('admin', 'Quản trị', 'Toàn quyền điều khiển, sửa và chia sẻ tiếp'),
                ].map((opt) {
                  final active = pickedRole == opt.$1;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () => setSheetState(() => pickedRole = opt.$1),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: active
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: active
                                ? const Color(0xFF38BDF8)
                                : Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.$2,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  Text(
                                    opt.$3,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.62),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (active)
                              const Icon(Icons.check_circle_rounded, color: Color(0xFF38BDF8)),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                LiquidGlassButton(
                  tint: const Color(0xFF38BDF8),
                  opacity: 0.34,
                  borderRadius: 16,
                  onTap: () async {
                    Navigator.pop(ctx);
                    final res = await ApiService.updateDeviceShareRole(
                      widget.deviceId,
                      email,
                      pickedRole,
                    );
                    if (!mounted) return;
                    showLiquidGlassSnackBar(
                      context,
                      res['message']?.toString() ?? '',
                      isSuccess: res['success'] == true,
                      isError: res['success'] != true,
                    );
                    if (res['success'] == true) _loadShares();
                  },
                  child: const Text(
                    "Lưu quyền hạn",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _resendInvite(String email) async {
    final res = await ApiService.resendDeviceShareInvite(widget.deviceId, email);
    if (!mounted) return;
    showLiquidGlassSnackBar(
      context,
      res['message']?.toString() ?? '',
      isSuccess: res['success'] == true,
      isError: res['success'] != true,
    );
  }

  Future<void> _revokeMember(String email) async {
    final res = await ApiService.revokeDeviceShare(widget.deviceId, email);
    if (!mounted) return;
    showLiquidGlassSnackBar(
      context,
      res['message']?.toString() ?? '',
      isSuccess: res['success'] == true,
      isError: res['success'] != true,
    );
    if (res['success'] == true) _loadShares();
  }

  String _roleLabel(String role) => switch (role) {
        'owner' => 'CHỦ SỞ HỮU',
        'admin' => 'Quản trị',
        'control' => 'Điều khiển',
        _ => 'Chỉ xem',
      };

  Color _roleColor(String role) => switch (role) {
        'owner' => const Color(0xFF38BDF8),
        'admin' => const Color(0xFFFBBF24),
        'control' => const Color(0xFF34D399),
        _ => const Color(0xFF818CF8),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: LiquidMeshBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Glass Top Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(10),
                      opacity: 0.14,
                      onTap: () => Navigator.pop(context),
                      child: const SizedBox(
                        width: 22,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        "Chia sẻ thiết bị qua Gmail",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18.5,
                        ),
                      ),
                    ),
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(10),
                      opacity: 0.14,
                      onTap: _loadShares,
                      child: const SizedBox(
                        width: 22,
                        child: Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: RefreshIndicator(
                  color: const Color(0xFF38BDF8),
                  backgroundColor: const Color(0xFF111B2E),
                  onRefresh: _loadShares,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Device Context Glass Card
                        LiquidGlassBox(
                          borderRadius: 26,
                          blur: 24,
                          tint: const Color(0xFF38BDF8),
                          opacity: 0.18,
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.deviceName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 19,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF34D399),
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFF34D399).withValues(alpha: 0.7),
                                                blurRadius: 8,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            "${widget.roomName} • ${widget.deviceId}",
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.72),
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                                ),
                                child: const Icon(
                                  Icons.mark_email_read_rounded,
                                  size: 32,
                                  color: Color(0xFF7DD3FC),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Shortcut chuyển sang Quản lý thành viên CẢ NHÀ
                        GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            CupertinoPageRoute(builder: (_) => const HomeMembersScreen()),
                          ),
                          child: LiquidGlassBox(
                            borderRadius: 20,
                            tint: const Color(0xFF34D399),
                            opacity: 0.14,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            child: const Row(
                              children: [
                                Icon(Icons.groups_rounded, color: Color(0xFF34D399), size: 22),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Muốn chia sẻ toàn bộ ngôi nhà?",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        "Mở Thành viên gia đình để điều khiển cả nhà",
                                        style: TextStyle(color: Colors.white60, fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, color: Colors.white60),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // 2. Invite Section (Chỉ chủ sở hữu / quản trị được mời)
                        if (_canManage) ...[
                          const Text(
                            "Mời thành viên qua Gmail",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          LiquidGlassBox(
                            borderRadius: 26,
                            blur: 24,
                            opacity: 0.13,
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Địa chỉ Gmail người nhận",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                LiquidGlassTextField(
                                  controller: _emailController,
                                  hintText: "vd: nguoithan@gmail.com",
                                  prefixIcon: Icons.mail_outline_rounded,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  "Quyền hạn truy cập",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.14),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      _buildRoleOption("view", "Chỉ xem"),
                                      _buildRoleOption("control", "Điều khiển"),
                                      _buildRoleOption("admin", "Quản trị"),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  "Hệ thống sẽ gửi email mời trực tiếp qua Gmail kèm nút Chấp nhận 1 chạm và hiện thông báo trong app người nhận.",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    fontSize: 11.5,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                LiquidGlassButton(
                                  tint: const Color(0xFF38BDF8),
                                  opacity: 0.34,
                                  borderRadius: 18,
                                  isLoading: _inviting,
                                  onTap: _inviteMember,
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        "Gửi lời mời qua Gmail",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15.5,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Icon(Icons.send_rounded, color: Colors.white, size: 18),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        // 3. Member List
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "Danh sách thành viên",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                "${_members.length} thành viên",
                                style: const TextStyle(
                                  color: Color(0xFF7DD3FC),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                            ),
                          )
                        else if (_members.isEmpty)
                          const LiquidGlassBox(
                            borderRadius: 20,
                            opacity: 0.10,
                            padding: EdgeInsets.all(20),
                            child: Center(
                              child: Text(
                                "Chưa có thành viên nào.",
                                style: TextStyle(color: Colors.white60),
                              ),
                            ),
                          )
                        else
                          ..._members.map(_buildMemberItem),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleOption(String value, String label) {
    final isSelected = _selectedRole == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRole = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: isSelected
                ? Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.7))
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white60,
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberItem(Map<String, dynamic> member) {
    final bool isOwner = member['is_owner'] == true;
    final bool isMe = member['is_me'] == true;
    final String email = member['email']?.toString() ?? '';
    final String name = member['name']?.toString() ?? email;
    final String role = member['role']?.toString() ?? 'view';
    final String status = member['status']?.toString() ?? 'accepted';
    final bool isPending = status == 'pending';
    final Color roleColor = _roleColor(role);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LiquidGlassBox(
        borderRadius: 20,
        blur: 20,
        tint: isOwner ? const Color(0xFF38BDF8) : Colors.white,
        opacity: isOwner ? 0.16 : 0.10,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: roleColor.withValues(alpha: 0.22),
                border: Border.all(color: roleColor.withValues(alpha: 0.6)),
              ),
              child: Icon(
                isOwner ? Icons.verified_user_rounded : Icons.person_rounded,
                color: roleColor,
                size: 22,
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
                          isMe ? "$name (Bạn)" : name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: (_canManage && !isOwner) ? () => _changeRole(member) : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: roleColor.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                            border: (_canManage && !isOwner)
                                ? Border.all(color: roleColor.withValues(alpha: 0.5))
                                : null,
                          ),
                          child: Text(
                            _roleLabel(role),
                            style: TextStyle(
                              color: roleColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    email,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.60),
                      fontSize: 12.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!isOwner) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isPending
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF34D399),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isPending ? "Chờ xác nhận qua Gmail/App" : "Đã chấp nhận",
                          style: TextStyle(
                            color: isPending
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFF6EE7B7),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (!isOwner && _canManage && isPending)
              IconButton(
                tooltip: "Gửi lại Gmail mời",
                onPressed: () => _resendInvite(email),
                icon: const Icon(Icons.forward_to_inbox_rounded, color: Color(0xFF7DD3FC), size: 20),
              ),
            if (!isOwner && (_canManage || isMe))
              IconButton(
                tooltip: isMe ? "Rời khỏi thiết bị" : "Thu hồi quyền truy cập",
                onPressed: () => _revokeMember(email),
                icon: const Icon(Icons.person_remove_outlined, color: Color(0xFFFDA4AF), size: 20),
              ),
          ],
        ),
      ),
    );
  }
}
