import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';
import 'models.dart';
import 'screens/advice_screen.dart';
import 'screens/blocked_screen.dart';
import 'screens/call_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/filter_screen.dart';
import 'screens/help_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/incoming_screen.dart';
import 'screens/outgoing_screen.dart';
import 'screens/problem_screen.dart';
import 'screens/receipt_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/wallet_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/providers.dart';
import 'theme.dart';
import 'widgets/app_navigator.dart';
import 'widgets/vox_nav_bar.dart';

class VoxoraApp extends ConsumerStatefulWidget {
  const VoxoraApp({super.key, this.runClock = true});

  /// Tests turn the clock off and move time forward by hand.
  final bool runClock;

  @override
  ConsumerState<VoxoraApp> createState() => _VoxoraAppState();
}

class _VoxoraAppState extends ConsumerState<VoxoraApp>
    with WidgetsBindingObserver {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.runClock) {
      _clock = Timer.periodic(
        const Duration(seconds: 1),
        (_) => ref.read(appStateProvider).tick(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" is only a moment, such as a permission question on top.
    switch (state) {
      case AppLifecycleState.resumed:
        ref.read(appStateProvider).setForeground(true);
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        ref.read(appStateProvider).setForeground(false);
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'VOXORA',
      debugShowCheckedModeBanner: false,
      theme: buildVoxTheme(),
      locale: ref.watch(appLanguageProvider).locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      // Large system text is respected up to the point where the big call
      // and choice buttons still fit on a phone.
      builder: (context, child) =>
          MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child!),
      home: const _Shell(),
    );
  }
}

/// Shows the current screen, the bottom bar and the right status bar color.
class _Shell extends ConsumerWidget {
  const _Shell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final screen = state.screen;
    final overlay = screen.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    return PopScope(
      canPop: screen == AppScreen.welcome || screen == AppScreen.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) state.goBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay.copyWith(statusBarColor: const Color(0x00000000)),
        child: ColoredBox(
          color: screen.isDark ? VoxColors.nightDeep : VoxColors.paper,
          child: Center(
            // Keeps the phone layout on tablets and in a browser.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Scaffold(
                backgroundColor: screen.isDark
                    ? VoxColors.night
                    : VoxColors.paper,
                body: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(screen),
                    child: _screenFor(screen),
                  ),
                ),
                bottomNavigationBar: screen.isTab
                    ? VoxNavBar(current: screen, onSelect: state.openTab)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _screenFor(AppScreen screen) => switch (screen) {
    AppScreen.welcome => const WelcomeScreen(),
    AppScreen.setup => const SetupScreen(),
    AppScreen.home => const HomeScreen(),
    AppScreen.filter => const FilterScreen(),
    AppScreen.advice => const AdviceScreen(),
    AppScreen.search => const SearchScreen(),
    AppScreen.outgoing => const OutgoingScreen(),
    AppScreen.incoming => const IncomingScreen(),
    AppScreen.call => const CallScreen(),
    AppScreen.receipt => const ReceiptScreen(),
    AppScreen.problem => const ProblemScreen(),
    AppScreen.history => const HistoryScreen(),
    AppScreen.favourites => const FavouritesScreen(),
    AppScreen.wallet => const WalletScreen(),
    AppScreen.settings => const SettingsScreen(),
    AppScreen.blocked => const BlockedScreen(),
    AppScreen.help => const HelpScreen(),
  };
}
