import 'package:flutter/material.dart';
import '../../widgets/liquid_glass.dart';

class ShareDeviceScreen extends StatefulWidget {
  final String deviceName;
  final String roomName;

  const ShareDeviceScreen({
    super.key,
    required this.deviceName,
    this.roomName = "Phòng khách",
  });

  @override
  State<ShareDeviceScreen> createState() => _ShareDeviceScreenState();
}

class _ShareDeviceScreenState extends State<ShareDeviceScreen> {
  String _selectedRole = 'view';
  final TextEditingController _emailController = TextEditingController();

  final List<Map<String, String>> members = [
    {"name": "Bạn (Tôi)", "email": "admin@example.com", "role": "admin"},
    {"name": "Nguyễn Thu Hà", "email": "ha.nguyen@example.com", "role": "control"},
    {"name": "Trần Minh Tuấn", "email": "tuan.tran@example.com", "role": "view"},
  ];

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _inviteMember() {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showLiquidGlassSnackBar(context, "Vui lòng nhập email hợp lệ!", isError: true);
      return;
    }
    setState(() {
      members.add({
        "name": email.split('@').first,
        "email": email,
        "role": _selectedRole,
      });
      _emailController.clear();
    });
    showLiquidGlassSnackBar(context, "Đã gửi lời mời tới $email!", isSuccess: true);
  }

  String _roleLabel(String role) => switch (role) {
        'admin' => 'Quản trị',
        'control' => 'Điều khiển',
        _ => 'Chỉ xem',
      };

  Color _roleColor(String role) => switch (role) {
        'admin' => const Color(0xFF38BDF8),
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
                        "Chia sẻ thiết bị",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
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
                                              color: const Color(0xFF34D399)
                                                  .withValues(alpha: 0.7),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        "${widget.roomName} • Online",
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.72),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              child: const Icon(
                                Icons.devices_other_rounded,
                                size: 34,
                                color: Color(0xFF7DD3FC),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // 2. Invite Section
                      const Text(
                        "Mời thành viên mới",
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
                              "Email thành viên",
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            LiquidGlassTextField(
                              controller: _emailController,
                              hintText: "vd: user@gmail.com",
                              prefixIcon: Icons.person_add_alt_1_rounded,
                              keyboardType: TextInputType.emailAddress,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              "Quyền hạn",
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
                            const SizedBox(height: 18),
                            LiquidGlassButton(
                              tint: const Color(0xFF38BDF8),
                              opacity: 0.34,
                              borderRadius: 18,
                              onTap: _inviteMember,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    "Gửi lời mời",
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
                              "${members.length} thành viên",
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
                      ...members.asMap().entries.map(
                            (entry) => _buildMemberItem(entry.value, entry.key),
                          ),
                    ],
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

  Widget _buildMemberItem(Map<String, String> member, int index) {
    final bool isMe = member['role'] == 'admin' && (member['name']?.contains("Bạn") ?? false);
    final role = member['role'] ?? 'view';
    final roleColor = _roleColor(role);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LiquidGlassBox(
        borderRadius: 20,
        blur: 20,
        tint: isMe ? const Color(0xFF38BDF8) : Colors.white,
        opacity: isMe ? 0.16 : 0.10,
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
              child: Icon(Icons.person_rounded, color: roleColor, size: 22),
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
                          member['name'] ?? '',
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
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: roleColor.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isMe ? "CHỦ SỞ HỮU" : _roleLabel(role),
                          style: TextStyle(
                            color: roleColor,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    member['email'] ?? '',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.58),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            if (!isMe)
              IconButton(
                onPressed: () {
                  setState(() => members.removeAt(index));
                  showLiquidGlassSnackBar(context, "Đã thu hồi quyền truy cập");
                },
                icon: const Icon(Icons.person_remove_outlined, color: Color(0xFFFDA4AF), size: 20),
              ),
          ],
        ),
      ),
    );
  }
}
