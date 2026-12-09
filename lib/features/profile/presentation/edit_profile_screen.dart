import 'dart:typed_data';

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/profile/application/profile_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Edit Profile screen (`phase6.png`): avatar picker, full name, phone,
/// email, height + weight with live BMI preview, goal chips, and emergency
/// contact fields.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _emergencyNameController = TextEditingController();
  final _emergencyRelationController = TextEditingController();
  final _emergencyPhoneController = TextEditingController();

  String _goal = MemberGoal.buildMuscle;
  Uint8List? _pickedPhoto;
  bool _loaded = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _emergencyNameController.dispose();
    _emergencyRelationController.dispose();
    _emergencyPhoneController.dispose();
    super.dispose();
  }

  void _prefill(Member member) {
    if (_loaded) return;
    _loaded = true;
    _nameController.text = member.name;
    _phoneController.text = member.phone ?? '';
    _emailController.text = member.email ?? '';
    if (member.heightCm > 0) {
      _heightController.text = member.heightCm.toStringAsFixed(0);
    }
    if (member.currentWeight > 0) {
      _weightController.text = formatWeightNumber(
        member.currentWeight,
        member.preferredUnit,
      );
    }
    if (MemberGoal.all.contains(member.goal)) {
      _goal = member.goal;
    }
    final ec = member.emergencyContact;
    if (ec != null) {
      _emergencyNameController.text = ec.name;
      _emergencyRelationController.text = ec.relationship;
      _emergencyPhoneController.text = ec.phone;
    }
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (mounted) setState(() => _pickedPhoto = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final session = ref.watch(authControllerProvider).value;
    final member = session?.member;
    final saving = ref.watch(profileControllerProvider);

    if (member == null) {
      return const DfScreen(
        header: DfTopBar(title: 'EDIT PROFILE'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    _prefill(member);
    final unit = member.preferredUnit;
    final liveHeight = double.tryParse(_heightController.text.trim()) ?? 0;
    final liveWeightRaw = double.tryParse(_weightController.text.trim()) ?? 0;
    final liveWeightKg = liveWeightRaw > 0
        ? displayToKg(liveWeightRaw, unit)
        : 0.0;
    final liveBmi = (liveHeight > 0 && liveWeightKg > 0)
        ? computeBmi(heightCm: liveHeight, weightKg: liveWeightKg)
        : null;
    final failure = saving.hasError ? saving.error : null;

    return DfScreen(
      header: const DfTopBar(title: 'EDIT PROFILE'),
      footer: Row(
        children: [
          SizedBox(
            width: 110,
            child: SecondaryButton(
              label: 'Cancel',
              onPressed: saving.isLoading ? null : () => context.pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PrimaryButton(
              label: 'SAVE CHANGES',
              isLoading: saving.isLoading,
              onPressed: saving.isLoading ? null : () => _save(unit),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _AvatarPreview(
                  name: member.name,
                  photoUrl: member.photoUrl,
                  picked: _pickedPhoto,
                ),
                const SizedBox(width: 15),
                SecondaryButton(
                  label: 'Change photo',
                  expand: false,
                  height: 42,
                  onPressed: saving.isLoading ? null : _pickPhoto,
                ),
              ],
            ),
            const SizedBox(height: 18),
            DfTextField(
              label: 'FULL NAME',
              controller: _nameController,
              validator: validateName,
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: DfTextField(
                    label: 'PHONE',
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DfTextField(
                    label: 'EMAIL',
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    validator: validateOptionalEmail,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: DfTextField(
                    label: 'HEIGHT (CM)',
                    controller: _heightController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DfTextField(
                    label: 'WEIGHT (${weightUnitLabel(unit).toUpperCase()})',
                    controller: _weightController,
                    helper: liveBmi == null
                        ? null
                        : 'BMI ${liveBmi.toStringAsFixed(1)} · ${bmiCategoryLabel(liveBmi)}',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text('GOAL', style: DfText.eyebrow(color: p.textMuted, size: 10.5)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final g in MemberGoal.all)
                  ChoiceChipButton(
                    label: MemberGoal.labelFor(g),
                    selected: _goal == g,
                    onPressed: () => setState(() => _goal = g),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'EMERGENCY CONTACT',
              style: DfText.eyebrow(color: p.textMuted, size: 10.5),
            ),
            const SizedBox(height: 10),
            DfTextField(
              label: 'CONTACT NAME',
              controller: _emergencyNameController,
              hint: 'Optional',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DfTextField(
                    label: 'RELATIONSHIP',
                    controller: _emergencyRelationController,
                    hint: 'e.g. Sister',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DfTextField(
                    label: 'MOBILE',
                    controller: _emergencyPhoneController,
                    keyboardType: TextInputType.phone,
                  ),
                ),
              ],
            ),
            if (failure != null) ...[
              const SizedBox(height: 14),
              DfBanner(
                tone: BannerTone.warning,
                message: failure is RepositoryFailure
                    ? failure.message
                    : 'Could not save changes. Please try again.',
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _save(WeightUnit unit, {String? currentPassword}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final h = double.tryParse(_heightController.text.trim());
    final wRaw = double.tryParse(_weightController.text.trim());
    final wKg = (wRaw != null && wRaw > 0) ? displayToKg(wRaw, unit) : null;

    final ecName = _emergencyNameController.text.trim();
    final ecRel = _emergencyRelationController.text.trim();
    final ecPhone = _emergencyPhoneController.text.trim();
    final ec = (ecName.isEmpty && ecRel.isEmpty && ecPhone.isEmpty)
        ? null
        : EmergencyContact(name: ecName, relationship: ecRel, phone: ecPhone);

    final result = await ref
        .read(profileControllerProvider.notifier)
        .save(
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          email: _emailController.text.trim(),
          photoBytes: _pickedPhoto,
          currentPassword: currentPassword,
          goal: _goal,
          heightCm: (h != null && h > 0) ? h : null,
          currentWeight: wKg,
          emergencyContact: ec,
        );

    if (!mounted) return;
    if (result.needsReauth) {
      final pw = await _promptCurrentPassword();
      if (pw != null && pw.isNotEmpty && mounted) {
        await _save(unit, currentPassword: pw);
      }
      return;
    }

    if (result.saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.emailVerificationSent
                ? 'Profile saved. Check your inbox to verify your new email.'
                : 'Profile updated.',
          ),
        ),
      );
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop();
      } else {
        Navigator.of(context).maybePop();
      }
    }
  }

  Future<String?> _promptCurrentPassword() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm your password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Current password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }
}

class _AvatarPreview extends StatelessWidget {
  const _AvatarPreview({
    required this.name,
    required this.photoUrl,
    required this.picked,
  });

  final String name;
  final String? photoUrl;
  final Uint8List? picked;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final initial = name.trim().isEmpty ? 'M' : name.trim()[0].toUpperCase();
    return Container(
      width: 64,
      height: 64,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.purple, p.purpleDeep],
        ),
      ),
      child: picked != null
          ? Image.memory(picked!, fit: BoxFit.cover)
          : (photoUrl != null
                ? DfNetworkImage(url: photoUrl)
                : Center(
                    child: Text(
                      initial,
                      style: DfText.number(24, color: p.onHero),
                    ),
                  )),
    );
  }
}
