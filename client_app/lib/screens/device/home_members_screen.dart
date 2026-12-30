import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/liquid_glass.dart';

class HomeMembersScreen extends StatefulWidget {
  const HomeMembersScreen({super.key});

  @override
  State<HomeMembersScreen> createState() => _HomeMembersScreenState();
}

class _HomeMembersScreenState extends State<HomeMembersScreen> {
  String _selectedRole = 'control';
  final TextEditingController _emailController = TextEditingController();
  bool _loading = true;
  bool _inviting = false;
  bool _canManage = false;
  String _homeOwner = 'haquangchuong28@gmail.com';
  int _deviceCount = 0;
  List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    setState(() => _loading = true);
    final res = await ApiService.getHomeMembers();
    if (!mounted) return;
    if (res != null) {
      final list = (res['members'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _members = list;
        _canManage = res['can_manage'] == true;
        _homeOwner = res['home_owner']?.toString() ?? _homeOwner;
        _deviceCount = (res['device_count'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
      showLiquidGlassSnackBar(
        context,
        "Không tải được danh sách thành viên gia đình",
        isError: true,
      );
    }
  }

  Future<void> _addMember() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      showLiquidGlassSnackBar(context, "Vui lòng nhập địa chỉ Gmail hợp lệ!", isError: true);
      return;
    }

    setState(() => _inviting = true);
    final res = await ApiService.addHomeMember(email, _selectedRole, instant: true);
    if (!mounted) return;
    setState(() => _inviting = false);

    if (res['success'] == true) {
      _emailController.clear();
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Đã thêm $email vào nhà!",
        isSuccess: true,
      );
      _loadMembers();
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Không thể thêm thành viên",
        isError: true,
      );
    }
  }

  Future<void> _changeRole(Map<String, dynamic> member) async {
    if (!_canManage || member['is_owner'] == true) return;
    final email = member['email']?.toString() ?? '';
    String pickedRole = member['role']?.toString() ?? 'control';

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
                const Text(
                  "Đổi quyền thành viên cả nhà",
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(email, style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13)),
                const SizedBox(height: 16),
                ...[
                  ('control', 'Điều khiển cả nhà', 'Bật/tắt toàn bộ thiết bị, dùng AI & lịch trình'),
                  ('view', 'Chỉ xem cả nhà', 'Theo dõi trạng thái & cảm biến, không bật/tắt'),
                  ('admin', 'Quản trị cả nhà', 'Toàn quyền thêm/sửa/xóa thiết bị & quản lý thành viên'),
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
                    final res = await ApiService.updateHomeMemberRole(email, pickedRole);
                    if (!mounted) return;
                    showLiquidGlassSnackBar(
                      context,
                      res['message']?.toString() ?? '',
                      isSuccess: res['success'] == true,
                      isError: res['success'] != true,
                    );
                    if (res['success'] == true) _loadMembers();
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

  Future<void> _removeMember(String email) async {
    final res = await ApiService.removeHomeMember(email);
    if (!mounted) return;
    showLiquidGlassSnackBar(
      context,
      res['message']?.toString() ?? '',
      isSuccess: res['success'] == true,
      isError: res['success'] != true,
    );
    if (res['success'] == true) _loadMembers();
  }

  String _roleLabel(String role) => switch (role) {
        'owner' => 'QUẢN TRỊ VIÊN',
        'admin' => 'Quản trị',
        'control' => 'Điều khiển cả nhà',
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
                        child: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        "Thành viên gia đình",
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
                      onTap: _loadMembers,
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
                  onRefresh: _loadMembers,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Home Overview Card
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
                                    const Text(
                                      "Toàn bộ ngôi nhà NexHome",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Quản trị: $_homeOwner",
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        fontSize: 12.5,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF34D399),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          "$_deviceCount thiết bị • ${_members.length} thành viên",
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.72),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                                ),
                                child: const Icon(
                                  Icons.home_rounded,
                                  size: 30,
                                  color: Color(0xFF7DD3FC),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        if (_canManage) ...[
                          const Text(
                            "Thêm thành viên điều khiển cả nhà",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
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
                                LiquidGlassTextField(
                                  controller: _emailController,
                                  hintText: "Nhập Gmail thành viên (vd: nguoinha@gmail.com)",
                                  prefixIcon: Icons.alternate_email_rounded,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  "Quyền truy cập toàn bộ nhà",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    _roleChip('control', 'Điều khiển', Icons.bolt_rounded),
                                    const SizedBox(width: 8),
                                    _roleChip('view', 'Chỉ xem', Icons.visibility_rounded),
                                    const SizedBox(width: 8),
                                    _roleChip('admin', 'Quản trị', Icons.shield_rounded),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                LiquidGlassButton(
                                  tint: const Color(0xFF38BDF8),
                                  opacity: 0.34,
                                  borderRadius: 18,
                                  isLoading: _inviting,
                                  onTap: _addMember,
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 19),
                                      SizedBox(width: 8),
                                      Text(
                                        "Thêm thành viên cả nhà",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "Thành viên được thêm sẽ tự động thấy & điều khiển tất cả thiết bị trong nhà (kể cả thiết bị thêm mới sau này).",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "Danh sách thành viên",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              "${_members.length} người",
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.6),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (_loading)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(28),
                              child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                            ),
                          )
                        else
                          ..._members.map((m) {
                            final email = m['email']?.toString() ?? '';
                            final name = m['name']?.toString() ?? email;
                            final role = m['role']?.toString() ?? 'control';
                            final isOwner = m['is_owner'] == true;
                            final isMe = m['is_me'] == true;
                            final color = _roleColor(role);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: LiquidGlassBox(
                                borderRadius: 22,
                                opacity: isOwner ? 0.16 : 0.11,
                                tint: isOwner ? const Color(0xFF38BDF8) : Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: color.withValues(alpha: 0.22),
                                        border: Border.all(color: color.withValues(alpha: 0.6)),
                                      ),
                                      child: Icon(
                                        isOwner ? Icons.workspace_premium_rounded : Icons.person_rounded,
                                        color: color,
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
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(10),
                                                  color: color.withValues(alpha: 0.20),
                                                  border: Border.all(color: color.withValues(alpha: 0.55)),
                                                ),
                                                child: Text(
                                                  _roleLabel(role),
                                                  style: TextStyle(
                                                    color: color,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            email,
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.62),
                                              fontSize: 12.2,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isOwner && (_canManage || isMe))
                                      PopupMenuButton<String>(
                                        color: const Color(0xFF0F172A),
                                        icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
                                        onSelected: (val) {
                                          if (val == 'role') _changeRole(m);
                                          if (val == 'remove') _removeMember(email);
                                        },
                                        itemBuilder: (_) => [
                                          if (_canManage)
                                            const PopupMenuItem(
                                              value: 'role',
                                              child: Text("Đổi quyền hạn", style: TextStyle(color: Colors.white)),
                                            ),
                                          PopupMenuItem(
                                            value: 'remove',
                                            child: Text(
                                              isMe ? "Rời khỏi nhà" : "Xóa khỏi nhà",
                                              style: const TextStyle(color: Color(0xFFFB7185)),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }),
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

  Widget _roleChip(String role, String label, IconData icon) {
    final active = _selectedRole == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRole = role),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: active
                ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                : Colors.white.withValues(alpha: 0.08),
            border: Border.all(
              color: active ? const Color(0xFF38BDF8) : Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: active ? Colors.white : Colors.white60),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white70,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
