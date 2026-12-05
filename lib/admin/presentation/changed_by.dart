import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The display name for a staff uid: their member name, else their email,
/// else a short form of the uid. Cached per uid for the session.
final staffNameProvider = FutureProvider.family<String, String>((
  ref,
  uid,
) async {
  try {
    final member = await ref.watch(adminRepositoryProvider).member(uid);
    final name = member?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = member?.email?.trim() ?? '';
    if (email.isNotEmpty) return email;
  } on Object {
    // Fall through to the uid: a name that will not load is not an error
    // worth showing on every row.
  }
  return uid.length > 8 ? 'staff ${uid.substring(0, 8)}' : 'staff $uid';
});

/// Who last changed a record, and when: "Last changed by Asha · 3 Dec, 14:05".
///
/// The uid is the last editor (`updatedBy`), or the creator when the record
/// was never edited from the dashboard. A record written before these
/// stamps existed shows nothing rather than a guess.
String? lastChangedUid(BaseFields base) => base.updatedBy ?? base.createdBy;

class ChangedByLine extends ConsumerWidget {
  const ChangedByLine({super.key, required this.base});

  final BaseFields base;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = lastChangedUid(base);
    if (uid == null || uid.isEmpty) return const SizedBox.shrink();

    final name = ref.watch(staffNameProvider(uid)).value ?? '…';
    final at = base.updatedAt ?? base.createdAt;
    return Text(
      'Last changed by $name${at == null ? '' : ' · ${formatIst(at)}'}',
      style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
    );
  }
}
