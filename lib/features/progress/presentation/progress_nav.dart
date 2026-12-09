import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Back from a Progress page: to the page beneath, or to the Progress tab
/// when it was opened directly, from a notification say.
void backToProgress(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/reports');
  }
}
