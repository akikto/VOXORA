import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/controls.dart';

/// Settings: makes a recovery code and shows it once.
Future<void> showRecoveryCode(BuildContext context, AppState state) async {
  await showDialog<void>(
    context: context,
    builder: (context) => _RecoveryCodeDialog(state: state),
  );
  state.forgetRecoveryCode();
}

/// Welcome screen: takes a recovery code and brings the account back.
Future<void> showRecoveryEntry(BuildContext context, AppState state) async {
  state.clearRecoveryProblem();
  await showDialog<void>(
    context: context,
    builder: (context) => _RecoveryEntryDialog(state: state),
  );
}

String _problemText(AppLocalizations l10n, RecoveryProblem problem) =>
    switch (problem) {
      RecoveryProblem.offline => l10n.setupErrorOffline,
      RecoveryProblem.wrongCode => l10n.recoverWrongCode,
      RecoveryProblem.tooManyTries => l10n.recoverTooMany,
      RecoveryProblem.failed => l10n.recoverFailed,
      RecoveryProblem.humanCheck => l10n.humanCheckFailed,
    };

class _RecoveryCodeDialog extends StatefulWidget {
  const _RecoveryCodeDialog({required this.state});

  final AppState state;

  @override
  State<_RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<_RecoveryCodeDialog> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final code = state.recoveryCode;
        return AlertDialog(
          backgroundColor: VoxColors.paper,
          scrollable: true,
          title: Text(
            code == null ? l10n.recoveryCode : l10n.recoveryCodeTitle,
            style: voxText(24, weight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (code == null) ...[
                Text(l10n.recoveryCodeIntro, style: voxText(18)),
                if (state.recoveryCodeFailed) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.recoveryCodeFailed,
                      style: voxText(17, color: VoxColors.dangerText),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                VoxButton(
                  label: l10n.recoveryCodeMake,
                  height: 56,
                  fontSize: 19,
                  enabled: !state.recoveryCodeBusy,
                  onTap: () {
                    if (!state.recoveryCodeBusy) state.makeRecoveryCode();
                  },
                ),
                const SizedBox(height: 8),
                VoxButton(
                  label: l10n.cancel,
                  tone: ButtonTone.outline,
                  height: 56,
                  fontSize: 19,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    color: VoxColors.card,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: SelectableText(
                    code,
                    textAlign: TextAlign.center,
                    style: voxText(
                      24,
                      weight: FontWeight.w700,
                    ).copyWith(letterSpacing: 1.5),
                  ),
                ),
                const SizedBox(height: 14),
                Text(l10n.recoveryCodeKeep, style: voxText(17)),
                const SizedBox(height: 20),
                VoxButton(
                  label: _copied ? l10n.copied : l10n.copy,
                  tone: ButtonTone.outline,
                  height: 56,
                  fontSize: 19,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (mounted) setState(() => _copied = true);
                  },
                ),
                const SizedBox(height: 8),
                VoxButton(
                  label: l10n.ok,
                  height: 56,
                  fontSize: 19,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RecoveryEntryDialog extends StatefulWidget {
  const _RecoveryEntryDialog({required this.state});

  final AppState state;

  @override
  State<_RecoveryEntryDialog> createState() => _RecoveryEntryDialogState();
}

class _RecoveryEntryDialogState extends State<_RecoveryEntryDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final state = widget.state;
    if (state.recoveryBusy) return;
    final navigator = Navigator.of(context);
    if (await state.recoverAccount(_code.text) && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF8C98CF), width: 2),
    );
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final problem = state.recoveryProblem;
        return AlertDialog(
          backgroundColor: VoxColors.paper,
          scrollable: true,
          title: Text(
            l10n.recoverTitle,
            style: voxText(24, weight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.recoverBody, style: voxText(18)),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                enabled: !state.recoveryBusy,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 24,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onChanged: (_) => state.clearRecoveryProblem(),
                onSubmitted: (_) => _send(),
                style: voxText(20, color: VoxColors.ink),
                decoration: InputDecoration(
                  hintText: 'VOX-XXXX-XXXX-XXXX',
                  filled: true,
                  fillColor: VoxColors.card,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  enabledBorder: border,
                  disabledBorder: border,
                  focusedBorder: border.copyWith(
                    borderSide: const BorderSide(
                      color: VoxColors.blue,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
              if (problem != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _problemText(l10n, problem),
                    style: voxText(17, color: VoxColors.dangerText),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              VoxButton(
                label: l10n.recoverButton,
                height: 56,
                fontSize: 19,
                enabled: !state.recoveryBusy,
                onTap: _send,
              ),
              const SizedBox(height: 8),
              VoxButton(
                label: l10n.cancel,
                tone: ButtonTone.outline,
                height: 56,
                fontSize: 19,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}
