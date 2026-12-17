import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  static const _amounts = [50, 100, 200];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final notice = state.walletNotice;
    return ScreenBody(
      children: [
        PageTitle(l10n.wallet),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE9B8),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Text(
                    l10n.walletNotice(notice),
                    style: voxText(18, weight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        _BalanceCard(
          balance: formatRupees(state.balancePaise),
          minutes: state.minutesLeft,
        ),
        const SizedBox(height: 16),
        EvenGrid(
          columns: 3,
          children: [
            for (final amount in _amounts)
              ChoicePill(
                label: '₹$amount',
                selected: state.topUpRupees == amount,
                onTap: () => state.setTopUp(amount),
                height: 56,
                fontSize: 21,
              ),
          ],
        ),
        const SizedBox(height: 10),
        VoxButton(
          label: state.addingMoney
              ? l10n.topUpWorking
              : l10n.addAmount('₹${state.topUpRupees}'),
          height: 62,
          enabled: state.canAddMoney && !state.addingMoney,
          onTap: state.addMoney,
        ),
        const SizedBox(height: 6),
        // Remove this line when the real payment provider is connected.
        Text(
          state.canAddMoney ? l10n.testMoney : l10n.topUpOff,
          textAlign: TextAlign.center,
          style: voxText(16, color: VoxColors.inkSoft),
        ),
        const SizedBox(height: 10),
        VoxPressable(
          onTap: state.cycleDailyLimit,
          height: 60,
          color: VoxColors.card,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Expanded(child: Text(l10n.dailyLimit, style: voxText(19))),
              Text(
                '₹${state.dailyLimitRupees}',
                style: voxText(
                  19,
                  weight: FontWeight.w700,
                  color: VoxColors.blueText,
                ).copyWith(decoration: TextDecoration.underline),
              ),
            ],
          ),
        ),
        SectionTitle(
          l10n.transactions,
          padding: const EdgeInsets.only(top: 18, bottom: 2),
        ),
        if (state.walletEntries.isEmpty)
          Text(l10n.transactionsEmpty, style: voxText(18)),
        for (final entry in state.walletEntries) _EntryRow(entry: entry),
      ],
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.minutes});

  final String balance;
  final int minutes;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: VoxGradients.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.yourMoney,
              style: voxText(18, color: VoxColors.onDark),
            ),
            FitText(
              balance,
              style: voxText(
                48,
                weight: FontWeight.w700,
                color: VoxColors.onDark,
                line: 56,
              ),
            ),
            Text(
              context.l10n.minutesOfTalk('$minutes'),
              style: voxText(18, color: VoxColors.onDark),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final WalletEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFD0D7F0))),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.walletEntry(entry), style: voxText(19, line: 26)),
                  Text(
                    l10n.day(entry.daysAgo),
                    style: voxText(16, color: VoxColors.inkSoft, line: 22),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatSignedRupees(entry.paise),
              style: voxText(19, weight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
