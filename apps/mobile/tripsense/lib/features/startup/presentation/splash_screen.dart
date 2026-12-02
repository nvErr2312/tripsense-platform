import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/gen/app_localizations.dart';
import '../../auth/presentation/session_controller.dart';

/// Shown while the session is restored from the persisted refresh cookie, and
/// when the server cannot be reached to do that.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final offline = ref.watch(sessionControllerProvider) is SessionOffline;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.appName,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 24),
              if (!offline)
                const CircularProgressIndicator()
              else ...[
                Text(l10n.errNetwork, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('startup-retry'),
                  onPressed: () => ref
                      .read(sessionControllerProvider.notifier)
                      .retryRestore(),
                  child: Text(l10n.commonRetry),
                ),
                TextButton(
                  key: const Key('startup-sign-in'),
                  onPressed: () => ref
                      .read(sessionControllerProvider.notifier)
                      .giveUpRestore(),
                  child: Text(l10n.startupSignInInstead),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
