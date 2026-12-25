import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

enum _MemberFilter { all, active, lapsed, staff }

/// Full-screen laptop member console with stats, search, filters, and inline
/// workout log expansion.
class AdminMembersScreen extends ConsumerStatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  ConsumerState<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends ConsumerState<AdminMembersScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _MemberFilter _filter = _MemberFilter.all;

  /// Set by the first search or filter, and kept: from then on the screen
  /// works from every member instead of the pages loaded so far.
  bool _wholeGym = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Member> _applyFilters(List<Member> list) {
    return list.where((member) {
      final matchesFilter = switch (_filter) {
        _MemberFilter.all => true,
        _MemberFilter.active => !member.isLapsed,
        _MemberFilter.lapsed => member.isLapsed,
        _MemberFilter.staff => member.role.isStaff,
      };
      if (!matchesFilter) return false;
      if (_query.isEmpty) return true;

      return member.name.toLowerCase().contains(_query) ||
          (member.email ?? '').toLowerCase().contains(_query) ||
          (member.phone ?? '').toLowerCase().contains(_query);
    }).toList();
  }

  void _refresh() {
    ref.invalidate(adminMembersProvider);
    ref.invalidate(adminAllMembersProvider);
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = _MemberFilter.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(adminMembersProvider);
    final everyone = _wholeGym ? ref.watch(adminAllMembersProvider) : null;
    final palette = AdminPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Members',
          subtitle: 'Search members and review workout logs.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              AdminActionButton(
                label: 'Refresh',
                icon: Icons.refresh,
                compact: false,
                onPressed: _refresh,
              ),
            ],
          ),
        ),
        Expanded(
          child: members.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: AdminSurfaceCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 32,
                      color: palette.dangerFg,
                    ),
                    const SizedBox(height: 12),
                    Text('$error', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    AdminActionButton(
                      label: 'Retry',
                      icon: Icons.refresh,
                      compact: false,
                      onPressed: _refresh,
                    ),
                  ],
                ),
              ),
            ),
            data: (loaded) {
              final list = everyone?.value ?? loaded;
              final activeCount = list.where((m) => !m.isLapsed).length;
              final lapsedCount = list.where((m) => m.isLapsed).length;
              final staffCount = list.where((m) => m.role.isStaff).length;
              final filtered = _applyFilters(list);
              final narrowed =
                  _query.isNotEmpty || _filter != _MemberFilter.all;
              // Results from the loaded pages alone would look complete when
              // they are not, so wait for everyone before showing any.
              final waiting =
                  narrowed && everyone != null && !everyone.hasValue;
              final showLoadMore =
                  !narrowed &&
                  !(everyone?.hasValue ?? false) &&
                  ref.read(adminMembersProvider.notifier).hasMore;

              return Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RepaintBoundary(
                      child: _StatsStrip(
                        total: list.length,
                        active: activeCount,
                        lapsed: lapsedCount,
                      ),
                    ),
                    const SizedBox(height: 16),
                    RepaintBoundary(
                      child: _FilterToolbar(
                        controller: _searchController,
                        query: _query,
                        selectedFilter: _filter,
                        counts: (
                          all: list.length,
                          active: activeCount,
                          lapsed: lapsedCount,
                          staff: staffCount,
                        ),
                        onQueryChanged: (val) => setState(() {
                          _query = val.trim().toLowerCase();
                          if (_query.isNotEmpty) _wholeGym = true;
                        }),
                        onClearSearch: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        onFilterChanged: (f) => setState(() {
                          _filter = f;
                          if (f != _MemberFilter.all) _wholeGym = true;
                        }),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: AdminSurfaceCard(
                        padding: EdgeInsets.zero,
                        child: waiting
                            ? _SearchPending(
                                failed:
                                    everyone.hasError && !everyone.isLoading,
                                onRetry: () =>
                                    ref.invalidate(adminAllMembersProvider),
                              )
                            : filtered.isEmpty
                            ? _EmptyMembersState(
                                hasActiveFilters: narrowed,
                                onClear: _clearFilters,
                              )
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final wideTable = constraints.maxWidth >= 820;
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (wideTable) const _TableColumnHeader(),
                                      Expanded(
                                        child: ListView.separated(
                                          scrollCacheExtent:
                                              const ScrollCacheExtent.pixels(
                                                360,
                                              ),
                                          itemCount:
                                              filtered.length +
                                              (showLoadMore ? 1 : 0),
                                          separatorBuilder: (_, _) => Container(
                                            height: 1,
                                            color: palette.border,
                                          ),
                                          itemBuilder: (context, index) {
                                            if (index == filtered.length) {
                                              return LoadMoreRow(
                                                hasMore: true,
                                                onTap: () => ref
                                                    .read(
                                                      adminMembersProvider
                                                          .notifier,
                                                    )
                                                    .loadMore(),
                                              );
                                            }
                                            final member = filtered[index];
                                            return _MemberTableRow(
                                              key: ValueKey(member.id),
                                              member: member,
                                              wideTable: wideTable,
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Stands in for the results while every member is being read, or when that
/// read failed.
class _SearchPending extends StatelessWidget {
  const _SearchPending({required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (!failed) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Could not search all members.'),
          const SizedBox(height: 12),
          AdminActionButton(
            label: 'Retry',
            icon: Icons.refresh,
            compact: false,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({
    required this.total,
    required this.active,
    required this.lapsed,
  });

  final int total;
  final int active;
  final int lapsed;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = [
          AdminStatTile(
            label: 'Loaded Members',
            value: '$total',
            icon: Icons.groups_outlined,
            subtitle: 'Accounts in view',
          ),
          AdminStatTile(
            label: 'Active Memberships',
            value: '$active',
            icon: Icons.verified_outlined,
            toneColor: palette.successFg,
            subtitle: 'Good standing',
          ),
          AdminStatTile(
            label: 'Lapsed Memberships',
            value: '$lapsed',
            icon: Icons.event_busy_outlined,
            toneColor: lapsed > 0 ? palette.dangerFg : palette.muted,
            subtitle: 'Needs renewal',
          ),
        ];

        if (constraints.maxWidth < 740) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i < cards.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 16),
            Expanded(child: cards[1]),
            const SizedBox(width: 16),
            Expanded(child: cards[2]),
          ],
        );
      },
    );
  }
}

class _FilterToolbar extends StatelessWidget {
  const _FilterToolbar({
    required this.controller,
    required this.query,
    required this.selectedFilter,
    required this.counts,
    required this.onQueryChanged,
    required this.onClearSearch,
    required this.onFilterChanged,
  });

  final TextEditingController controller;
  final String query;
  final _MemberFilter selectedFilter;
  final ({int all, int active, int lapsed, int staff}) counts;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<_MemberFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final filterItems = [
      (_MemberFilter.all, 'All (${counts.all})'),
      (_MemberFilter.active, 'Active (${counts.active})'),
      (_MemberFilter.lapsed, 'Lapsed (${counts.lapsed})'),
      (_MemberFilter.staff, 'Staff (${counts.staff})'),
    ];

    final searchField = TextField(
      controller: controller,
      onChanged: onQueryChanged,
      decoration: InputDecoration(
        hintText: 'Search by name, email, or phone',
        prefixIcon: const Icon(Icons.search, size: 19),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close, size: 18),
                onPressed: onClearSearch,
              ),
      ),
    );

    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in filterItems)
          _FilterPill(
            label: label,
            selected: selectedFilter == value,
            onTap: () => onFilterChanged(value),
          ),
      ],
    );

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 860) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [searchField, const SizedBox(height: 12), chips],
            );
          }

          return Row(
            children: [
              Expanded(child: searchField),
              const SizedBox(width: 16),
              Container(width: 1, height: 28, color: palette.border),
              const SizedBox(width: 16),
              chips,
            ],
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Material(
      color: selected ? palette.accentSoftBg : palette.hover,
      borderRadius: BorderRadius.circular(Radii.full),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.full),
            border: Border.all(
              color: selected
                  ? palette.accentText.withValues(alpha: 0.45)
                  : palette.border,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: selected ? palette.accentText : palette.muted,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _TableColumnHeader extends StatelessWidget {
  const _TableColumnHeader();

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final headerStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: palette.subtle, letterSpacing: 0.8);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: palette.hover,
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('MEMBER', style: headerStyle)),
          Expanded(flex: 2, child: Text('PHONE', style: headerStyle)),
          SizedBox(width: 112, child: Text('ROLE', style: headerStyle)),
          SizedBox(width: 116, child: Text('STATUS', style: headerStyle)),
          SizedBox(width: 100, child: Text('EXPIRY', style: headerStyle)),
          SizedBox(
            width: 160,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text('ACTIONS', style: headerStyle),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberTableRow extends ConsumerStatefulWidget {
  const _MemberTableRow({
    super.key,
    required this.member,
    required this.wideTable,
  });

  final Member member;
  final bool wideTable;

  @override
  ConsumerState<_MemberTableRow> createState() => _MemberTableRowState();
}

class _MemberTableRowState extends ConsumerState<_MemberTableRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final palette = AdminPalette.of(context);
    final name = member.name.isEmpty ? 'Unnamed member' : member.name;
    final email = (member.email ?? '').trim();
    final phone = (member.phone ?? '').trim();
    final lapsed = member.isLapsed;

    final avatar = CircleAvatar(
      radius: 18,
      backgroundColor: palette.hover,
      backgroundImage: member.photoUrl == null
          ? null
          : dfAvatarImageProvider(member.photoUrl!),
      child: member.photoUrl == null
          ? Text(
              name[0].toUpperCase(),
              style: TextStyle(
                color: palette.text,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            )
          : null,
    );

    final statusBadge = AdminStatusBadge(
      label: lapsed ? 'Lapsed' : 'Active',
      foreground: lapsed ? palette.dangerFg : palette.successFg,
      background: lapsed ? palette.dangerBg : palette.successBg,
      showDot: true,
    );

    final roleBadge = AdminStatusBadge(
      label: _capitalize(member.role.name),
      foreground: member.role.isStaff ? palette.accentText : palette.muted,
      background: member.role.isStaff ? palette.accentSoftBg : palette.hover,
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AdminActionButton(
          label: 'Open',
          icon: Icons.open_in_new,
          tone: AdminButtonTone.accent,
          onPressed: () => context.go('/admin/members/${member.id}'),
        ),
        const SizedBox(width: 2),
        IconButton(
          tooltip: _expanded ? 'Hide logs' : 'Recent logs',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          ),
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            hoverColor: palette.hover,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: widget.wideTable
                  ? Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Row(
                            children: [
                              avatar,
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: palette.text,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (email.isNotEmpty)
                                      Text(
                                        email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: palette.muted),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            phone.isEmpty ? '—' : phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.muted),
                          ),
                        ),
                        SizedBox(
                          width: 112,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: roleBadge,
                          ),
                        ),
                        SizedBox(
                          width: 116,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: statusBadge,
                          ),
                        ),
                        SizedBox(
                          width: 100,
                          child: Text(
                            _MemberHistory._date(member.expiryDate),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: lapsed
                                      ? palette.dangerFg
                                      : palette.muted,
                                ),
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: actions,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            avatar,
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: palette.text,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  Text(
                                    [
                                      if (email.isNotEmpty) email,
                                      if (phone.isNotEmpty) phone,
                                    ].join(' · '),
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            statusBadge,
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [roleBadge, actions],
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (_expanded)
          Container(
            color: palette.hover.withValues(alpha: 0.6),
            padding: const EdgeInsets.only(top: 10),
            child: _MemberHistory(memberId: member.id),
          ),
      ],
    );
  }

  static String _capitalize(String value) =>
      value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
}

class _EmptyMembersState extends StatelessWidget {
  const _EmptyMembersState({
    required this.hasActiveFilters,
    required this.onClear,
  });

  final bool hasActiveFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search_outlined, size: 36, color: palette.subtle),
            const SizedBox(height: 12),
            Text(
              hasActiveFilters
                  ? 'No members match that.'
                  : 'No members loaded yet.',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: palette.text),
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: 12),
              AdminActionButton(
                label: 'Clear filters',
                icon: Icons.filter_alt_off_outlined,
                compact: false,
                onPressed: onClear,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Loaded only when a member row is expanded, so opening the list does not
/// pull every member's full workout history.
class _MemberHistory extends ConsumerWidget {
  const _MemberHistory({required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(memberHistoryProvider(memberId));
    final palette = AdminPalette.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(68, 0, 24, 16),
      child: history.when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => Text(
          'Could not load the history.',
          style: TextStyle(color: palette.dangerFg),
        ),
        data: (logs) => logs.isEmpty
            ? Text(
                'Nothing logged yet.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: palette.muted),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RECENT WORKOUT LOGS',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: palette.subtle, letterSpacing: 0.7),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in logs.take(20))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        '${_date(entry.completedAt)} · '
                        '${entry.exerciseName} · '
                        '${entry.skipped ? 'skipped${entry.skipReason == null ? '' : ' (${entry.skipReason}${entry.skipNote == null ? '' : ': ${entry.skipNote}'})'}' : '${entry.setsDone} sets'}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: entry.skipped ? palette.muted : palette.text,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  static String _date(DateTime? value) =>
      value == null ? '—' : '${value.day}/${value.month}/${value.year}';
}
