import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/shell/presentation/member_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('themeModeForMember maps dark, light, system, and null', () {
    expect(themeModeForMember(AppThemeMode.light), ThemeMode.light);
    expect(themeModeForMember(AppThemeMode.system), ThemeMode.system);
    expect(themeModeForMember(AppThemeMode.dark), ThemeMode.dark);
    expect(themeModeForMember(null), ThemeMode.dark);
  });

  testWidgets('v2 kit renders cleanly across dark and light palettes', (
    tester,
  ) async {
    for (final theme in [DfTheme.dark, DfTheme.light]) {
      var tapped = false;
      var toggleValue = false;
      var segment = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: StatefulBuilder(
            builder: (context, setState) => DfScreen(
              header: const DfTopBar(title: 'TEST SCREEN', subtitle: 'Subtitle'),
              footer: PrimaryButton(
                label: 'CONTINUE',
                icon: Icons.arrow_forward_rounded,
                onPressed: () => tapped = true,
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GradientPanel(
                    child: Text(
                      'HERO',
                      style: DfText.h2(color: context.df.onHero),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: StatTile(value: '23.4', label: 'BMI')),
                      SizedBox(width: 8),
                      Expanded(child: StatTile(value: '12', label: 'STREAK')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SkewCard(
                    accentBar: context.df.yellow,
                    child: Text('KETTLEBELL', style: DfText.h4(color: context.df.text)),
                  ),
                  const SizedBox(height: 12),
                  SegmentedControl(
                    items: const ['WEEK', 'MONTH', 'ALL'],
                    selectedIndex: segment,
                    onChanged: (i) => setState(() => segment = i),
                  ),
                  const SizedBox(height: 12),
                  SimpleBarChart(
                    showValues: true,
                    bars: const [
                      (label: 'M', factor: 0.7, value: '1200'),
                      (label: 'T', factor: 0.95, value: '2400'),
                      (label: 'W', factor: 0.0, value: null),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DfToggleRow(
                    title: 'Reminders',
                    subtitle: 'Before sessions',
                    value: toggleValue,
                    onChanged: (v) => setState(() => toggleValue = v),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('TEST SCREEN'), findsOneWidget);
      expect(find.text('HERO'), findsOneWidget);
      expect(find.text('KETTLEBELL'), findsOneWidget);
      await tester.tap(find.text('CONTINUE'));
      expect(tapped, isTrue);
      await tester.tap(find.text('MONTH'));
      await tester.pump();
    }
  });

  testWidgets('MemberShell shows 5 v2 tabs including PROGRESS', (tester) async {
    expect(navTabForLocation('/'), NavTab.home);
    expect(navTabForLocation('/plan/exercise'), NavTab.workouts);
    expect(navTabForLocation('/classes'), NavTab.classes);
    expect(navTabForLocation('/reports'), NavTab.progress);
    expect(navTabForLocation('/progress'), NavTab.progress);
    expect(navTabForLocation('/profile'), NavTab.profile);
    expect(navTabForLocation('/events'), NavTab.home);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [isOfflineProvider.overrideWith((ref) => Stream.value(false))],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const MemberShell(
            location: '/reports',
            child: Center(child: Text('Progress body')),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('WORKOUTS'), findsOneWidget);
    expect(find.text('CLASSES'), findsOneWidget);
    expect(find.text('PROGRESS'), findsOneWidget);
    expect(find.text('PROFILE'), findsOneWidget);
    expect(find.text('EVENTS'), findsNothing);
  });

  testWidgets('the Profile tab shows the photo, else the icon', (tester) async {
    Future<void> nav(String? photo) => tester.pumpWidget(
      MaterialApp(
        theme: DfTheme.dark,
        home: Scaffold(
          bottomNavigationBar: DfBottomNav(
            current: NavTab.profile,
            onSelect: (_) {},
            profilePhotoUrl: photo,
          ),
        ),
      ),
    );

    await nav(null);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    await nav('  ');
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: DfTheme.dark,
        home: Scaffold(
          bottomNavigationBar: DfBottomNav(
            current: NavTab.profile,
            onSelect: (_) {},
            profileName: 'Arjun',
          ),
        ),
      ),
    );
    expect(find.text('A'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline_rounded), findsNothing);

    await nav('https://example.test/me.jpg');
    expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
    expect(find.byType(ClipOval), findsOneWidget);
    expect(find.text('PROFILE'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
