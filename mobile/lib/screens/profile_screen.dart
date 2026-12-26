import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/profile.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

/// Sex, age, height, weight, activity and goal. Saving recalculates the daily targets (Mifflin-St Jeor).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.firstTime = false});

  final bool firstTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (firstTime) {
      return Scaffold(
        appBar: AppBar(title: const Text('Set up your profile'), automaticallyImplyLeading: false),
        body: const _ProfileForm(initial: null, firstTime: true),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
        ],
      ),
      body: ref.watch(profileProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorRetry(error: e, onRetry: () => ref.invalidate(profileProvider)),
            data: (p) => _ProfileForm(initial: p, firstTime: false),
          ),
    );
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({required this.initial, required this.firstTime});

  final ProfileWithTarget? initial;
  final bool firstTime;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _height = TextEditingController(text: widget.initial?.profile.heightCm.toStringAsFixed(0) ?? '');
  late final _weight = TextEditingController(text: widget.initial?.profile.weightKg.toString() ?? '');
  late String _sex = widget.initial?.profile.sex ?? 'female';
  late DateTime? _dob = widget.initial?.profile.dateOfBirth;
  late String _activity = widget.initial?.profile.activityLevel ?? 'light';
  late String _goal = widget.initial?.profile.goal ?? 'maintain';
  bool _busy = false;

  @override
  void dispose() {
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 13, now.month, now.day),
      helpText: 'Date of birth',
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_dob == null) {
      showError(context, 'Choose your date of birth');
      return;
    }
    setState(() => _busy = true);
    try {
      final saved = await ref.read(apiProvider).saveProfile(Profile(
            sex: _sex,
            dateOfBirth: _dob!,
            heightCm: double.parse(_height.text),
            weightKg: double.parse(_weight.text),
            activityLevel: _activity,
            goal: _goal,
          ));
      ref.invalidate(profileProvider);
      refreshDiary(ref);
      if (widget.firstTime) {
        await ref.read(authProvider.notifier).refreshUser();
      } else if (mounted) {
        showError(context, 'Saved. Your daily target is now ${saved.target.kcal} kcal.');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _number(String? v, double min, double max, String unit) {
    final n = double.tryParse(v ?? '');
    if (n == null) return 'Enter a number';
    if (n <= min || n >= max) return 'Between ${min.round()} and ${max.round()} $unit';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.initial?.target;
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (target != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Daily target', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('${target.kcal} kcal · protein ${target.proteinG} g · carbs ${target.carbG} g · fat ${target.fatG} g'),
              ]),
            ),
          ),
        if (widget.firstTime)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text('We use these to work out how much you should eat each day.'),
          ),
        const Text('Sex'),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'female', label: Text('Female')),
            ButtonSegment(value: 'male', label: Text('Male')),
          ],
          selected: {_sex},
          onSelectionChanged: (s) => setState(() => _sex = s.first),
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Date of birth'),
          subtitle: Text(_dob == null ? 'Not set' : DateFormat.yMMMMd().format(_dob!)),
          trailing: const Icon(Icons.calendar_today),
          onTap: _pickDob,
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextFormField(
              controller: _height,
              decoration: const InputDecoration(labelText: 'Height', suffixText: 'cm'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => _number(v, 80, 250, 'cm'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _weight,
              decoration: const InputDecoration(labelText: 'Weight', suffixText: 'kg'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => _number(v, 25, 300, 'kg'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _activity,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Activity level'),
          items: [for (final e in activityLevels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _activity = v!),
        ),
        const SizedBox(height: 16),
        const Text('Goal'),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: [for (final e in goals.entries) ButtonSegment(value: e.key, label: Text(e.value))],
          selected: {_goal},
          onSelectionChanged: (s) => setState(() => _goal = s.first),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(widget.firstTime ? 'Calculate my target' : 'Save'),
        ),
      ]),
    );
  }
}
