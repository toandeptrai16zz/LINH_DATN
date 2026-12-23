import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/liquid_glass.dart';

class ActivityLogScreen extends StatefulWidget {
  final String? deviceId;
  final String? deviceName;

  const ActivityLogScreen({
    super.key,
    this.deviceId,
    this.deviceName,
  });

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _loading = true);
    final items = await ApiService.getDeviceLogs(deviceId: widget.deviceId, limit: 80);
    if (!mounted) return;
    setState(() {
      _logs = items;
      _loading = false;
    });
  }

  String _formatTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return "$hh:$mm • $dd/$mo";
  }

  IconData _sourceIcon(String source) => switch (source) {
        'ai_voice' => Icons.auto_awesome_rounded,
        'ac_panel' => Icons.thermostat_rounded,
        'scheduler' => Icons.schedule_rounded,
        'physical_button' => Icons.touch_app_rounded,
        'scene' => Icons.bolt_rounded,
        _ => Icons.smartphone_rounded,
      };

  Color _sourceColor(String source) => switch (source) {
        'ai_voice' => const Color(0xFFA855F7),
        'ac_panel' => const Color(0xFF22D3EE),
        'scheduler' => const Color(0xFFFBBF24),
        'physical_button' => const Color(0xFFFB923C),
        'scene' => const Color(0xFF34D399),
        _ => const Color(0xFF38BDF8),
      };

  @override
  Widget build(BuildContext context) {
    final title = widget.deviceName != null && widget.deviceName!.isNotEmpty
        ? "Lịch sử • ${widget.deviceName}"
        : "Nhật ký hoạt động";

    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: LiquidMeshBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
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
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(10),
                      opacity: 0.14,
                      onTap: _loadLogs,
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
                  onRefresh: _loadLogs,
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8)))
                      : _logs.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(24),
                              children: const [
                                LiquidGlassBox(
                                  borderRadius: 24,
                                  opacity: 0.12,
                                  padding: EdgeInsets.all(26),
                                  child: Center(
                                    child: Text(
                                      "Chưa có lịch sử hoạt động nào.",
                                      style: TextStyle(color: Colors.white60),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                              itemCount: _logs.length,
                              itemBuilder: (context, idx) {
                                final item = _logs[idx];
                                final isOn = item['status'] == true;
                                final devName = item['device_name']?.toString() ?? '';
                                final room = item['room']?.toString() ?? '';
                                final temp = item['temperature'];
                                final source = item['source']?.toString() ?? 'app';
                                final sourceLabel = item['source_label']?.toString() ?? 'Ứng dụng';
                                final actorName = item['actor_name']?.toString() ?? '';
                                final timeStr = _formatTime(item['timestamp']?.toString() ?? '');
                                final srcColor = _sourceColor(source);

                                final actionText = temp != null
                                    ? (isOn ? "BẬT • $temp°C" : "TẮT • $temp°C")
                                    : (isOn ? "ĐÃ BẬT" : "ĐÃ TẮT");

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: LiquidGlassBox(
                                    borderRadius: 20,
                                    blur: 18,
                                    opacity: 0.11,
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            color: srcColor.withValues(alpha: 0.20),
                                            border: Border.all(
                                              color: srcColor.withValues(alpha: 0.48),
                                            ),
                                          ),
                                          child: Icon(_sourceIcon(source), color: srcColor, size: 20),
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
                                                      devName,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 14.5,
                                                      ),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: (isOn
                                                              ? const Color(0xFF34D399)
                                                              : const Color(0xFF94A3B8))
                                                          .withValues(alpha: 0.22),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      actionText,
                                                      style: TextStyle(
                                                        color: isOn
                                                            ? const Color(0xFF6EE7B7)
                                                            : Colors.white70,
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                [
                                                  sourceLabel,
                                                  if (actorName.isNotEmpty) actorName,
                                                  if (room.isNotEmpty) room,
                                                ].join(" • "),
                                                style: TextStyle(
                                                  color: Colors.white.withValues(alpha: 0.62),
                                                  fontSize: 12,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          timeStr,
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.55),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
