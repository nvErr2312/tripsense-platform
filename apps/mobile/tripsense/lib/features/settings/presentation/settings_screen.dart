import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_dialog.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/app_tabs.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/sections.dart';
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
      builder: (context) => AppDialog(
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
    final colors = context.colors;
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;
    final current =
        ref.watch(localeProvider)?.languageCode ??
        Localizations.localeOf(context).languageCode;
    final mode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(leading: linkBack(context), title: Text(l10n.navSettings)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          SectionCard(
            title: l10n.settingsTheme,
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              Row(
                key: const Key('theme-picker'),
                children: [
                  for (final option in [
                    (ThemeMode.system, l10n.settingsThemeSystem),
                    (ThemeMode.light, l10n.settingsThemeLight),
                    (ThemeMode.dark, l10n.settingsThemeDark),
                  ])
                    Expanded(
                      child: _ThemeOption(
                        mode: option.$1,
                        label: option.$2,
                        selected: mode == option.$1,
                        onTap: () => ref
                            .read(themeModeProvider.notifier)
                            .select(option.$1),
                      ),
                    ),
                ],
              ),
            ],
          ),
          SectionCard(
            key: const Key('language-picker'),
            title: l10n.settingsLanguage,
            children: [
              for (final option in [
                ('vi', l10n.settingsLanguageVi),
                ('en', l10n.settingsLanguageEn),
              ])
                SettingRow(
                  icon: AppIcons.translate,
                  title: option.$2,
                  trailing: Icon(
                    current == option.$1
                        ? AppIcons.checkCircleFill
                        : AppIcons.circle,
                    color: current == option.$1
                        ? colors.primary
                        : colors.border,
                  ),
                  onTap: () => ref
                      .read(localeProvider.notifier)
                      .select(Locale(option.$1)),
                ),
            ],
          ),
          SectionCard(
            title: l10n.settingsAccount,
            children: [
              if (user != null)
                SettingRow(
                  key: const Key('open-notification-settings'),
                  icon: AppIcons.bell,
                  title: l10n.notifSettingsTitle,
                  onTap: () => context.push(Routes.notificationSettings),
                ),
              if (user != null && user.hasPassword)
                AppExpandable(
                  key: const Key('open-password'),
                  leading: const Icon(AppIcons.shieldCheck, size: 22),
                  title: Text(
                    l10n.settingsChangePassword,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: const _ChangePasswordForm(),
                )
              else if (user != null)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    l10n.settingsNoPassword,
                    key: const Key('no-password-note'),
                  ),
                ),
              SettingRow(
                key: const Key('chat-blocked'),
                icon: AppIcons.prohibit,
                title: l10n.chatBlockedUsers,
                onTap: () => context.push(Routes.chatBlocked),
              ),
              if (user != null)
                SettingRow(
                  key: const Key('logout-all'),
                  icon: AppIcons.devices,
                  titleColor: colors.destructive,
                  title: l10n.settingsLogoutAll,
                  onTap: () => _logoutAll(context, ref),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A miniature screen that shows what each theme looks like.
class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final light = AppColors.light.background;
    final dark = AppColors.dark.card;
    final background = switch (mode) {
      ThemeMode.light => [light, light],
      ThemeMode.dark => [dark, dark],
      ThemeMode.system => [light, dark],
    };
    Widget line(double width, Color color) => Container(
      width: width,
      height: 6,
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: Key('theme-${mode.name}'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              Container(
                height: 78,
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  // Only "system" is split in two; a gradient of one colour
                  // still draws a seam down the middle.
                  color: mode == ThemeMode.system ? null : background.first,
                  gradient: mode != ThemeMode.system
                      ? null
                      : LinearGradient(
                          colors: background,
                          stops: const [0.5, 0.5],
                        ),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(
                    color: selected ? colors.primary : colors.border,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppColors.light.brand,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    line(44, AppColors.light.ring),
                    line(30, AppColors.light.border),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? colors.foreground : colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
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
