import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/liquid_glass.dart';

class AcControlSheet extends StatefulWidget {
  final Map<String, dynamic> device;
  final String indoorTemp;
  final String indoorHum;
  final ValueChanged<Map<String, dynamic>>? onUpdated;

  const AcControlSheet({
    super.key,
    required this.device,
    this.indoorTemp = "--",
    this.indoorHum = "--",
    this.onUpdated,
  });

  @override
  State<AcControlSheet> createState() => _AcControlSheetState();
}

class _AcControlSheetState extends State<AcControlSheet> {
  static const List<String> _defaultProtocols = [
    "DAIKIN",
    "PANASONIC",
    "LG",
    "SAMSUNG",
    "MITSUBISHI",
    "GREE",
    "CASPER",
    "COOLIX",
    "TOSHIBA",
    "SHARP",
    "NEC",
  ];

  late bool _isOn;
  late int _temp;
  late String _mode;
  late String _fanSpeed;
  late bool _swing;
  late String _irProtocol;
  late TextEditingController _irNodeCtrl;
  bool _showIrConfig = false;
  bool _sending = false;
  List<String> _protocols = _defaultProtocols;

  bool get _isReadOnly => (widget.device['access_role'] ?? 'owner') == 'view';
  String get _deviceId => widget.device['device_id']?.toString() ?? '';
  String get _deviceName => widget.device['name']?.toString() ?? 'Điều hòa';
  String get _roomName => widget.device['room']?.toString() ?? 'Phòng Khách';

  @override
  void initState() {
    super.initState();
    _isOn = widget.device['status'] == true;
    final rawTemp = widget.device['temperature'] ?? widget.device['value'] ?? 25;
    final parsed = rawTemp is num ? rawTemp.round() : int.tryParse(rawTemp.toString()) ?? 25;
    _temp = parsed.clamp(16, 30);
    _mode = widget.device['ac_mode']?.toString() ?? 'cool';
    _fanSpeed = widget.device['fan_speed']?.toString() ?? 'auto';
    _swing = widget.device['swing'] == true;

    final irCfg = widget.device['ir_config'];
    _irProtocol = (irCfg is Map ? irCfg['protocol']?.toString() : null) ?? 'DAIKIN';
    final nodeId = (irCfg is Map ? irCfg['ir_node_id']?.toString() : null) ?? 'esp_ir_1';
    _irNodeCtrl = TextEditingController(text: nodeId);
    _loadProtocols();
  }

  Future<void> _loadProtocols() async {
    final list = await ApiService.getIrProtocols();
    if (mounted && list.isNotEmpty) {
      setState(() => _protocols = list);
    }
  }

  @override
  void dispose() {
    _irNodeCtrl.dispose();
    super.dispose();
  }

  Color get _tempAccent {
    if (!_isOn) return const Color(0xFF94A3B8);
    if (_temp <= 20) return const Color(0xFF38BDF8);
    if (_temp <= 24) return const Color(0xFF22D3EE);
    if (_temp <= 27) return const Color(0xFF34D399);
    return const Color(0xFFFB923C);
  }

  Future<void> _sendAcUpdate({
    bool? status,
    int? temperature,
    String? acMode,
    String? fanSpeed,
    bool? swing,
    String? irProtocol,
    String? irNodeId,
    bool showSuccessToast = false,
  }) async {
    if (_isReadOnly) {
      showLiquidGlassSnackBar(
        context,
        "Bạn chỉ có quyền XEM thiết bị này, không thể điều khiển.",
        isError: true,
      );
      return;
    }

    final nextStatus = status ?? _isOn;
    final nextTemp = (temperature ?? _temp).clamp(16, 30);
    final nextMode = acMode ?? _mode;
    final nextFan = fanSpeed ?? _fanSpeed;
    final nextSwing = swing ?? _swing;
    final nextProto = irProtocol ?? _irProtocol;
    final nextNode = (irNodeId ?? _irNodeCtrl.text.trim()).isEmpty
        ? 'esp_ir_1'
        : (irNodeId ?? _irNodeCtrl.text.trim());

    setState(() {
      _isOn = nextStatus;
      _temp = nextTemp;
      _mode = nextMode;
      _fanSpeed = nextFan;
      _swing = nextSwing;
      _irProtocol = nextProto;
      _sending = true;
    });

    HapticFeedback.selectionClick();

    final res = await ApiService.controlAc(
      _deviceId,
      status: nextStatus,
      temperature: nextTemp,
      acMode: nextMode,
      fanSpeed: nextFan,
      swing: nextSwing,
      irProtocol: nextProto,
      irNodeId: nextNode,
      irEnabled: true,
    );

    if (!mounted) return;
    setState(() => _sending = false);

    if (res['success'] == true) {
      final updated = res['data'];
      if (updated is Map<String, dynamic>) {
        widget.onUpdated?.call(updated);
      } else {
        widget.onUpdated?.call({
          ...widget.device,
          'status': nextStatus,
          'temperature': nextTemp,
          'value': nextTemp.toDouble(),
          'ac_mode': nextMode,
          'fan_speed': nextFan,
          'swing': nextSwing,
          'ir_config': {
            'enabled': true,
            'protocol': nextProto,
            'ir_node_id': nextNode,
          },
        });
      }
      if (showSuccessToast) {
        showLiquidGlassSnackBar(
          context,
          "Đã lưu cấu hình IR ($nextProto • $nextNode) & phát lệnh!",
          isSuccess: true,
        );
      }
    } else {
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Không thể gửi lệnh điều hòa",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _tempAccent;
    final modes = [
      ('cool', 'Làm lạnh', Icons.ac_unit_rounded, const Color(0xFF38BDF8)),
      ('dry', 'Hút ẩm', Icons.water_drop_outlined, const Color(0xFF818CF8)),
      ('fan', 'Quạt gió', Icons.air_rounded, const Color(0xFF34D399)),
      ('auto', 'Tự động', Icons.auto_awesome_rounded, const Color(0xFFA78BFA)),
      ('heat', 'Sưởi ấm', Icons.wb_sunny_rounded, const Color(0xFFFB923C)),
    ];
    final fans = [
      ('auto', 'Tự động'),
      ('low', 'Nhẹ'),
      ('medium', 'Vừa'),
      ('high', 'Mạnh'),
    ];
    final presets = [
      (20, 'Mát sâu'),
      (25, 'Tiết kiệm'),
      (27, 'Ngủ ngon'),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        MediaQuery.of(context).viewInsets.bottom + 14,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: LiquidGlassBox(
          borderRadius: 30,
          blur: 30,
          tint: accent,
          opacity: 0.18,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: accent.withValues(alpha: 0.5)),
                      ),
                      child: Icon(Icons.ac_unit_rounded, color: accent, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _deviceName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            "$_roomName • IR $_irProtocol",
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.62),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_sending)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF38BDF8)),
                      ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _sendAcUpdate(status: !_isOn),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: _isOn
                              ? const Color(0xFF34D399).withValues(alpha: 0.28)
                              : Colors.white.withValues(alpha: 0.10),
                          border: Border.all(
                            color: _isOn
                                ? const Color(0xFF34D399)
                                : Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.power_settings_new_rounded,
                              size: 16,
                              color: _isOn ? const Color(0xFF6EE7B7) : Colors.white70,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _isOn ? "ĐANG BẬT" : "ĐÃ TẮT",
                              style: TextStyle(
                                color: _isOn ? const Color(0xFF6EE7B7) : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (_isReadOnly) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF818CF8).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF818CF8).withValues(alpha: 0.45)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.visibility_rounded, color: Color(0xFFA5B4FC), size: 17),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "Thiết bị được chia sẻ ở chế độ Chỉ xem.",
                            style: TextStyle(color: Color(0xFFE0E7FF), fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Indoor sensor pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.thermostat_rounded, color: Color(0xFFFB923C), size: 17),
                          const SizedBox(width: 5),
                          Text(
                            "Phòng: ${widget.indoorTemp}°C",
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ),
                      Container(width: 1, height: 14, color: Colors.white24),
                      Row(
                        children: [
                          const Icon(Icons.water_drop_rounded, color: Color(0xFF38BDF8), size: 16),
                          const SizedBox(width: 5),
                          Text(
                            "Độ ẩm: ${widget.indoorHum}%",
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Temperature Dial Display + +/- Buttons
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accent.withValues(alpha: _isOn ? 0.22 : 0.08),
                        Colors.white.withValues(alpha: 0.04),
                      ],
                    ),
                    border: Border.all(color: accent.withValues(alpha: _isOn ? 0.45 : 0.16)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildStepButton(
                            icon: Icons.remove_rounded,
                            enabled: !_isReadOnly && _temp > 16,
                            onTap: () => _sendAcUpdate(status: true, temperature: _temp - 1),
                          ),
                          Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "$_temp",
                                    style: TextStyle(
                                      color: _isOn ? Colors.white : Colors.white60,
                                      fontSize: 58,
                                      fontWeight: FontWeight.w700,
                                      height: 1.0,
                                      letterSpacing: -2,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      "°C",
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _isOn ? "Nhiệt độ mục tiêu" : "Chạm +/- hoặc nút nguồn để bật",
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.58),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          _buildStepButton(
                            icon: Icons.add_rounded,
                            enabled: !_isReadOnly && _temp < 30,
                            onTap: () => _sendAcUpdate(status: true, temperature: _temp + 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: accent,
                          inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                          thumbColor: Colors.white,
                          overlayColor: accent.withValues(alpha: 0.25),
                          trackHeight: 5,
                        ),
                        child: Slider(
                          value: _temp.toDouble(),
                          min: 16,
                          max: 30,
                          divisions: 14,
                          onChanged: _isReadOnly
                              ? null
                              : (v) => setState(() => _temp = v.round()),
                          onChangeEnd: _isReadOnly
                              ? null
                              : (v) => _sendAcUpdate(status: true, temperature: v.round()),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("16°C", style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
                            Text("23°C", style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
                            Text("30°C", style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: presets.map((p) {
                          final active = _isOn && _temp == p.$1;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: GestureDetector(
                                onTap: () => _sendAcUpdate(status: true, temperature: p.$1),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(13),
                                    color: active
                                        ? accent.withValues(alpha: 0.30)
                                        : Colors.white.withValues(alpha: 0.08),
                                    border: Border.all(
                                      color: active
                                          ? accent
                                          : Colors.white.withValues(alpha: 0.14),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        "${p.$1}°C",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        p.$2,
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.65),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Mode selector
                Text(
                  "Chế độ vận hành",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: modes.map((m) {
                    final selected = _mode == m.$1;
                    return GestureDetector(
                      onTap: () => _sendAcUpdate(status: true, acMode: m.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: selected
                              ? m.$4.withValues(alpha: 0.28)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: selected ? m.$4 : Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(m.$3, size: 16, color: selected ? m.$4 : Colors.white60),
                            const SizedBox(width: 6),
                            Text(
                              m.$2,
                              style: TextStyle(
                                color: selected ? Colors.white : Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 16),

                // Fan speed
                Text(
                  "Tốc độ quạt gió",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  child: Row(
                    children: fans.map((f) {
                      final selected = _fanSpeed == f.$1;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _sendAcUpdate(status: true, fanSpeed: f.$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              color: selected
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                  : Colors.transparent,
                              border: selected
                                  ? Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.75))
                                  : null,
                            ),
                            child: Text(
                              f.$2,
                              style: TextStyle(
                                color: selected ? Colors.white : Colors.white60,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 12),

                // Swing switch
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.swap_vert_rounded, color: Color(0xFF7DD3FC), size: 20),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          "Đảo gió (Swing)",
                          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Transform.scale(
                        scale: 0.85,
                        child: CupertinoSwitch(
                          value: _swing,
                          activeTrackColor: const Color(0xFF38BDF8),
                          onChanged: _isReadOnly
                              ? null
                              : (v) => _sendAcUpdate(status: true, swing: v),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // IR Blaster Node Config (Collapsible)
                GestureDetector(
                  onTap: () => setState(() => _showIrConfig = !_showIrConfig),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF818CF8).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF818CF8).withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.settings_remote_rounded, color: Color(0xFFA5B4FC), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Cấu hình Node phát Hồng ngoại (IR)",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                "Hãng: $_irProtocol • Node: ${_irNodeCtrl.text.trim().isEmpty ? 'esp_ir_1' : _irNodeCtrl.text.trim()}",
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          _showIrConfig
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),

                if (_showIrConfig) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Chọn giao thức / Hãng điều hòa (IRremoteESP8266)",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _protocols.map((proto) {
                            final selected = _irProtocol == proto;
                            return GestureDetector(
                              onTap: () => setState(() => _irProtocol = proto),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: selected
                                      ? const Color(0xFF818CF8).withValues(alpha: 0.35)
                                      : Colors.white.withValues(alpha: 0.07),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFFA5B4FC)
                                        : Colors.white.withValues(alpha: 0.15),
                                  ),
                                ),
                                child: Text(
                                  proto,
                                  style: TextStyle(
                                    color: selected ? Colors.white : Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        LiquidGlassTextField(
                          controller: _irNodeCtrl,
                          hintText: "IR Node ID (vd: esp_ir_1)",
                          prefixIcon: Icons.router_rounded,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "MQTT Topic: smarthome/esp/ir/control",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LiquidGlassButton(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          tint: const Color(0xFF818CF8),
                          opacity: 0.34,
                          onTap: () => _sendAcUpdate(
                            irProtocol: _irProtocol,
                            irNodeId: _irNodeCtrl.text.trim(),
                            showSuccessToast: true,
                          ),
                          child: const Text(
                            "Lưu cấu hình IR & Test phát tín hiệu",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1.0 : 0.35,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
          ),
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}
