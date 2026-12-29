import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';

class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({super.key});

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  late DateTime _startDate;
  late DateTime _endDate;
  TimeOfDay _dayStart = const TimeOfDay(hour: 9, minute: 0);
  bool _saving = false;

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
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final hh = _dayStart.hour.toString().padLeft(2, '0');
      final mm = _dayStart.minute.toString().padLeft(2, '0');
      final trip = await ref.read(tripRepositoryProvider).createTrip(
            title: _titleController.text.trim(),
            startDate: _fmtDate(_startDate),
            endDate: _fmtDate(_endDate),
            dayStartTime: '$hh:$mm',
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
    final dayCount = _endDate.difference(_startDate).inDays + 1;
    return Scaffold(
      appBar: AppBar(title: const Text('New trip')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.s16),
          children: [
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Trip title',
                hintText: 'e.g. Coorg weekend with friends',
              ),
              validator: (val) => (val == null || val.trim().isEmpty)
                  ? 'Enter a trip title'
                  : null,
            ),
            const SizedBox(height: AppTokens.s16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: const Text('Dates'),
                subtitle: Text(
                  '${_fmtDate(_startDate)} to ${_fmtDate(_endDate)} ($dayCount ${dayCount == 1 ? 'day' : 'days'})',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickDates,
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('Daily start time'),
                subtitle: Text(_dayStart.format(context)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickStartTime,
              ),
            ),
            const SizedBox(height: AppTokens.s24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create trip'),
            ),
            const SizedBox(height: AppTokens.s8),
            Text(
              'Works offline with no account required.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
