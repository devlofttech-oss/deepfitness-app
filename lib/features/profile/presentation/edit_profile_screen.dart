import 'dart:typed_data';

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/profile/application/profile_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Profile & Photo screen: members can update only their profile picture;
/// all identity and body profile fields are read-only and managed by staff.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  Uint8List? _pickedPhoto;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(profileControllerProvider.notifier).clearError();
    });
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
        header: DfTopBar(title: 'PROFILE & PHOTO'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final unit = member.preferredUnit;
    final bmi = member.bmi;
    final failure = saving.hasError ? saving.error : null;
    final ec = member.emergencyContact;

    return DfScreen(
      header: const DfTopBar(title: 'PROFILE & PHOTO'),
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
              label: 'SAVE PHOTO',
              isLoading: saving.isLoading,
              onPressed: (saving.isLoading || _pickedPhoto == null)
                  ? null
                  : _savePhoto,
            ),
          ),
        ],
      ),
      body: Column(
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
          const SizedBox(height: 14),
          const DfBanner(
            icon: Icons.lock_outline_rounded,
            message:
                'Profile details are managed by Deep Fitness Mysore staff. You can update your profile picture here.',
          ),
          const SizedBox(height: 18),
          Text(
            'MEMBER DETAILS (READ-ONLY)',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 10),
          DfCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            child: Column(
              children: [
                _ReadOnlyRow(
                  label: 'FULL NAME',
                  value: member.name.trim().isEmpty ? '—' : member.name.trim(),
                ),
                _ReadOnlyRow(
                  label: 'PHONE',
                  value: (member.phone ?? '').trim().isEmpty
                      ? '—'
                      : member.phone!.trim(),
                ),
                _ReadOnlyRow(
                  label: 'EMAIL',
                  value: (member.email ?? '').trim().isEmpty
                      ? '—'
                      : member.email!.trim(),
                ),
                _ReadOnlyRow(
                  label: 'HEIGHT',
                  value: member.heightCm > 0
                      ? '${member.heightCm.toStringAsFixed(0)} cm'
                      : '—',
                ),
                _ReadOnlyRow(
                  label: 'WEIGHT',
                  value: member.currentWeight > 0
                      ? formatWeight(member.currentWeight, unit)
                      : '—',
                ),
                _ReadOnlyRow(
                  label: 'BMI',
                  value: bmi == null
                      ? '—'
                      : '${bmi.toStringAsFixed(1)} · ${bmiCategoryLabel(bmi)}',
                ),
                _ReadOnlyRow(
                  label: 'GOAL',
                  value: member.goal.trim().isEmpty
                      ? '—'
                      : MemberGoal.labelFor(member.goal),
                  isLast: ec == null || ec.isEmpty,
                ),
                if (ec != null && !ec.isEmpty)
                  _ReadOnlyRow(
                    label: 'EMERGENCY CONTACT',
                    value: [
                      if (ec.name.isNotEmpty) ec.name,
                      if (ec.relationship.isNotEmpty) '(${ec.relationship})',
                      if (ec.phone.isNotEmpty) ec.phone,
                    ].join(' '),
                    isLast: true,
                  ),
              ],
            ),
          ),
          if (failure != null) ...[
            const SizedBox(height: 14),
            DfBanner(
              tone: BannerTone.warning,
              message: failure is RepositoryFailure
                  ? failure.message
                  : 'Could not save photo. Please try again.',
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _savePhoto() async {
    final bytes = _pickedPhoto;
    if (bytes == null) return;

    final saved = await ref
        .read(profileControllerProvider.notifier)
        .savePhoto(bytes);
    if (!mounted) return;
    if (saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated.')),
      );
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop();
      } else {
        Navigator.of(context).maybePop();
      }
    }
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: p.borderFaint)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: DfText.eyebrow(color: p.textMuted, size: 10),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: DfText.body(color: p.text),
            ),
          ),
        ],
      ),
    );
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
