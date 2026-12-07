import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Controls light/dark appearance for the web admin portal.
///
/// The mobile member app stays dark-only; this state only affects the admin
/// dashboard so staff can work comfortably in bright office lighting.
final adminThemeModeProvider =
    NotifierProvider<AdminThemeController, ThemeMode>(
      AdminThemeController.new,
    );

class AdminThemeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void toggle() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }

  void setMode(ThemeMode mode) {
    state = mode;
  }
}
