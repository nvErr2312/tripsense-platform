import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/brand.dart';
import '../../../core/ui/failure_message.dart';
import '../../../l10n/gen/app_localizations.dart';

const minPasswordLength = 6;
const otpLength = 6;

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Field validators returning localized messages (null = valid).
class AuthValidators {
  const AuthValidators(this.l10n);
  final AppLocalizations l10n;

  String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return l10n.validationEmailRequired;
    return _emailPattern.hasMatch(text) ? null : l10n.validationEmail;
  }

  String? requiredPassword(String? value) =>
      (value == null || value.isEmpty) ? l10n.validationPasswordRequired : null;

  String? newPassword(String? value) =>
      (value ?? '').length >= minPasswordLength
      ? null
      : l10n.validationPasswordMin(minPasswordLength);

  String? otp(String? value) => RegExp(r'^\d{6}$').hasMatch(value?.trim() ?? '')
      ? null
      : l10n.validationOtp;
}

/// Shared busy/error handling for single-action auth forms.
mixin SubmitMixin<T extends StatefulWidget> on State<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? errorText;

  /// Validates, runs [action], and surfaces an [AppFailure] as [errorText].
  Future<void> submit(
    Future<void> Function() action, {
    String? unauthorizedMessage,
  }) async {
    if (busy || !(formKey.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      busy = true;
      errorText = null;
    });
    try {
      await action();
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(
        () => errorText = failureMessage(
          l10n,
          failure,
          unauthorized: unauthorizedMessage,
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// Common page chrome (web auth look): logo, optional gradient hero, bold
/// title + muted subtitle, then the form. Scroll-safe and width-limited.
class AuthFormPage extends StatelessWidget {
  const AuthFormPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.showBack = false,
    this.showRoute = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool showBack;
  final bool showRoute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;

    return Scaffold(
      // Back lives in a real app bar (system position), not beside the logo.
      appBar: showBack
          ? AppBar(
              backgroundColor: Colors.transparent,
              scrolledUnderElevation: 0,
              systemOverlayStyle: theme.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              leading: BackButton(onPressed: () => Navigator.maybePop(context)),
            )
          : null,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandHeader()),
                  const SizedBox(height: AppSpacing.xl),
                  if (showRoute) ...[
                    const PhotoCollage(),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                  Text(title, style: theme.textTheme.headlineMedium),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: InlineAlert(message!),
    );
  }
}

/// Primary pill button that shows a spinner while [busy].
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: context.colors.primaryForeground,
            ),
          )
        : Text(label),
  );
}

/// Password input with a show/hide toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.labelText,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String labelText;
  final FormFieldValidator<String>? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _obscure,
    autofillHints: widget.autofillHints,
    textInputAction: widget.textInputAction,
    validator: widget.validator,
    onFieldSubmitted: widget.onFieldSubmitted,
    decoration: InputDecoration(
      labelText: widget.labelText,
      suffixIcon: IconButton(
        icon: Icon(_obscure ? AppIcons.eye : AppIcons.eyeSlash),
        onPressed: () => setState(() => _obscure = !_obscure),
      ),
    ),
  );
}
