import 'dart:math';

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Admin-only dashboard page for managing gym information (`config/gym`) and
/// trainer/staff public profiles (`members/{uid}` -> `staff_directory/{uid}`).
class AdminGymScreen extends ConsumerWidget {
  const AdminGymScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gymAsync = ref.watch(gymInfoProvider);
    final staffAsync = ref.watch(adminStaffProvider);
    final isAdmin = ref.watch(isAdminProvider);

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        AdminHeader(
          title: 'Gym & Trainers',
          subtitle:
              'Manage gym description, hours, contact info, and trainer profiles displayed in the Member App.',
          action: AdminActionButton(
            label: 'Refresh',
            icon: Icons.refresh,
            compact: false,
            onPressed: () {
              ref.invalidate(gymInfoProvider);
              ref.invalidate(adminStaffProvider);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final gymCard = AdminSurfaceCard(
                child: gymAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => Text('Could not load gym info: $err'),
                  data: (info) => _GymInfoForm(info: info),
                ),
              );

              final trainersCard = AdminSurfaceCard(
                child: _TrainersPanel(
                  staffAsync: staffAsync,
                  canAddTrainer: isAdmin,
                ),
              );

              if (constraints.maxWidth >= 1080) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: gymCard),
                    const SizedBox(width: 24),
                    Expanded(flex: 5, child: trainersCard),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  gymCard,
                  const SizedBox(height: 20),
                  trainersCard,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _GymInfoForm extends ConsumerStatefulWidget {
  const _GymInfoForm({required this.info});

  final GymInfo info;

  @override
  ConsumerState<_GymInfoForm> createState() => _GymInfoFormState();
}

class _GymInfoFormState extends ConsumerState<_GymInfoForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _headline;
  late final TextEditingController _description;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _whatsapp;
  late final TextEditingController _email;
  late final TextEditingController _mapsUrl;
  late final TextEditingController _lat;
  late final TextEditingController _lng;
  late final TextEditingController _holidayHours;

  late List<GymHoursEntry> _hours;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _headline = TextEditingController();
    _description = TextEditingController();
    _address = TextEditingController();
    _phone = TextEditingController();
    _whatsapp = TextEditingController();
    _email = TextEditingController();
    _mapsUrl = TextEditingController();
    _lat = TextEditingController();
    _lng = TextEditingController();
    _holidayHours = TextEditingController();
    _loadFrom(widget.info);
  }

  @override
  void didUpdateWidget(covariant _GymInfoForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.info != widget.info && !_saving) {
      _loadFrom(widget.info);
    }
  }

  void _loadFrom(GymInfo info) {
    _name.text = info.name;
    _headline.text = info.headline;
    _description.text = info.description;
    _address.text = info.address;
    _phone.text = info.phone;
    _whatsapp.text = info.whatsapp;
    _email.text = info.email;
    _mapsUrl.text = info.mapsUrl;
    _lat.text = info.lat?.toString() ?? '';
    _lng.text = info.lng?.toString() ?? '';
    _holidayHours.text = info.holidayHours;
    _hours = List<GymHoursEntry>.from(info.hours);
  }

  @override
  void dispose() {
    _name.dispose();
    _headline.dispose();
    _description.dispose();
    _address.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _email.dispose();
    _mapsUrl.dispose();
    _lat.dispose();
    _lng.dispose();
    _holidayHours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    final lat = double.tryParse(_lat.text.trim());
    final lng = double.tryParse(_lng.text.trim());
    final next = GymInfo(
      name: _name.text.trim(),
      headline: _headline.text.trim(),
      description: _description.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      whatsapp: _whatsapp.text.trim(),
      email: _email.text.trim(),
      mapsUrl: _mapsUrl.text.trim(),
      lat: lat,
      lng: lng,
      holidayHours: _holidayHours.text.trim(),
      hours: _hours,
    );

    try {
      await ref.read(adminRepositoryProvider).saveGymInfo(next);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gym information saved.')),
      );
    } on RepositoryFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addOrEditHour([int? index]) async {
    final existing = index == null ? null : _hours[index];
    final edited = await showDialog<GymHoursEntry>(
      context: context,
      builder: (_) => _HourEntryDialog(initial: existing),
    );
    if (edited == null) return;
    setState(() {
      if (index == null) {
        _hours.add(edited);
      } else {
        _hours[index] = edited;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Gym profile & description',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Saving…' : 'Save gym info'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Gym name'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Required' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _headline,
                  decoration: const InputDecoration(labelText: 'Headline'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _description,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Gym description',
              hintText: 'Facilities, coaching style, programs…',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _address,
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Front desk phone'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _whatsapp,
                  decoration: const InputDecoration(labelText: 'WhatsApp number'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Support email'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _mapsUrl,
                  decoration: const InputDecoration(labelText: 'Google Maps URL'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lat,
                  decoration: const InputDecoration(labelText: 'Latitude'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lng,
                  decoration: const InputDecoration(labelText: 'Longitude'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _holidayHours,
            decoration: const InputDecoration(
              labelText: 'Holiday note (optional)',
              hintText: 'e.g. Morning batch only on public holidays',
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Opening hours',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AdminActionButton(
                label: 'Add schedule row',
                icon: Icons.add,
                compact: false,
                onPressed: () => _addOrEditHour(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_hours.isEmpty)
            Text(
              'No opening hours configured yet.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
            )
          else
            for (var i = 0; i < _hours.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.hover,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _hours[i].day,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            _hours[i].time,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _addOrEditHour(i),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => setState(() => _hours.removeAt(i)),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _HourEntryDialog extends StatefulWidget {
  const _HourEntryDialog({this.initial});

  final GymHoursEntry? initial;

  @override
  State<_HourEntryDialog> createState() => _HourEntryDialogState();
}

class _HourEntryDialogState extends State<_HourEntryDialog> {
  late final TextEditingController _day;
  late final TextEditingController _time;
  late Set<int> _days;
  late int _openMins;
  late int _closeMins;
  late bool _isHoliday;

  static const _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    _day = TextEditingController(text: e?.day ?? 'Monday – Saturday');
    _time = TextEditingController(text: e?.time ?? '5:30 AM – 9:30 PM');
    _days = (e?.days.isNotEmpty ?? false)
        ? e!.days.toSet()
        : {1, 2, 3, 4, 5, 6};
    _openMins = e?.openMinutes ?? 330;
    _closeMins = e?.closeMinutes ?? 1290;
    _isHoliday = e?.isHoliday ?? false;
  }

  @override
  void dispose() {
    _day.dispose();
    _time.dispose();
    super.dispose();
  }

  String _formatMins(int mins) {
    final h = (mins ~/ 60).clamp(0, 23);
    final m = (mins % 60).clamp(0, 59);
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  Future<void> _pickTime({required bool isOpen}) async {
    final current = isOpen ? _openMins : _closeMins;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    setState(() {
      final mins = picked.hour * 60 + picked.minute;
      if (isOpen) {
        _openMins = mins;
      } else {
        _closeMins = mins;
      }
      if (!_isHoliday) {
        _time.text = '${_formatMins(_openMins)} – ${_formatMins(_closeMins)}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add schedule row' : 'Edit schedule'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _day,
                decoration: const InputDecoration(
                  labelText: 'Day label (e.g. Monday – Saturday)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _time,
                decoration: const InputDecoration(
                  labelText: 'Display time (e.g. 5:30 AM – 9:30 PM)',
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Closed / holiday row'),
                value: _isHoliday,
                onChanged: (v) => setState(() => _isHoliday = v),
              ),
              if (!_isHoliday) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      FilterChip(
                        label: Text(_dayLabels[d - 1]),
                        selected: _days.contains(d),
                        onSelected: (on) {
                          setState(() {
                            if (on) {
                              _days.add(d);
                            } else {
                              _days.remove(d);
                            }
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(isOpen: true),
                        child: Text('Opens: ${_formatMins(_openMins)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(isOpen: false),
                        child: Text('Closes: ${_formatMins(_closeMins)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_day.text.trim().isEmpty || _time.text.trim().isEmpty) return;
            Navigator.of(context).pop(
              GymHoursEntry(
                day: _day.text.trim(),
                time: _time.text.trim(),
                days: _isHoliday ? const [] : (_days.toList()..sort()),
                openMinutes: _isHoliday ? 0 : _openMins,
                closeMinutes: _isHoliday ? 0 : _closeMins,
                isHoliday: _isHoliday,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _TrainersPanel extends ConsumerWidget {
  const _TrainersPanel({
    required this.staffAsync,
    required this.canAddTrainer,
  });

  final AsyncValue<List<Member>> staffAsync;
  final bool canAddTrainer;

  Future<void> _editTrainer(
    BuildContext context,
    WidgetRef ref,
    Member staff,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditTrainerDialog(staff: staff),
    );
    if (saved == true) {
      ref.invalidate(adminStaffProvider);
      ref.invalidate(adminMembersProvider);
    }
  }

  Future<void> _addTrainer(BuildContext context, WidgetRef ref) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddTrainerDialog(),
    );
    if (created == true) {
      ref.invalidate(adminStaffProvider);
      ref.invalidate(adminMembersProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Trainers & staff directory',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (canAddTrainer)
              FilledButton.icon(
                onPressed: () => _addTrainer(context, ref),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Add trainer'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Updates mirror automatically to the Member App trainer card.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.muted),
        ),
        const SizedBox(height: 16),
        staffAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => Text('Could not load trainers: $err'),
          data: (staff) {
            if (staff.isEmpty) {
              return const Text('No trainers or admins configured yet.');
            }
            return Column(
              children: [
                for (final member in staff)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.hover,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: palette.accentBg,
                          backgroundImage: member.photoUrl == null
                              ? null
                              : dfAvatarImageProvider(member.photoUrl!),
                          child: member.photoUrl == null
                              ? Text(
                                  (member.name.isEmpty
                                          ? 'S'
                                          : member.name[0].toUpperCase()),
                                )
                              : null,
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
                                      member.name.isEmpty
                                          ? 'Unnamed staff'
                                          : member.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AdminStatusBadge(
                                    label: member.role.name.toUpperCase(),
                                    foreground: palette.accentText,
                                    background: palette.accentBg,
                                  ),
                                ],
                              ),
                              if ((member.specialty ?? '').isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  member.specialty!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              Text(
                                [
                                  if ((member.phone ?? '').isNotEmpty)
                                    member.phone!,
                                  if ((member.whatsapp ?? '').isNotEmpty)
                                    'WA: ${member.whatsapp!}',
                                ].join(' · '),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: palette.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit trainer',
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _editTrainer(context, ref, member),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _EditTrainerDialog extends ConsumerStatefulWidget {
  const _EditTrainerDialog({required this.staff});

  final Member staff;

  @override
  ConsumerState<_EditTrainerDialog> createState() => _EditTrainerDialogState();
}

class _EditTrainerDialogState extends ConsumerState<_EditTrainerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _whatsapp;
  late final TextEditingController _specialty;
  late final TextEditingController _bio;
  String? _photoUrl;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.staff;
    _name = TextEditingController(text: s.name);
    _phone = TextEditingController(text: s.phone ?? '');
    _whatsapp = TextEditingController(text: s.whatsapp ?? '');
    _specialty = TextEditingController(text: s.specialty ?? '');
    _bio = TextEditingController(text: s.bio ?? '');
    _photoUrl = s.photoUrl;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _specialty.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = await ref
          .read(storageServiceProvider)
          .uploadProfilePhoto(uid: widget.staff.id, bytes: bytes);
      if (mounted) {
        setState(() {
          _photoUrl = url;
          _busy = false;
        });
      }
    } on RepositoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _busy = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).updateMemberProfile(
            uid: widget.staff.id,
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            whatsapp: _whatsapp.text.trim(),
            specialty: _specialty.text.trim(),
            bio: _bio.text.trim(),
            photoUrl: _photoUrl,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on RepositoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit trainer profile'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundImage: _photoUrl == null
                          ? null
                          : dfAvatarImageProvider(_photoUrl!),
                      child: _photoUrl == null
                          ? const Icon(Icons.person_outline)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Upload photo'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a name.' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                    hintText: '+919876543210',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _whatsapp,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp number (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _specialty,
                  decoration: const InputDecoration(
                    labelText: 'Specialty (e.g. Strength & Mobility)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _bio,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Trainer bio'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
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
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class _AddTrainerDialog extends ConsumerStatefulWidget {
  const _AddTrainerDialog();

  @override
  ConsumerState<_AddTrainerDialog> createState() => _AddTrainerDialogState();
}

class _AddTrainerDialogState extends ConsumerState<_AddTrainerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _specialty = TextEditingController();
  final _bio = TextEditingController();
  late final TextEditingController _password;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rng = Random.secure();
    _password = TextEditingController(
      text: List.generate(10, (_) => chars[rng.nextInt(chars.length)]).join(),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _specialty.dispose();
    _bio.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(adminRepositoryProvider);
      final created = await repo.createMember(
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        phone: _phone.text.trim(),
        goal: MemberGoal.stayActive,
        heightCm: 170,
        weightKg: 70,
        preferredUnit: WeightUnit.kg,
      );
      await repo.setRole(uid: created.id, role: UserRole.trainer);
      await repo.updateMemberProfile(
        uid: created.id,
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        whatsapp: _whatsapp.text.trim(),
        specialty: _specialty.text.trim(),
        bio: _bio.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RepositoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add trainer account'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a name.' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: (v) => (v ?? '').contains('@')
                      ? null
                      : 'Enter a valid email.',
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _password,
                  decoration: const InputDecoration(
                    labelText: 'Temporary password',
                  ),
                  validator: (v) =>
                      (v ?? '').length < 6 ? 'At least 6 characters.' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Phone (optional)'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _whatsapp,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _specialty,
                  decoration: const InputDecoration(
                    labelText: 'Specialty (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _bio,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Bio (optional)'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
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
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Creating…' : 'Create trainer'),
        ),
      ],
    );
  }
}
