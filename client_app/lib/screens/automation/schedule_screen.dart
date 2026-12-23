import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/liquid_glass.dart';

class AutomationTab extends StatefulWidget {
  final String lang;
  final Function(String) tr;
  final AppThemeColors theme;

  const AutomationTab({
    super.key,
    required this.lang,
    required this.tr,
    required this.theme,
  });

  @override
  State<AutomationTab> createState() => _AutomationTabState();
}

class _AutomationTabState extends State<AutomationTab> {
  List<Map<String, dynamic>> schedules = [];
  List<Map<String, dynamic>> allDevices = [];
  bool isLoading = true;

  static const List<String> dayLabels = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    allDevices = await ApiService.getAllDevices();
    await _fetchSchedules();
  }

  String _getDeviceName(String deviceId) {
    final d = allDevices.firstWhere(
      (d) => d['device_id'] == deviceId,
      orElse: () => {},
    );
    return d.isNotEmpty ? (d['name'] as String? ?? deviceId) : deviceId;
  }

  IconData _getDeviceIcon(String deviceId) {
    final d = allDevices.firstWhere(
      (d) => d['device_id'] == deviceId,
      orElse: () => {},
    );
    return switch (d['type'] as String? ?? '') {
      'light' || 'led' => Icons.lightbulb_rounded,
      'fan' => Icons.mode_fan_off_rounded,
      'ac' => Icons.ac_unit_rounded,
      'door' => Icons.lock_rounded,
      _ => Icons.devices_rounded,
    };
  }

  Color _getDeviceColor(String deviceId) {
    final d = allDevices.firstWhere(
      (d) => d['device_id'] == deviceId,
      orElse: () => {},
    );
    return switch (d['type'] as String? ?? '') {
      'light' || 'led' => const Color(0xFFFBBF24),
      'fan' => const Color(0xFF34D399),
      'ac' => const Color(0xFF38BDF8),
      'door' => const Color(0xFF818CF8),
      _ => const Color(0xFF38BDF8),
    };
  }

  bool _hasFirmware(String deviceId) {
    final d = allDevices.firstWhere(
      (d) => d['device_id'] == deviceId,
      orElse: () => {},
    );
    return d['has_firmware'] == true;
  }

  String? _getPinLabel(String deviceId) {
    final d = allDevices.firstWhere(
      (d) => d['device_id'] == deviceId,
      orElse: () => {},
    );
    return d['pin_label'] as String?;
  }

  Future<void> _fetchSchedules() async {
    if (mounted) setState(() => isLoading = true);
    final data = await ApiService.getSchedules();
    final List<Map<String, dynamic>> mapped = [];

    for (final d in data) {
      final String timeStr = d['time']?.toString() ?? '00:00';
      final parts = timeStr.split(':');
      final int h = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 0) : 0;
      final int m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
      final String ampm = h >= 12 ? "PM" : "AM";
      final String time12 =
          "${(h % 12 == 0 ? 12 : h % 12).toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}";

      final List<String> rDays = List<String>.from(d['repeated_days'] ?? []);
      final String repeatStr = rDays.isEmpty
          ? (widget.lang == 'en' ? "Once" : "Một lần")
          : (rDays.length == 7
              ? (widget.lang == 'en' ? "Daily" : "Hàng ngày")
              : rDays.join(", "));

      final deviceId = d['device_id']?.toString() ?? '';
      final tempVal = d['temperature'];
      final actionLabel = d['action'] == true
          ? (tempVal != null
              ? "${widget.lang == 'en' ? 'ON' : 'BẬT'} • $tempVal°C"
              : (widget.lang == 'en' ? "ON" : "BẬT"))
          : (widget.lang == 'en' ? "OFF" : "TẮT");
      mapped.add({
        "id": d['id']?.toString() ?? '',
        "device_id": deviceId,
        "time": time12,
        "ampm": ampm,
        "name": _getDeviceName(deviceId),
        "action": actionLabel,
        "actionBool": d['action'] == true,
        "temperature": tempVal is num ? tempVal.round() : null,
        "repeat": repeatStr,
        "icon": _getDeviceIcon(deviceId),
        "color": _getDeviceColor(deviceId),
        "isActive": d['is_active'] == true,
        "hasFirmware": _hasFirmware(deviceId),
        "pinLabel": _getPinLabel(deviceId),
        "rawDays": List.generate(7, (i) => rDays.contains(dayLabels[i])),
        "rawTime": DateTime(2024, 1, 1, h, m),
      });
    }

    if (mounted) {
      setState(() {
        schedules = mapped;
        isLoading = false;
      });
    }
  }

  Future<void> _deleteSchedule(int index) async {
    final String id = schedules[index]['id'];
    final ok = await ApiService.deleteSchedule(id);
    if (!mounted) return;
    if (ok) {
      setState(() => schedules.removeAt(index));
      showLiquidGlassSnackBar(context, widget.tr('delete_schedule'), isSuccess: true);
    } else {
      showLiquidGlassSnackBar(context, "Không thể xóa lịch trình", isError: true);
      _fetchSchedules();
    }
  }

  Future<void> _toggleScheduleState(int index, bool val) async {
    setState(() => schedules[index]['isActive'] = val);
    final ok = await ApiService.toggleSchedule(schedules[index]['id']);
    if (!ok && mounted) {
      setState(() => schedules[index]['isActive'] = !val);
      showLiquidGlassSnackBar(context, "Lỗi cập nhật trạng thái lịch trình", isError: true);
    }
  }

  Future<void> _showScheduleDialog({int? index}) async {
    allDevices = await ApiService.getAllDevices();
    if (!mounted) return;

    final bool isEditMode = index != null;
    final Map<String, dynamic>? existingItem = isEditMode ? schedules[index] : null;

    DateTime selectedDateTime =
        isEditMode ? existingItem!['rawTime'] as DateTime : DateTime.now();
    List<bool> selectedDays = isEditMode
        ? List<bool>.from(existingItem!['rawDays'])
        : List<bool>.filled(7, false);
    String selectedDevice = isEditMode
        ? existingItem!['device_id'] as String
        : (allDevices.isNotEmpty ? allDevices.first['device_id'] as String : 'led_1');
    bool selectedAction = isEditMode ? (existingItem!['actionBool'] as bool) : true;
    int selectedTemp = isEditMode && existingItem!['temperature'] is int
        ? (existingItem['temperature'] as int).clamp(16, 30)
        : 25;
    bool saving = false;

    bool isAcDevice(String devId) {
      final d = allDevices.firstWhere(
        (x) => x['device_id'] == devId,
        orElse: () => {},
      );
      return (d['type']?.toString().toLowerCase() ?? '') == 'ac';
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setStatePopup) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                0,
                14,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 14,
              ),
              child: LiquidGlassBox(
                borderRadius: 32,
                blur: 30,
                opacity: 0.18,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(sheetCtx).size.height * 0.84,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isEditMode
                                ? (widget.lang == 'en' ? "Edit Schedule" : "Chỉnh sửa lịch trình")
                                : widget.tr('add_schedule'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          LiquidGlassButton(
                            borderRadius: 14,
                            padding: const EdgeInsets.all(8),
                            opacity: 0.12,
                            onTap: () => Navigator.pop(sheetCtx),
                            child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Flexible(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Time picker kính mờ
                              LiquidGlassBox(
                                borderRadius: 22,
                                blur: 16,
                                opacity: 0.10,
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: SizedBox(
                                  height: 175,
                                  child: CupertinoTheme(
                                    data: const CupertinoThemeData(
                                      brightness: Brightness.dark,
                                      textTheme: CupertinoTextThemeData(
                                        dateTimePickerTextStyle: TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    child: CupertinoDatePicker(
                                      mode: CupertinoDatePickerMode.time,
                                      initialDateTime: selectedDateTime,
                                      use24hFormat: true,
                                      onDateTimeChanged: (val) => selectedDateTime = val,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),

                              Text(
                                widget.tr('repeat'),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: List.generate(7, (i) {
                                  final active = selectedDays[i];
                                  return GestureDetector(
                                    onTap: () =>
                                        setStatePopup(() => selectedDays[i] = !selectedDays[i]),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: active
                                            ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                            : Colors.white.withValues(alpha: 0.08),
                                        border: Border.all(
                                          color: active
                                              ? const Color(0xFF38BDF8)
                                              : Colors.white.withValues(alpha: 0.18),
                                          width: active ? 1.4 : 1.0,
                                        ),
                                        boxShadow: active
                                            ? [
                                                BoxShadow(
                                                  color: const Color(0xFF38BDF8)
                                                      .withValues(alpha: 0.35),
                                                  blurRadius: 12,
                                                ),
                                              ]
                                            : [],
                                      ),
                                      child: Text(
                                        dayLabels[i],
                                        style: TextStyle(
                                          color: active ? Colors.white : Colors.white60,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),

                              const SizedBox(height: 20),
                              Text(
                                widget.lang == 'en' ? "Device & Action" : "Thiết lập thiết bị",
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              LiquidGlassBox(
                                borderRadius: 20,
                                blur: 16,
                                opacity: 0.10,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: Column(
                                  children: [
                                    DropdownButton<String>(
                                      value: allDevices
                                              .any((d) => d['device_id'] == selectedDevice)
                                          ? selectedDevice
                                          : (allDevices.isNotEmpty
                                              ? allDevices.first['device_id'] as String
                                              : null),
                                      dropdownColor: const Color(0xFF111B2E),
                                      iconEnabledColor: Colors.white70,
                                      isExpanded: true,
                                      underline: const SizedBox(),
                                      items: allDevices.map((d) {
                                        final id = d['device_id'] as String;
                                        final name = d['name'] as String? ?? id;
                                        final room = d['room'] as String? ?? '';
                                        final hasFw = _hasFirmware(id);
                                        return DropdownMenuItem<String>(
                                          value: id,
                                          child: Row(
                                            children: [
                                              Icon(
                                                _getDeviceIcon(id),
                                                color: _getDeviceColor(id),
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  "$name${room.isNotEmpty ? ' ($room)' : ''}",
                                                  style: const TextStyle(color: Colors.white),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (!hasFw)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.amber.withValues(alpha: 0.18),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: const Text(
                                                    "No FW",
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.amber,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (v) {
                                        if (v != null) {
                                          setStatePopup(() => selectedDevice = v);
                                        }
                                      },
                                    ),
                                    Divider(color: Colors.white.withValues(alpha: 0.14)),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          widget.lang == 'en' ? "Action:" : "Hành động:",
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            Text(
                                              selectedAction
                                                  ? (widget.lang == 'en' ? "ON" : "BẬT")
                                                  : (widget.lang == 'en' ? "OFF" : "TẮT"),
                                              style: TextStyle(
                                                color: selectedAction
                                                    ? const Color(0xFF34D399)
                                                    : const Color(0xFFFB7185),
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            CupertinoSwitch(
                                              value: selectedAction,
                                              activeTrackColor: const Color(0xFF34D399),
                                              onChanged: (v) =>
                                                  setStatePopup(() => selectedAction = v),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    if (isAcDevice(selectedDevice) && selectedAction) ...[
                                      Divider(color: Colors.white.withValues(alpha: 0.14)),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            "Nhiệt độ điều hòa:",
                                            style: TextStyle(color: Colors.white, fontSize: 14),
                                          ),
                                          Text(
                                            "$selectedTemp°C",
                                            style: const TextStyle(
                                              color: Color(0xFF38BDF8),
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Slider(
                                        value: selectedTemp.toDouble(),
                                        min: 16,
                                        max: 30,
                                        divisions: 14,
                                        activeColor: const Color(0xFF38BDF8),
                                        inactiveColor: Colors.white24,
                                        onChanged: (v) =>
                                            setStatePopup(() => selectedTemp = v.round()),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 22),

                              Row(
                                children: [
                                  if (isEditMode)
                                    Expanded(
                                      flex: 1,
                                      child: Padding(
                                        padding: const EdgeInsets.only(right: 10),
                                        child: LiquidGlassButton(
                                          tint: const Color(0xFFFB7185),
                                          opacity: 0.24,
                                          borderRadius: 18,
                                          onTap: () {
                                            Navigator.pop(sheetCtx);
                                            _deleteSchedule(index);
                                          },
                                          child: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: Color(0xFFFDA4AF),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Expanded(
                                    flex: 3,
                                    child: LiquidGlassButton(
                                      tint: const Color(0xFF38BDF8),
                                      opacity: 0.34,
                                      borderRadius: 18,
                                      isLoading: saving,
                                      onTap: () async {
                                        setStatePopup(() => saving = true);
                                        final timeStr =
                                            "${selectedDateTime.hour.toString().padLeft(2, '0')}:${selectedDateTime.minute.toString().padLeft(2, '0')}";
                                        final rDays = <String>[];
                                        for (int i = 0; i < 7; i++) {
                                          if (selectedDays[i]) rDays.add(dayLabels[i]);
                                        }

                                        final payload = {
                                          "device_id": selectedDevice,
                                          "action": selectedAction,
                                          if (isAcDevice(selectedDevice) && selectedAction)
                                            "temperature": selectedTemp,
                                          "time": timeStr,
                                          "repeated_days": rDays,
                                          "is_active": true,
                                        };

                                        if (isEditMode) {
                                          await ApiService.deleteSchedule(schedules[index]['id']);
                                        }

                                        final ok = await ApiService.createSchedule(payload);
                                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                        if (!mounted) return;
                                        if (ok) {
                                          showLiquidGlassSnackBar(
                                            context,
                                            isEditMode
                                                ? "Đã cập nhật lịch trình!"
                                                : "Đã tạo lịch trình mới!",
                                            isSuccess: true,
                                          );
                                          _fetchSchedules();
                                        } else {
                                          showLiquidGlassSnackBar(
                                            context,
                                            "Lỗi lưu lịch trình!",
                                            isError: true,
                                          );
                                        }
                                      },
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.check_rounded,
                                              color: Colors.white, size: 20),
                                          const SizedBox(width: 8),
                                          Text(
                                            isEditMode
                                                ? (widget.lang == 'en' ? "Update" : "Cập nhật")
                                                : widget.tr('save_schedule'),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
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
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Glass Header đồng bộ với _HomeTab
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.tr('auto_title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    "${schedules.where((s) => s['isActive'] == true).length}/${schedules.length} ${widget.lang == 'en' ? 'active' : 'đang hoạt động'}",
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.60),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  LiquidGlassButton(
                    borderRadius: 16,
                    padding: const EdgeInsets.all(11),
                    opacity: 0.14,
                    onTap: _loadData,
                    child: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  LiquidGlassButton(
                    borderRadius: 16,
                    padding: const EdgeInsets.all(11),
                    tint: const Color(0xFF38BDF8),
                    opacity: 0.28,
                    onTap: () => _showScheduleDialog(),
                    child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                )
              : schedules.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: LiquidGlassBox(
                          borderRadius: 28,
                          opacity: 0.12,
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                                ),
                                child: const Icon(
                                  Icons.schedule_rounded,
                                  color: Color(0xFF7DD3FC),
                                  size: 36,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                widget.lang == 'en' ? "No schedules yet" : "Chưa có lịch trình nào",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.lang == 'en'
                                    ? "Tap + to automate your devices automatically."
                                    : "Bấm nút + phía trên để hẹn giờ bật/tắt thiết bị tự động.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: const Color(0xFF38BDF8),
                      backgroundColor: const Color(0xFF111B2E),
                      onRefresh: _loadData,
                      child: ListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 115),
                        itemCount: schedules.length,
                        itemBuilder: (context, index) {
                          final item = schedules[index];
                          return Dismissible(
                            key: Key(item['id'].toString()),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.only(right: 22),
                              alignment: Alignment.centerRight,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFB7185).withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: const Color(0xFFFB7185).withValues(alpha: 0.5),
                                ),
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                color: Color(0xFFFDA4AF),
                                size: 26,
                              ),
                            ),
                            onDismissed: (_) => _deleteSchedule(index),
                            child: GestureDetector(
                              onTap: () => _showScheduleDialog(index: index),
                              child: _buildScheduleCard(item, index),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildScheduleCard(Map<String, dynamic> item, int index) {
    final bool active = item['isActive'] == true;
    final Color accent = item['color'] as Color;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: active
            ? [BoxShadow(color: accent.withValues(alpha: 0.22), blurRadius: 20)]
            : [],
      ),
      child: LiquidGlassBox(
        borderRadius: 24,
        blur: 22,
        tint: active ? accent : Colors.white,
        opacity: active ? 0.18 : 0.10,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: active ? 0.24 : 0.12),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                item['icon'] as IconData,
                color: active ? accent : Colors.white54,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        item['time'] as String,
                        style: TextStyle(
                          color: active ? Colors.white : Colors.white60,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        item['ampm'] as String,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (item['hasFirmware'] == false)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            "Cần FW",
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.amber,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text.rich(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    TextSpan(
                      children: [
                        TextSpan(
                          text: "${item['name']} • ",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 13.5,
                          ),
                        ),
                        TextSpan(
                          text: item['action'] as String,
                          style: TextStyle(
                            color: item['actionBool'] == true
                                ? const Color(0xFF34D399)
                                : const Color(0xFFFB7185),
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item['repeat'] as String,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.52),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Transform.scale(
              scale: 0.86,
              child: CupertinoSwitch(
                value: active,
                activeTrackColor: accent,
                onChanged: (v) => _toggleScheduleState(index, v),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
