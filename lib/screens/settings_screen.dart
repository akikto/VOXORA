import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../crash/crash_reports.dart';
import '../l10n/l10n.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/language_picker.dart';
import '../widgets/layout.dart';
import '../widgets/legal_links.dart';
import '../widgets/notice_line.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';
import 'recovery_dialogs.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return ScreenBody(
      children: [
        PageTitle(l10n.settings),
        NoticeLine(state: state, onDark: false),
        const SizedBox(height: 12),
        _ProfileRow(name: state.name, onTap: state.openSetup),
        SectionTitle(l10n.appLanguage),
        const LanguagePicker(),
        const SizedBox(height: 6),
        Text(
          l10n.appLanguageHint,
          style: voxText(16, color: VoxColors.inkSoft),
        ),
        SectionTitle(l10n.yourGender),
        EvenGrid(
          columns: 3,
          children: [
            for (final gender in const [
              OwnGender.female,
              OwnGender.male,
              OwnGender.unspecified,
            ])
              ChoicePill(
                label: l10n.ownGender(gender),
                selected: state.ownGender == gender,
                onTap: () => state.setOwnGender(gender),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l10n.yourGenderHint, style: voxText(16, color: VoxColors.inkSoft)),
        SectionTitle(l10n.callsToTake),
        _CallChoices(state: state),
        const SizedBox(height: 18),
        LightCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _LinkRow(
                icon: VoxIcon.tune,
                label: l10n.searchChoices,
                onTap: state.openFilter,
              ),
              const _Line(),
              _LinkRow(
                icon: VoxIcon.wallet,
                label: l10n.dailyLimit,
                value: '₹${state.dailyLimitRupees}',
                onTap: () => state.openTab(AppScreen.wallet),
              ),
              const _Line(),
              _LinkRow(
                icon: VoxIcon.flag,
                label: l10n.blockedPeople,
                value: '${state.blocked.length}',
                onTap: state.openBlocked,
              ),
              if (state.backend.isRemote) ...[
                const _Line(),
                _LinkRow(
                  icon: VoxIcon.lock,
                  label: l10n.recoveryCode,
                  onTap: () => showRecoveryCode(context, state),
                ),
              ],
              const _Line(),
              _LinkRow(
                icon: VoxIcon.help,
                label: l10n.help,
                onTap: state.openHelp,
              ),
            ],
          ),
        ),
        if (ref.watch(crashReportsProvider) case final crash?) ...[
          const SizedBox(height: 18),
          LightCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _CrashReportsRow(reports: crash),
          ),
        ],
        const SizedBox(height: 10),
        const LegalLinks(color: VoxColors.blueText),
        if (state.deleteFailed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                l10n.deleteFailed,
                textAlign: TextAlign.center,
                style: voxText(17, color: VoxColors.dangerText),
              ),
            ),
          ),
        VoxTextButton(
          label: l10n.deleteAccount,
          color: VoxColors.dangerText,
          onTap: () => _confirmDelete(context, state),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context, AppState state) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: VoxColors.paper,
        scrollable: true,
        title: Text(
          l10n.deleteTitle,
          style: voxText(24, weight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.deleteBody(formatRupees(state.balancePaise)),
              style: voxText(18),
            ),
            const SizedBox(height: 20),
            VoxButton(
              label: l10n.keepAccount,
              height: 56,
              fontSize: 19,
              onTap: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: 8),
            VoxButton(
              label: l10n.deleteAccount,
              tone: ButtonTone.outlineDanger,
              height: 56,
              fontSize: 19,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed ?? false) state.deleteAccount();
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return VoxPressable(
      onTap: onTap,
      color: VoxColors.card,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          const PersonAvatar(size: 60),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: voxText(22, weight: FontWeight.w700)),
                Text(
                  context.l10n.changeName,
                  style: voxText(
                    17,
                    weight: FontWeight.w600,
                    color: VoxColors.blueText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Which calls may reach the user. Tender and advice calls need a clear yes.
class _CallChoices extends StatelessWidget {
  const _CallChoices({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LightCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          SwitchRow(
            title: l10n.takeCalls,
            hint: l10n.takeCallsHint,
            value: state.online,
            onTap: state.toggleOnline,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
            child: EvenGrid(
              columns: 3,
              children: [
                for (final mood in const [Mood.fun, Mood.adda, Mood.heart])
                  ChoicePill(
                    label: l10n.mood(mood),
                    selected: state.acceptedMoods.contains(mood),
                    onTap: () => state.toggleAcceptedMood(mood),
                  ),
              ],
            ),
          ),
          const _Line(),
          SwitchRow(
            title: l10n.takeSad,
            hint: l10n.takeSadHint,
            value: state.acceptedMoods.contains(Mood.sad),
            onTap: () => state.toggleAcceptedMood(Mood.sad),
          ),
          const _Line(),
          SwitchRow(
            title: l10n.takeLonely,
            hint: l10n.takeLonelyHint,
            value: state.acceptedMoods.contains(Mood.lonely),
            onTap: () => state.toggleAcceptedMood(Mood.lonely),
          ),
          const _Line(),
          SwitchRow(
            title: l10n.takeAdvice,
            hint: l10n.takeAdviceHint,
            value: state.acceptsAdvice,
            onTap: state.toggleAcceptsAdvice,
          ),
          const _Line(),
          SwitchRow(
            title: l10n.takeOffers,
            hint: l10n.takeOffersHint,
            value: state.acceptsOffers,
            onTap: state.toggleAcceptsOffers,
          ),
        ],
      ),
    );
  }
}

/// On by default. The choice is kept by Crashlytics on the phone.
///
/// A long press on the row shows a hidden button that sends one test report,
/// so the owner can check that reports reach the Firebase console.
class _CrashReportsRow extends StatefulWidget {
  const _CrashReportsRow({required this.reports});

  final CrashReports reports;

  @override
  State<_CrashReportsRow> createState() => _CrashReportsRowState();
}

class _CrashReportsRowState extends State<_CrashReportsRow> {
  late bool _on = widget.reports.enabled;
  bool _showTest = false;
  bool _testSent = false;

  Future<void> _sendTest() async {
    await widget.reports.sendTestReport();
    if (mounted) setState(() => _testSent = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onLongPress: () => setState(() => _showTest = true),
          child: SwitchRow(
            title: l10n.crashReports,
            hint: l10n.crashReportsHint,
            value: _on,
            onTap: () {
              setState(() => _on = !_on);
              widget.reports.setEnabled(_on);
            },
          ),
        ),
        if (_showTest)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: _testSent
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Text(
                      l10n.crashTestSent,
                      style: voxText(16, color: VoxColors.inkSoft, line: 22),
                    ),
                  )
                : SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: VoxTextButton(
                        label: l10n.crashTestSend,
                        color: VoxColors.blueText,
                        onTap: _on ? _sendTest : () {},
                      ),
                    ),
                  ),
          ),
        if (_showTest && !_on && !_testSent)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              l10n.crashTestOff,
              style: voxText(15, color: VoxColors.inkSoft, line: 20),
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 18),
    child: ColoredBox(
      color: VoxColors.line,
      child: SizedBox(height: 1, width: double.infinity),
    ),
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
  });

  final VoxIcon icon;
  final String label;
  final VoidCallback onTap;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final shown = value;
    return VoxPressable(
      onTap: onTap,
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Row(
        children: [
          VoxIconView(icon, size: 26, color: VoxColors.blueText),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label, style: voxText(19, weight: FontWeight.w600)),
          ),
          if (shown != null) ...[
            Text(
              shown,
              style: voxText(
                19,
                weight: FontWeight.w600,
                color: VoxColors.blueText,
              ),
            ),
            const SizedBox(width: 8),
          ],
          const VoxIconView(VoxIcon.forward, size: 22, color: VoxColors.ink),
        ],
      ),
    );
  }
}
