import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/vox_icon_data.dart';

/// Every search choice in one place. Only the user ever changes these.
class FilterScreen extends ConsumerWidget {
  const FilterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return ScreenBody(
      children: [
        BackBar(onTap: state.goBack),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(
            l10n.filterTitle,
            style: voxText(28, weight: FontWeight.w700, line: 38),
          ),
        ),
        _Heading(l10n.filterMood),
        EvenGrid(
          columns: 3,
          children: [
            for (final mood in Mood.values)
              ChoicePill(
                label: l10n.mood(mood),
                selected: state.mood == mood,
                onTap: () => state.setMood(mood),
              ),
          ],
        ),
        _Heading(l10n.roleQuestion),
        EvenGrid(
          columns: 3,
          children: [
            for (final role in TalkRole.values)
              ChoicePill(
                label: l10n.role(role),
                selected: state.role == role,
                onTap: () => state.setRole(role),
              ),
          ],
        ),
        _Heading(l10n.filterLanguage),
        EvenGrid(
          columns: 3,
          children: [
            for (final language in SpokenLanguage.values)
              ChoicePill(
                label: l10n.spokenLanguage(language),
                selected: state.languages.contains(language),
                onTap: () => state.toggleLanguage(language),
              ),
          ],
        ),
        _Heading(l10n.filterAge),
        EvenGrid(
          columns: 4,
          children: [
            for (final age in AgeRange.values)
              ChoicePill(
                label: l10n.ageRange(age),
                selected: state.age == age,
                onTap: () => state.setAge(age),
              ),
          ],
        ),
        _Heading(l10n.filterWho),
        EvenGrid(
          columns: 3,
          children: [
            for (final partner in PartnerGender.values)
              ChoicePill(
                label: l10n.partner(partner),
                selected: state.partner == partner,
                onTap: () => state.setPartner(partner),
              ),
          ],
        ),
        _Heading(l10n.smartTitle),
        EvenGrid(
          columns: 2,
          children: [
            ChoicePill(
              label: l10n.smartOff,
              selected: !state.smartMatching,
              onTap: () => state.setSmartMatching(false),
            ),
            ChoicePill(
              label: l10n.smartOn,
              selected: state.smartMatching,
              onTap: () => state.setSmartMatching(true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l10n.smartHint,
          style: voxText(16, color: VoxColors.inkSoft, line: 23),
        ),
        if (state.smartMatching) ...[
          const SizedBox(height: 10),
          EvenGrid(
            columns: 2,
            children: [
              for (final step in Expansion.values)
                ChoicePill(
                  label: l10n.expansion(step),
                  selected: state.allowedExpansions.contains(step),
                  onTap: () => state.toggleExpansion(step),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.smartNever,
            style: voxText(16, color: VoxColors.inkSoft, line: 23),
          ),
        ],
        _Heading(l10n.continuousTitle),
        EvenGrid(
          columns: 2,
          children: [
            ChoicePill(
              label: l10n.continuousOn,
              selected: state.continuousSearch,
              onTap: () => state.setContinuousSearch(true),
            ),
            ChoicePill(
              label: l10n.continuousOff,
              selected: !state.continuousSearch,
              onTap: () => state.setContinuousSearch(false),
            ),
          ],
        ),
        const Spacer(),
        const SizedBox(height: 20),
        VoxButton(
          label: l10n.findPeople,
          icon: VoxIcon.search,
          onTap: state.findByMood,
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionTitle(
    text,
    size: 19,
    padding: const EdgeInsets.only(top: 16, bottom: 8),
  );
}
