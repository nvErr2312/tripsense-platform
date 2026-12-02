import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../auth/data/auth_repository_impl.dart';
import '../../auth/presentation/auth_form_support.dart';
import '../../auth/presentation/session_controller.dart';
import '../../trips/presentation/trip_labels.dart';
import 'locale_controller.dart';
import 'theme_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _logoutAll(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.settingsLogoutAll),
        content: Text(l10n.settingsLogoutAllHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            key: const Key('confirm-logout-all'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.commonLogout),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(sessionControllerProvider.notifier).logoutAll();
    } on Object catch (e) {
      // The session stays as it was; show a safe, localized message.
      if (context.mounted) showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;
    final current =
        ref.watch(localeProvider)?.languageCode ??
        Localizations.localeOf(context).languageCode;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          Text(l10n.settingsLanguage, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<String>(
            key: const Key('language-picker'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'vi', label: Text(l10n.settingsLanguageVi)),
              ButtonSegment(value: 'en', label: Text(l10n.settingsLanguageEn)),
            ],
            selected: {current},
            onSelectionChanged: (value) =>
                ref.read(localeProvider.notifier).select(Locale(value.first)),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.settingsTheme, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<ThemeMode>(
            key: const Key('theme-picker'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.settingsThemeSystem),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.settingsThemeLight),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(l10n.settingsThemeDark),
              ),
            ],
            selected: {ref.watch(themeModeProvider)},
            onSelectionChanged: (value) =>
                ref.read(themeModeProvider.notifier).select(value.first),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.settingsAccount, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          if (user != null && user.hasPassword)
            const _ChangePasswordForm()
          else if (user != null)
            Text(l10n.settingsNoPassword, key: const Key('no-password-note')),
          if (user != null) ...[
            const SizedBox(height: AppSpacing.xl),
            OutlinedButton.icon(
              key: const Key('logout-all'),
              icon: const Icon(Icons.devices_outlined),
              label: Text(l10n.settingsLogoutAll),
              onPressed: () => _logoutAll(context, ref),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          ListTile(
            key: const Key('open-support'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.help_outline),
            title: Text(l10n.settingsSupport),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.support),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordForm extends ConsumerStatefulWidget {
  const _ChangePasswordForm();

  @override
  ConsumerState<_ChangePasswordForm> createState() =>
      _ChangePasswordFormState();
}

class _ChangePasswordFormState extends ConsumerState<_ChangePasswordForm>
    with SubmitMixin<_ChangePasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit(AppLocalizations l10n) => submit(() async {
    await ref
        .read(authRepositoryProvider)
        .changePassword(
          currentPassword: _current.text,
          newPassword: _next.text,
        );
    if (!mounted) return;
    _current.clear();
    _next.clear();
    formKey.currentState?.reset();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.settingsPasswordChanged)));
  }, unauthorizedMessage: l10n.settingsPasswordWrong);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final validators = AuthValidators(l10n);
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('current-password'),
            controller: _current,
            obscureText: true,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l10n.settingsCurrentPassword,
            ),
            validator: validators.requiredPassword,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            key: const Key('new-password'),
            controller: _next,
            obscureText: true,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: l10n.settingsNewPassword),
            validator: validators.newPassword,
            onFieldSubmitted: (_) => _submit(l10n),
          ),
          const SizedBox(height: AppSpacing.lg),
          FormError(errorText),
          SubmitButton(
            key: const Key('change-password'),
            label: l10n.settingsChangePassword,
            busy: busy,
            onPressed: () => _submit(l10n),
          ),
        ],
      ),
    );
  }
}
