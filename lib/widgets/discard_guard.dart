import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DiscardGuard extends StatelessWidget {
  final bool Function() hasChanges;
  final bool busy;
  final Widget child;

  const DiscardGuard({
    super.key,
    required this.hasChanges,
    required this.child,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || busy) return;
        if (hasChanges()) {
          final discard = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Discard changes?'),
              content: const Text(
                  'You have unsaved changes. Are you sure you want to discard them?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Keep Editing'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('Discard',
                      style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
          );
          if (discard != true) return;
        }
        if (context.mounted) Navigator.pop(context);
      },
      child: child,
    );
  }
}