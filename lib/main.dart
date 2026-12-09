import 'package:deepfitness/admin/application/admin_theme_controller.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/app/router.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/config/firebase_setup.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/notifications/application/notification_handler.dart';
import 'package:deepfitness/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Handles a push that arrives while the app is not running.
///
/// It must be a top-level function: the background isolate has none of
/// the app's state and looks this up by name.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Nothing more to do here: the system tray shows the notification, and
  // the tap is handled by onMessageOpenedApp once the app is awake.
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The app is dark-only, so the system bars are pinned to light icons over
  // the dark canvas instead of following the OS appearance setting.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Firebase is the backend, so a failure here is fatal rather than
  // something to carry on past: there is nothing for the app to read.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (useEmulator) {
    await connectToEmulators();
  }
  await configureTelemetry();

  FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);

  runApp(const ProviderScope(child: DeepFitnessApp()));
}

class DeepFitnessApp extends ConsumerStatefulWidget {
  const DeepFitnessApp({super.key});

  @override
  ConsumerState<DeepFitnessApp> createState() => _DeepFitnessAppState();
}

class _DeepFitnessAppState extends ConsumerState<DeepFitnessApp> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// The uid the `login` event was last logged for, so a rebuild or a
  /// profile refresh does not log it again.
  String? _loggedInUid;

  /// Logs `login` the first time the session becomes ready for a uid.
  /// Watches the session from outside the sign-in code, which is left as
  /// it is.
  void _onSession(AuthSession? session) {
    final user = session?.user;
    if (session == null || user == null) {
      _loggedInUid = null;
      return;
    }
    if (session.stage != AuthStage.ready || user.uid == _loggedInUid) return;
    _loggedInUid = user.uid;
    ref
        .read(analyticsEventsProvider)
        .login(loginMethodFor(user.providerData.map((p) => p.providerId)));
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      authControllerProvider,
      (_, next) => _onSession(next.value),
      fireImmediately: true,
    );
    // After the first frame, so the router and the messenger both exist
    // before a notification tries to navigate.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(notificationHandlerProvider)
          .start(
            router: ref.read(appRouterProvider),
            messengerKey: _messengerKey,
          );
    });
  }

  @override
  void dispose() {
    ref.read(notificationHandlerProvider).dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final session = ref.watch(authControllerProvider).value;
    final isAdmin = session?.role == UserRole.admin;
    final adminMode = ref.watch(adminThemeModeProvider);
    final useAdminTheme = kIsWeb && isAdmin;
    final memberThemeMode = themeModeForMember(session?.member?.themeMode);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      theme: useAdminTheme ? AppTheme.light : DfTheme.light,
      darkTheme: useAdminTheme ? AppTheme.dark : DfTheme.dark,
      themeMode: useAdminTheme ? adminMode : memberThemeMode,
      routerConfig: router,
    );
  }
}
