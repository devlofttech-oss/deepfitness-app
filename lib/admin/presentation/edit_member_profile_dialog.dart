import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens an admin dialog to edit a member's profile details, body metrics,
/// assigned trainer, and emergency contact.
Future<bool> showEditMemberProfileDialog(
  BuildContext context, {
  required Member member,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _EditMemberProfileDialog(member: member),
  );
  return result == true;
}

class _EditMemberProfileDialog extends ConsumerStatefulWidget {
  const _EditMemberProfileDialog({required this.member});

  final Member member;

  @override
  ConsumerState<_EditMemberProfileDialog> createState() =>
      _EditMemberProfileDialogState();
}

class _EditMemberProfileDialogState
    extends ConsumerState<_EditMemberProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _height;
  late final TextEditingController _weight;
  late final TextEditingController _planLabel;
  late final TextEditingController _ecName;
  late final TextEditingController _ecRel;
  late final TextEditingController _ecPhone;

  late String _goal;
  String? _trainerId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _name = TextEditingController(text: m.name);
    _phone = TextEditingController(text: m.phone ?? '');
    _height = TextEditingController(
      text: m.heightCm > 0 ? m.heightCm.toStringAsFixed(0) : '',
    );
    _weight = TextEditingController(
      text: m.currentWeight > 0
          ? formatWeightNumber(m.currentWeight, m.preferredUnit)
          : '',
    );
    _planLabel = TextEditingController(text: m.planLabel ?? '');
    _ecName = TextEditingController(text: m.emergencyContact?.name ?? '');
    _ecRel = TextEditingController(
      text: m.emergencyContact?.relationship ?? '',
    );
    _ecPhone = TextEditingController(text: m.emergencyContact?.phone ?? '');
    _goal = MemberGoal.all.contains(m.goal) ? m.goal : MemberGoal.buildMuscle;
    _trainerId = m.trainerId;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _height.dispose();
    _weight.dispose();
    _planLabel.dispose();
    _ecName.dispose();
    _ecRel.dispose();
    _ecPhone.dispose();
    super.dispose();
  }

  Future<void> _save(List<Member> staff) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final h = double.tryParse(_height.text.trim());
    final wRaw = double.tryParse(_weight.text.trim());
    final wKg = (wRaw != null && wRaw > 0)
        ? displayToKg(wRaw, widget.member.preferredUnit)
        : null;

    final selectedTrainer = staff
        .where((s) => s.id == _trainerId)
        .firstOrNull;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(adminRepositoryProvider).updateMemberProfile(
            uid: widget.member.id,
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            heightCm: h,
            currentWeight: wKg,
            goal: _goal,
            planLabel: _planLabel.text,
            emergencyContact: EmergencyContact(
              name: _ecName.text.trim(),
              relationship: _ecRel.text.trim(),
              phone: _ecPhone.text.trim(),
            ),
            trainerId: _trainerId ?? '',
            trainerName: selectedTrainer?.name ?? '',
          );
      if (mounted) Navigator.of(context).pop(true);
    } on RepositoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not update member profile.';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(adminStaffProvider).asData?.value ?? const <Member>[];
    final unit = weightUnitLabel(widget.member.preferredUnit);

    return AlertDialog(
      title: const Text('Edit member profile'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a name.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                    hintText: '+919876543210',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _height,
                        decoration: const InputDecoration(
                          labelText: 'Height (cm)',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return null;
                          final n = double.tryParse(t);
                          if (n == null || n < 80 || n > 250) {
                            return '80–250 cm';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _weight,
                        decoration: InputDecoration(labelText: 'Weight ($unit)'),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return null;
                          final n = double.tryParse(t);
                          if (n == null || n <= 0) return 'Invalid weight';
                          final kg = displayToKg(n, widget.member.preferredUnit);
                          if (kg < 25 || kg > 300) return '25–300 kg';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _goal,
                  decoration: const InputDecoration(labelText: 'Fitness goal'),
                  items: [
                    for (final g in MemberGoal.all)
                      DropdownMenuItem(
                        value: g,
                        child: Text(MemberGoal.labelFor(g)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _goal = v);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _planLabel,
                        decoration: const InputDecoration(
                          labelText: 'Membership label (optional)',
                          hintText: 'Annual, Quarterly…',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: staff.any((s) => s.id == _trainerId)
                            ? _trainerId
                            : '',
                        decoration: const InputDecoration(
                          labelText: 'Assigned trainer',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('None'),
                          ),
                          for (final s in staff)
                            DropdownMenuItem(
                              value: s.id,
                              child: Text(
                                s.name.trim().isEmpty ? s.id : s.name.trim(),
                              ),
                            ),
                        ],
                        onChanged: (v) =>
                            setState(() => _trainerId = v == '' ? null : v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Emergency contact',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _ecName,
                  decoration: const InputDecoration(labelText: 'Contact name'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ecRel,
                        decoration: const InputDecoration(
                          labelText: 'Relationship',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _ecPhone,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(staff),
          child: Text(_saving ? 'Saving…' : 'Save changes'),
        ),
      ],
    );
  }
}
