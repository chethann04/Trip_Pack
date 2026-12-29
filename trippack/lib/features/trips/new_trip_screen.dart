import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/providers.dart';
import '../../core/theme/liquid_glass.dart';

/// iOS-styled New Trip screen that captures Start Point & End Point first,
/// creating both stops automatically in Drift SQLite so every browsed place
/// can later be inserted as an intermediate stop.
class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({super.key});

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  final _titleController = TextEditingController();
  final _startNameController = TextEditingController();
  final _startLatController = TextEditingController(text: '13.0035');
  final _startLngController = TextEditingController(text: '76.1003');
  final _endNameController = TextEditingController();
  final _endLatController = TextEditingController(text: '13.5470');
  final _endLngController = TextEditingController(text: '75.7580');

  late DateTime _startDate;
  late DateTime _endDate;
  TimeOfDay _dayStart = const TimeOfDay(hour: 7, minute: 0);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 7));
    _endDate = _startDate.add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _startNameController.dispose();
    _startLatController.dispose();
    _startLngController.dispose();
    _endNameController.dispose();
    _endLatController.dispose();
    _endLngController.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  Future<void> _pickDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );
    if (range != null) {
      setState(() {
        _startDate = range.start;
        _endDate = range.end;
      });
    }
  }

  Future<void> _pickStartTime() async {
    final t = await showTimePicker(context: context, initialTime: _dayStart);
    if (t != null) setState(() => _dayStart = t);
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final startName = _startNameController.text.trim();
    final endName = _endNameController.text.trim();

    if (title.isEmpty || startName.isEmpty || endName.isEmpty) {
      setState(() => _error = 'Enter a trip title, start point, and end point.');
      return;
    }

    final startLat = double.tryParse(_startLatController.text.trim()) ?? 13.0035;
    final startLng = double.tryParse(_startLngController.text.trim()) ?? 76.1003;
    final endLat = double.tryParse(_endLatController.text.trim()) ?? 13.5470;
    final endLng = double.tryParse(_endLngController.text.trim()) ?? 75.7580;

    HapticFeedback.mediumImpact();
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final hh = _dayStart.hour.toString().padLeft(2, '0');
      final mm = _dayStart.minute.toString().padLeft(2, '0');
      final repo = ref.read(tripRepositoryProvider);

      final trip = await repo.createTrip(
        title: title,
        startDate: _fmtDate(_startDate),
        endDate: _fmtDate(_endDate),
        dayStartTime: '$hh:$mm',
      );

      // Insert Start point first & End point last so browsed places can slot in between.
      await repo.insertStopAtPlacement(
        tripId: trip.id,
        dayIndex: 0,
        name: startName,
        lat: startLat,
        lng: startLng,
        placement: 'start',
        category: 'Start | 5G Strong | $hh:$mm',
        note: 'Starting point of the trip.',
      );
      await repo.insertStopAtPlacement(
        tripId: trip.id,
        dayIndex: 0,
        name: endName,
        lat: endLat,
        lng: endLng,
        placement: 'end',
        category: 'Destination | 4G Good | 17:00',
        note: 'Final destination of the trip.',
      );

      if (mounted) {
        context.pushReplacement('/trips/${trip.id}');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;
    final bg = isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final card = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final sep = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
    final dayCount = _endDate.difference(_startDate).inDays + 1;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        title: const Text('New Trip'),
        actions: [
          CupertinoButton(
            onPressed: _saving ? null : _save,
            child: Text(
              'Create',
              style: TextStyle(fontWeight: FontWeight.w700, color: g.accent),
            ),
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (_error != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: g.roseSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(_error!, style: TextStyle(color: g.rose, fontSize: 13)),
            ),
          ],
          _SectionLabel(text: 'TRIP DETAILS', color: g.textMuted),
          Container(
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
            child: CupertinoTextField(
              controller: _titleController,
              placeholder: 'Trip title (e.g., Coorg Weekend)',
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              style: TextStyle(fontSize: 16, color: g.text),
              placeholderStyle: TextStyle(fontSize: 16, color: g.textMuted),
              decoration: const BoxDecoration(),
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel(text: 'START & END POINTS', color: g.textMuted),
          Container(
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                CupertinoTextField(
                  controller: _startNameController,
                  placeholder: 'Start point (e.g., Hassan)',
                  prefix: const Padding(
                    padding: EdgeInsets.only(left: 14),
                    child: Icon(CupertinoIcons.circle_fill, size: 12, color: Color(0xFF34C759)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  style: TextStyle(fontSize: 16, color: g.text),
                  placeholderStyle: TextStyle(fontSize: 16, color: g.textMuted),
                  decoration: const BoxDecoration(),
                ),
                Divider(height: 1, indent: 42, color: sep),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: CupertinoTextField(
                          controller: _startLatController,
                          placeholder: 'Start Lat',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(fontSize: 13, color: g.textMuted),
                          decoration: const BoxDecoration(),
                        ),
                      ),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _startLngController,
                          placeholder: 'Start Lng',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(fontSize: 13, color: g.textMuted),
                          decoration: const BoxDecoration(),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: sep),
                CupertinoTextField(
                  controller: _endNameController,
                  placeholder: 'End point (e.g., Kemmangundi)',
                  prefix: const Padding(
                    padding: EdgeInsets.only(left: 14),
                    child: Icon(CupertinoIcons.flag_fill, size: 14, color: Color(0xFFFF3B30)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  style: TextStyle(fontSize: 16, color: g.text),
                  placeholderStyle: TextStyle(fontSize: 16, color: g.textMuted),
                  decoration: const BoxDecoration(),
                ),
                Divider(height: 1, indent: 42, color: sep),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: CupertinoTextField(
                          controller: _endLatController,
                          placeholder: 'End Lat',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(fontSize: 13, color: g.textMuted),
                          decoration: const BoxDecoration(),
                        ),
                      ),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _endLngController,
                          placeholder: 'End Lng',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(fontSize: 13, color: g.textMuted),
                          decoration: const BoxDecoration(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Any place you browse later can be added as an intermediate stop between Start and End.',
              style: TextStyle(fontSize: 12, color: g.textMuted),
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel(text: 'SCHEDULE', color: g.textMuted),
          Container(
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(CupertinoIcons.calendar, color: g.accent),
                  title: Text('Dates', style: TextStyle(color: g.text)),
                  subtitle: Text(
                    '${_fmtDate(_startDate)} to ${_fmtDate(_endDate)} ($dayCount ${dayCount == 1 ? 'day' : 'days'})',
                    style: TextStyle(color: g.textMuted, fontSize: 13),
                  ),
                  trailing: Icon(CupertinoIcons.chevron_right, size: 16, color: g.textMuted),
                  onTap: _pickDates,
                ),
                Divider(height: 1, indent: 56, color: sep),
                ListTile(
                  leading: Icon(CupertinoIcons.clock, color: g.accent),
                  title: Text('Daily start time', style: TextStyle(color: g.text)),
                  trailing: Text(
                    _dayStart.format(context),
                    style: TextStyle(color: g.accent, fontWeight: FontWeight.w600),
                  ),
                  onTap: _pickStartTime,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          CupertinoButton(
            color: g.accent,
            borderRadius: BorderRadius.circular(999),
            padding: const EdgeInsets.symmetric(vertical: 15),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const CupertinoActivityIndicator(color: Colors.white)
                : const Text(
                    'Create Trip',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }
}
