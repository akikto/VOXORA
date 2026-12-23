import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/legal_links.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  late final _name = TextEditingController(
    text: ref.read(appStateProvider).name,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final problem = state.setupProblem;
    final hint = problem != null
        ? l10n.problem(problem)
        : state.setupBusy
        ? l10n.setupWorking
        : state.canFinishSetup
        ? l10n.setupReady
        : state.name.trim().isEmpty
        ? l10n.setupNeedName
        : state.nameHasNumber
        ? l10n.setupNoNumber
        : !(state.isAdult && state.acceptedTerms)
        ? l10n.setupNeedChecks
        : l10n.setupNeedAge;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF8C98CF), width: 2),
    );

    return ScreenBody(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        BackBar(onTap: state.goBack),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(
            l10n.setupTitle,
            textAlign: TextAlign.center,
            style: voxText(30, weight: FontWeight.w700, line: 42),
          ),
        ),
        const SizedBox(height: 24),
        const Center(child: PersonAvatar(size: 136, ringWidth: 5)),
        const SizedBox(height: 24),
        Text(l10n.nickname, style: voxText(18, weight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          onChanged: state.setName,
          maxLength: 20,
          textInputAction: TextInputAction.done,
          style: voxText(20, color: VoxColors.ink),
          decoration: InputDecoration(
            filled: true,
            fillColor: VoxColors.card,
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: VoxColors.blue, width: 2.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(l10n.nicknameHint, style: voxText(16, color: VoxColors.inkSoft)),
        const SizedBox(height: 14),
        _CheckRow(
          label: l10n.adultCheck,
          value: state.isAdult,
          onTap: state.toggleAdult,
        ),
        const SizedBox(height: 4),
        _CheckRow(
          label: l10n.termsCheck,
          value: state.acceptedTerms,
          onTap: state.toggleTerms,
        ),
        const LegalLinks(color: VoxColors.blueText),
        // Matching looks at the person's age range, so a real account needs it.
        if (state.needsOwnAge) ...[
          const SizedBox(height: 14),
          Text(l10n.setupAgeTitle, style: voxText(18, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          EvenGrid(
            columns: 3,
            children: [
              for (final age in AgeRange.values)
                if (age != AgeRange.all)
                  ChoicePill(
                    label: l10n.ageRange(age),
                    selected: state.ownAge == age,
                    onTap: () => state.setOwnAge(age),
                  ),
            ],
          ),
          const SizedBox(height: 6),
          Text(l10n.setupAgeHint, style: voxText(16, color: VoxColors.inkSoft)),
        ],
        const Spacer(),
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Text(
            hint,
            textAlign: TextAlign.center,
            style: voxText(
              17,
              color: problem != null ? VoxColors.dangerText : VoxColors.inkSoft,
            ),
          ),
        ),
        const SizedBox(height: 10),
        VoxButton(
          label: l10n.continueLabel,
          enabled: state.canFinishSetup && !state.setupBusy,
          onTap: () {
            FocusScope.of(context).unfocus();
            state.finishSetup(language: ref.read(appLanguageProvider));
          },
        ),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      child: VoxPressable(
        onTap: onTap,
        height: 52,
        radius: 14,
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value ? VoxColors.blue : VoxColors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: VoxColors.blue, width: 2),
              ),
              child: value
                  ? const VoxIconView(
                      VoxIcon.check,
                      size: 22,
                      color: VoxColors.card,
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label, style: voxText(19, weight: FontWeight.w500)),
            ),
          ],
        ),
      ),
    );
  }
}
