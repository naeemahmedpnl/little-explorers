import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_metrics.dart';
import '../../core/design_system/app_theme.dart';
import '../../l10n/l10n.dart';
import '../sync/cloud_backup.dart';
import '../sync/parent_account.dart';

/// What to tell a parent when a cloud call fails.
String cloudErrorText(AppLocalizations l10n, CloudException e) => switch (e.failure) {
  CloudFailure.notConfigured => l10n.backupUnavailable,
  CloudFailure.network => l10n.cloudNetworkError,
  CloudFailure.notSignedIn || CloudFailure.rejected => l10n.cloudRejectedError,
};

/// Parent sign-in with a one-time code sent by email. Behind the grown-up
/// gate; pops `true` once signed in.
class ParentSignInPage extends StatefulWidget {
  const ParentSignInPage({super.key});

  @override
  State<ParentSignInPage> createState() => _ParentSignInPageState();
}

class _ParentSignInPageState extends State<ParentSignInPage> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() body) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await body();
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = cloudErrorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = context.l10n.emailInvalid);
      return;
    }
    await _run(() async {
      await context.read<CloudBackupService>().account.sendCode(email);
      if (mounted) setState(() => _sentTo = email);
    });
  }

  Future<void> _verify() async {
    final account = context.read<CloudBackupService>().account;
    final l10n = context.l10n;
    await _run(() async {
      try {
        await account.verifyCode(_sentTo!, _code.text);
      } on CloudException catch (e) {
        if (e.failure != CloudFailure.rejected) rethrow;
        if (mounted) setState(() => _error = l10n.codeRejected);
        return;
      }
      if (mounted) context.pop(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sent = _sentTo != null;
    return Scaffold(
      backgroundColor: AppColors.bgParent,
      appBar: AppBar(
        backgroundColor: AppColors.bgParent,
        surfaceTintColor: Colors.transparent,
        title: Text(l10n.parentAccount, style: context.text.headlineMedium),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s5, AppSpacing.s2, AppSpacing.s5, AppSpacing.s6),
          children: [
            Text(l10n.signInTitle, style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.s2),
            Text(sent ? l10n.codeSentTo(_sentTo!) : l10n.signInBody, style: context.text.bodyMedium),
            const SizedBox(height: AppSpacing.s5),
            if (!sent)
              TextField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendCode(),
                decoration: InputDecoration(labelText: l10n.emailLabel, border: const OutlineInputBorder()),
              )
            else
              TextField(
                controller: _code,
                enabled: !_busy,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _verify(),
                style: context.text.titleLarge!.copyWith(letterSpacing: 6),
                decoration: InputDecoration(labelText: l10n.codeLabel, border: const OutlineInputBorder()),
              ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.s3),
              Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 20),
                  const SizedBox(width: AppSpacing.s2),
                  Expanded(
                    child: Text(
                      _error!,
                      style: context.text.bodySmall!.copyWith(color: AppColors.error),
                      semanticsLabel: _error,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.s5),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : (sent ? _verify : _sendCode),
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(sent ? l10n.signIn : l10n.sendCode),
            ),
            if (sent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _sentTo = null;
                        _code.clear();
                        _error = null;
                      }),
                child: Text(l10n.useDifferentEmail),
              ),
            const SizedBox(height: AppSpacing.s5),
            Text(l10n.backupConsent, style: context.text.bodySmall!.copyWith(color: AppColors.ink3)),
          ],
        ),
      ),
    );
  }
}
