import 'dart:async';

import 'package:flutter/foundation.dart';

import '../call/call_audio.dart';
import '../call/call_session.dart';
import '../data/account_parser.dart' show newRequestId;
import '../data/backend.dart';
import '../data/calling.dart';
import '../data/demo_server.dart';
import '../data/matching.dart';
import '../models.dart';

/// Holds everything the screens show and moves the app between screens.
///
/// It contains no text for the user. Time only advances through [tick], which
/// the app calls once per second, so the whole flow can be tested quickly.
///
/// The account, choices, favourites, blocks, reports and the wallet come from
/// [backend]. With a real server, finding people, ringing and the start and
/// end of a call come from [Backend.matching]: the app asks for the current
/// state every few seconds ([_poll]) and shows what it is told. The sound of a
/// real call is made by a [CallSession] (P4) when the build has an
/// [audioFactory]. The server alone charges for it (P5): the amount shown
/// during a call is only an estimate, and the receipt waits for the server.
///
/// Without a server the app is an offline preview, and [server] plays the
/// other people.
class AppState extends ChangeNotifier {
  AppState({
    this.server = const DemoServer(),
    Backend? backend,
    this.audioFactory,
  }) : backend = backend ?? const DemoBackend() {
    final preview = this.backend.preview;
    if (preview != null) _apply(preview);
  }

  final DemoServer server;
  final Backend backend;

  /// Makes the sound for one real call. Null in the offline preview and in
  /// builds without voice.
  final CallAudioFactory? audioFactory;

  /// Newest first.
  final List<CallRecord> calls = [];
  final List<WalletEntry> walletEntries = [];

  AppScreen screen = AppScreen.welcome;

  /// Where the back button leads from screens that open on top of others.
  final Map<AppScreen, AppScreen> _returnTo = {};

  /// Set by the server. Sample code can change it with [setAccountStatus].
  AccountStatus accountStatus = AccountStatus.active;

  // Profile
  String name = '';
  bool isAdult = false;
  bool acceptedTerms = false;

  /// The person's own age range. Matching uses it. Asked only when a real
  /// server is used; the offline preview does not need it.
  AgeRange? ownAge;

  /// Optional. Used only so that people can choose whom they talk to.
  OwnGender ownGender = OwnGender.unspecified;

  /// True while a saved sign-in is being looked up at start.
  bool starting = false;

  /// True while the server is making the account.
  bool setupBusy = false;
  BackendProblem? setupProblem;

  /// Set when deleting the account on the server did not work.
  bool deleteFailed = false;

  /// A recovery code just made in Settings. Kept only while it is on screen.
  String? recoveryCode;

  bool recoveryCodeBusy = false;
  bool recoveryCodeFailed = false;

  /// True while a recovery code typed on the welcome screen is being checked.
  bool recoveryBusy = false;

  /// Why the last recovery code did not bring an account back.
  RecoveryProblem? recoveryProblem;

  /// True when a change could not be saved on the server. The change is still
  /// shown on the phone.
  bool syncProblem = false;

  /// The server said no to the change, so it is not sent again by itself.
  bool _saveRefused = false;

  /// Changes that the network could not carry, by what they change. They are
  /// sent again as soon as the server answers a poll.
  final Map<String, Future<void> Function()> _unsaved = {};

  /// The newest change of each kind. An older one that fails late is not sent
  /// again over it.
  final Map<String, Object> _newestSave = {};

  /// There is a saved sign-in, but it could not be looked up yet.
  bool _accountUnknown = false;
  bool _findingAccount = false;

  // Search choices
  Mood mood = Mood.heart;
  TalkRole role = TalkRole.talk;
  Set<SpokenLanguage> languages = {SpokenLanguage.bangla};
  AgeRange age = AgeRange.all;
  PartnerGender partner = PartnerGender.any;
  AdviceSide adviceSide = AdviceSide.take;
  AdviceTopic adviceTopic = AdviceTopic.social;

  // Smart Matching widens only what the user allowed. Continuous Search keeps
  // looking until the user stops it or the money runs out.
  bool smartMatching = false;
  Set<Expansion> allowedExpansions = {Expansion.age, Expansion.language};
  bool continuousSearch = true;

  // Which calls the user takes. Sad, lonely and advice calls start turned off.
  bool online = false;
  Set<Mood> acceptedMoods = {Mood.fun, Mood.adda, Mood.heart};
  bool acceptsAdvice = false;

  /// Whether people who offer advice may call.
  bool acceptsOffers = false;
  bool _sampleCallShown = false;
  int _onlineSeconds = 0;

  // Current search or call
  CallSubject subject = const CallSubject.mood(Mood.heart);
  Peer? peer;
  IncomingCall? incoming;

  /// True once a search has found nobody. The search still goes on.
  bool nobodyFound = false;

  /// What is being widened right now, with the user's permission.
  Set<Expansion> activeExpansions = {};

  /// True when a search that is not continuous has given up.
  bool searchStopped = false;
  int _stepSeconds = 0;
  bool inCall = false;
  int callSeconds = 0;
  bool muted = false;
  /// Where the sound of the call goes, and where it could go.
  SoundOutput soundOutput = SoundOutput.phone;
  Set<SoundOutput> soundOutputs = {SoundOutput.phone, SoundOutput.speaker};
  bool get speakerOn => soundOutput == SoundOutput.speaker;
  CallRating? rating;

  // Voice (P4)
  CallSession? _session;

  /// The running call has the microphone.
  bool microphoneOpen = false;

  /// What this phone hears of the other one, while a real call has sound.
  MediaState mediaState = MediaState.connecting;
  VoiceProblem? voiceProblem;

  /// The server says both phones have sound.
  bool _serverConnected = false;

  // Report
  ReportReason? reportReason;
  bool reported = false;

  // Wallet
  int balancePaise = 0;
  int spentTodayPaise = 0;
  int dailyLimitRupees = 50;
  int topUpRupees = 100;
  WalletNotice? walletNotice;

  /// What a new call costs. The server says when it changes.
  TalkRate rate = TalkRate.standard;

  /// Whether the server lets people add test credit.
  bool testCreditOn = false;

  /// True while test credit is being added on the server.
  bool addingMoney = false;

  /// The amount and id of a top up whose answer never arrived. Trying the same
  /// amount again uses the same id, so it cannot be added twice.
  (int, String)? _unansweredCredit;

  /// What the running call costs. Null when a real call is free.
  TalkRate? _callRate;

  /// The call second at which this person's own money is used up.
  int? _moneyEndsAt;

  /// The call whose final charge the server has not sent yet.
  String? _unsettledId;

  // People
  final Map<String, Peer> favourites = {};
  final Map<String, Peer> blocked = {};

  /// Favourites who have added the user back.
  final Set<String> _mutualIds = {};

  // Real server: matching
  MatchingApi? get _matching => backend.matching;

  /// Something the Home or Favourites screen should say. Gone as soon as the
  /// person moves on.
  MatchNotice? notice;

  /// Asks the phone for its push address, and for permission to show calls.
  /// Null when push is not set up in this build.
  Future<String?> Function()? pushToken;

  bool _hasAccount = false;
  bool _foreground = true;
  int _seconds = 0;
  int _lastPoll = 0;
  int _lastReload = 0;
  int _reloadsSent = 0;
  int _reloadsWaiting = 0;

  /// Number of the newest reload on the screen. An older one that arrives
  /// later is thrown away.
  int _reloadShown = 0;
  int _lastStates = 0;
  bool _polling = false;
  bool _pollAgain = false;
  int _missedPolls = 0;
  BackendException? _lastFailure;

  /// Goes up with every tap that matters to the server. A reply that was on
  /// its way before the tap is out of date and is thrown away.
  int _epoch = 0;
  int _savesSent = 0;

  /// Taps are sent one after the other, so "stop" can never overtake "start".
  Future<void> _queue = Future<void>.value();
  int _queued = 0;

  String? _callId;
  String? _endedCallId;
  int _hungUpAt = 0;
  String? _declinedId;
  bool _answering = false;
  bool _pushAsked = false;
  int _ringSeconds = 0;
  Map<String, PeerState> _peerStates = const {};

  /// Called when the server's saved app language should be shown.
  void Function(AppLanguage language)? onLanguageRestored;

  /// Replaces what the screens show with what the server (or the offline
  /// preview) says. Search choices that the person has not saved stay as they are.
  void _apply(AccountSnapshot snapshot) {
    if (snapshot.name.isNotEmpty) name = snapshot.name;
    ownAge = snapshot.age ?? ownAge;
    final saved = snapshot.preferences;
    if (saved != null) {
      languages = {...saved.languages};
      role = saved.role;
      acceptedMoods = {...saved.acceptedMoods};
      acceptsAdvice = saved.adviceGives.isNotEmpty;
      if (saved.adviceGives.isNotEmpty) adviceTopic = saved.adviceGives.first;
      acceptsOffers = saved.adviceTakes.isNotEmpty;
      ownGender = saved.gender;
    }
    final language = snapshot.language;
    if (language != null) onLanguageRestored?.call(language);
    _applyRecords(snapshot);
  }

  /// The part that changes without the person touching anything: money, calls,
  /// people and the account's status.
  void _applyRecords(AccountSnapshot snapshot) {
    accountStatus = snapshot.status;
    balancePaise = snapshot.balancePaise;
    spentTodayPaise = snapshot.spentTodayPaise;
    rate = snapshot.rate ?? rate;
    testCreditOn = snapshot.testCredit;
    final latest = calls.firstOrNull;
    calls
      ..clear()
      ..addAll(snapshot.calls);
    if (_unsettledId != null) {
      if (calls.any((c) => c.id == _unsettledId)) {
        _unsettledId = null;
      } else if (latest != null && latest.id == _unsettledId) {
        // The server has not closed this call yet. Keep it on the receipt.
        calls.insert(0, latest);
      }
    }
    walletEntries
      ..clear()
      ..addAll(snapshot.walletEntries);
    // The server does not know about these yet, so its answer is the old one.
    if (_unsaved.isNotEmpty) return;
    dailyLimitRupees = snapshot.dailyLimitPaise ~/ 100;
    favourites.clear();
    _mutualIds.clear();
    for (final entry in snapshot.favourites) {
      favourites[entry.peer.id] = entry.peer;
      if (entry.mutual) _mutualIds.add(entry.peer.id);
    }
    blocked
      ..clear()
      ..addEntries(snapshot.blocked.map((p) => MapEntry(p.id, p)));
  }

  /// Looks for a saved sign-in. Called once when the app opens.
  Future<void> start() async {
    if (!backend.isRemote) return;
    _signInLost ??= backend.signInLost.listen((_) => _accountMoved());
    starting = true;
    notifyListeners();
    await _findAccount();
  }

  Future<void> _findAccount() async {
    if (_findingAccount) return;
    _findingAccount = true;
    _accountUnknown = false;
    MatchNotice? why;
    try {
      final snapshot = await backend.restore();
      if (snapshot != null && !_hasAccount && !setupBusy) {
        _apply(snapshot);
        isAdult = true;
        acceptedTerms = true;
        starting = false;
        _hasAccount = true;
        _go(AppScreen.home);
        unawaited(_poll());
        return;
      }
    } on BackendException catch (e) {
      // There is an account. The saved sign-in is kept, and tried again soon.
      _accountUnknown = true;
      why = e.problem == BackendProblem.offline
          ? MatchNotice.noConnection
          : MatchNotice.serverTrouble;
    } finally {
      _findingAccount = false;
    }
    starting = false;
    if (screen == AppScreen.welcome) notice = why;
    notifyListeners();
  }

  /// Sends a change to the server in the background. The screen has already
  /// changed. [what] names the thing that changes: only its newest change
  /// counts. A failure is remembered in [syncProblem].
  void _sync(String what, Future<void> Function() send) {
    if (!backend.isRemote) return;
    _savesSent++;
    _unsaved.remove(what);
    unawaited(_save(what, send));
  }

  Future<void> _save(String what, Future<void> Function() send) async {
    final turn = Object();
    _newestSave[what] = turn;
    try {
      await send();
    } catch (e) {
      if (!identical(_newestSave[what], turn)) return;
      // What the server refused once it would refuse again.
      _saveRefused =
          e is! BackendException || e.problem != BackendProblem.offline;
      if (!_saveRefused) _unsaved[what] = send;
      syncProblem = true;
      notifyListeners();
      return;
    }
    if (syncProblem && _unsaved.isEmpty) {
      syncProblem = false;
      notifyListeners();
    }
  }

  /// The server answers again: send what could not be sent before.
  void _saveAgain() {
    if (_unsaved.isEmpty) return;
    final waiting = {..._unsaved};
    _unsaved.clear();
    _savesSent++;
    for (final MapEntry(key: what, value: send) in waiting.entries) {
      unawaited(_save(what, send));
    }
  }

  /// What to say about a change that was not saved. Null when all is saved.
  MatchNotice? get saveNotice => !syncProblem
      ? null
      : _saveRefused
      ? MatchNotice.notSaved
      : MatchNotice.savedLater;

  void _syncPreferences() => _sync(
    'preferences',
    () => backend.savePreferences(
      ServerPreferences(
        languages: languages,
        role: role,
        acceptedMoods: acceptedMoods,
        adviceGives: acceptsAdvice ? {adviceTopic} : const {},
        adviceTakes: acceptsOffers ? AdviceTopic.values.toSet() : const {},
        gender: ownGender,
      ),
    ),
  );

  /// Saves the app language on the server. The language itself is kept by the
  /// language provider.
  void saveAppLanguage(AppLanguage language) =>
      _sync('language', () => backend.saveAppLanguage(language));

  // ---------------------------------------------------------------- Derived

  /// False while the account is restricted, suspended or closed.
  bool get callsAllowed => accountStatus == AccountStatus.active;

  /// A long call gets a gentle suggestion to rest (master document, 4A).
  static const breakReminderSeconds = 30 * 60;

  bool get breakReminderDue => inCall && callSeconds >= breakReminderSeconds;

  bool get needsOwnAge => backend.isRemote;

  static final _digit = RegExp('[0-9০-৯०-९]');

  /// The name looks like a phone number. Nobody's number is ever shown in this
  /// app, so the server refuses such a name too.
  bool get nameHasNumber => _digit.allMatches(name).length > 5;

  bool get canFinishSetup =>
      isAdult &&
      acceptedTerms &&
      name.trim().isNotEmpty &&
      !nameHasNumber &&
      (!needsOwnAge || ownAge != null);

  /// Shown while talking. For a real call it is an estimate; only the server
  /// decides the charge. Nothing is charged without sound.
  int get callChargePaise {
    if (!backend.isRemote) return server.chargePaise(callSeconds);
    return callIsCharged ? _callRate!.chargeFor(callSeconds) : 0;
  }

  /// True when the running call takes test money from a real wallet.
  bool get callIsCharged => _session != null && _callRate != null;

  /// The server's voice functions, when this build has them.
  CallLineApi? get _line {
    // Object, because the two interfaces are not related to each other.
    final Object? api = _matching;
    return api is CallLineApi ? api : null;
  }

  /// True when a real call carries sound.
  bool get hasVoice => audioFactory != null && _line != null;

  /// False while a real call is still silent.
  bool get voiceReady => !backend.isRemote || hasVoice;

  /// The phone should ring: a call is coming in and the app is on the screen.
  /// While the app is hidden the notification rings instead.
  bool get isRinging => screen == AppScreen.incoming && _foreground;

  /// What the call screen says about the sound.
  VoiceNotice get voiceNotice {
    if (_session == null) return VoiceNotice.none;
    if (voiceProblem == VoiceProblem.microphone) return VoiceNotice.microphone;
    return switch (mediaState) {
      MediaState.connecting => VoiceNotice.connecting,
      MediaState.reconnecting => VoiceNotice.reconnecting,
      MediaState.failed => VoiceNotice.failed,
      MediaState.connected =>
        _serverConnected ? VoiceNotice.none : VoiceNotice.connecting,
    };
  }

  /// Several polls in a row did not get through.
  bool get connectionLost => _missedPolls >= 2;

  /// The last poll did get an answer, and the answer was no. The cause is then
  /// on the server, not in the person's internet.
  bool get serverRefusing =>
      connectionLost && _lastFailure?.problem == BackendProblem.rejected;

  /// What the last failed poll said, for the person who taps the notice.
  String? get connectionDetail {
    final failure = _lastFailure;
    if (!connectionLost || failure == null) return null;
    final text = failure.detail;
    if (text == null || text.isEmpty) return failure.problem.name;
    final short = text.length > 200 ? '${text.substring(0, 200)}…' : text;
    return '${failure.problem.name}: $short';
  }

  /// Money that may still be spent today.
  int get spendablePaise {
    final leftToday = dailyLimitRupees * 100 - spentTodayPaise;
    final spendable = leftToday < balancePaise ? leftToday : balancePaise;
    return spendable < 0 ? 0 : spendable;
  }

  int get minutesLeft => rate.secondsFor(balancePaise) ~/ 60;

  /// How long a call could last now, with today's limit counted as well.
  int get spendableMinutes => rate.secondsFor(spendablePaise) ~/ 60;

  CallWarning get callWarning {
    if (!inCall) return CallWarning.none;
    final int left;
    if (backend.isRemote) {
      final end = _moneyEndsAt;
      if (!callIsCharged || end == null) return CallWarning.none;
      left = end - callSeconds;
    } else {
      left = server.secondsFor(spendablePaise) - callSeconds;
    }
    if (left <= 30) return CallWarning.thirtySeconds;
    if (left <= 120) return CallWarning.twoMinutes;
    return CallWarning.none;
  }

  int get secondsToAnswer {
    if (backend.isRemote) return _ringSeconds;
    final left = DemoServer.answerSeconds - _stepSeconds;
    return left < 0 ? 0 : left;
  }

  bool isFavourite(Peer person) => favourites.containsKey(person.id);

  bool isBlocked(Peer person) => blocked.containsKey(person.id);

  List<Peer> get mutualFavourites =>
      favourites.values.where((p) => _mutualIds.contains(p.id)).toList();

  List<Peer> get waitingFavourites =>
      favourites.values.where((p) => !_mutualIds.contains(p.id)).toList();

  PeerState stateOf(Peer person) => backend.isRemote
      ? _peerStates[person.id] ?? PeerState.offline
      : PeerState.free;

  /// Only pretend money exists (decision D9). With a real server it is test
  /// credit, which staff can turn off.
  bool get canAddMoney => !backend.isRemote || (testCreditOn && callsAllowed);

  // ------------------------------------------------------------- Navigation

  void _go(AppScreen next) {
    screen = next;
    _stepSeconds = 0;
    if (next != AppScreen.wallet) walletNotice = null;
    notice = null;
    notifyListeners();
  }

  void _goWithNotice(AppScreen next, MatchNotice why) {
    _go(next);
    notice = why;
    notifyListeners();
  }

  void _open(AppScreen next) {
    _returnTo[next] = screen;
    _go(next);
  }

  void openTab(AppScreen tab) {
    assert(tab.isTab);
    _go(tab);
    if (tab == AppScreen.favourites) unawaited(_loadPeerStates());
    if (tab != AppScreen.home && _seconds - _lastReload >= 10) {
      unawaited(_reload());
    }
  }

  void openSetup() {
    if (starting) return;
    _open(AppScreen.setup);
  }

  void openFilter() => _open(AppScreen.filter);

  void openAdvice() => _go(AppScreen.advice);

  void openHelp() => _open(AppScreen.help);

  void openBlocked() => _open(AppScreen.blocked);

  void openProblem() {
    if (peer != null) _open(AppScreen.problem);
  }

  /// Handles the back button. Returns false when the app should close.
  bool goBack() {
    switch (screen) {
      case AppScreen.welcome:
      case AppScreen.home:
        return false;
      case AppScreen.setup:
      case AppScreen.filter:
      case AppScreen.help:
      case AppScreen.problem:
      case AppScreen.blocked:
        _go(_returnTo[screen] ?? AppScreen.home);
      case AppScreen.search:
      case AppScreen.outgoing:
        cancelSearch();
      case AppScreen.incoming:
        decline();
      case AppScreen.call:
        // A call ends only through its own buttons.
        break;
      case AppScreen.receipt:
        _go(AppScreen.home);
        unawaited(_reload());
      case AppScreen.advice:
      case AppScreen.history:
      case AppScreen.favourites:
      case AppScreen.wallet:
      case AppScreen.settings:
        _go(AppScreen.home);
    }
    return true;
  }

  // ---------------------------------------------------------------- Profile

  void setName(String value) {
    name = value;
    notifyListeners();
  }

  void toggleAdult() {
    isAdult = !isAdult;
    notifyListeners();
  }

  void toggleTerms() {
    acceptedTerms = !acceptedTerms;
    notifyListeners();
  }

  void setOwnAge(AgeRange value) {
    if (value == AgeRange.all) return;
    ownAge = value;
    notifyListeners();
  }

  /// Moves on to Home. With a real server the account is made first and the
  /// screen stays on setup until the server has said yes.
  void finishSetup({AppLanguage language = AppLanguage.bangla}) {
    if (!canFinishSetup || setupBusy) return;
    name = name.trim();
    if (!backend.isRemote) {
      _go(AppScreen.home);
      return;
    }
    if (_hasAccount) {
      final (newName, newAge) = (name, ownAge);
      _sync(
        'profile',
        () => backend.updateProfile(name: newName, age: newAge),
      );
      goBack();
      return;
    }
    unawaited(_createAccount(language));
  }

  Future<void> _createAccount(AppLanguage language) async {
    setupBusy = true;
    setupProblem = null;
    notifyListeners();
    try {
      final snapshot = await backend.createAccount(
        SetupRequest(name: name, age: ownAge!, language: language),
      );
      _apply(snapshot);
      setupBusy = false;
      _hasAccount = true;
      _go(AppScreen.home);
      unawaited(_poll());
    } on BackendException catch (e) {
      setupBusy = false;
      setupProblem = e.problem;
      notifyListeners();
    }
  }

  /// Forgets the person completely and starts over. With a real server the
  /// account is closed there first, and nothing changes on the phone if that
  /// does not work (for example during a call).
  void deleteAccount() {
    if (!backend.isRemote) {
      _forgetEverything();
      return;
    }
    unawaited(_deleteOnServer());
  }

  Future<void> _deleteOnServer() async {
    deleteFailed = false;
    try {
      await backend.deleteAccount();
    } on BackendException {
      deleteFailed = true;
      notifyListeners();
      return;
    }
    _forgetEverything();
  }

  StreamSubscription<void>? _signInLost;

  /// The server ended this phone's sign-in: the account now lives on another
  /// phone. Nothing is closed on the server; this phone just forgets it.
  void _accountMoved() {
    if (!_hasAccount) return;
    _forgetEverything();
    notice = MatchNotice.accountMoved;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_signInLost?.cancel());
    super.dispose();
  }

  /// Makes a new recovery code; the previous one stops working.
  Future<void> makeRecoveryCode() async {
    if (!backend.isRemote || !_hasAccount || recoveryCodeBusy) return;
    recoveryCodeBusy = true;
    recoveryCodeFailed = false;
    recoveryCode = null;
    notifyListeners();
    try {
      recoveryCode = await backend.makeRecoveryCode();
    } on BackendException {
      recoveryCodeFailed = true;
    }
    recoveryCodeBusy = false;
    notifyListeners();
  }

  /// Called when the code leaves the screen, so it is not kept in memory.
  void forgetRecoveryCode() {
    recoveryCode = null;
    recoveryCodeFailed = false;
  }

  /// Brings an account back on this phone with its recovery code. True when it
  /// worked; the home screen is then showing.
  Future<bool> recoverAccount(String code) async {
    if (!backend.isRemote || recoveryBusy || _hasAccount || setupBusy) {
      return false;
    }
    if (!looksLikeRecoveryCode(code)) {
      recoveryProblem = RecoveryProblem.wrongCode;
      notifyListeners();
      return false;
    }
    recoveryBusy = true;
    recoveryProblem = null;
    notifyListeners();
    try {
      final snapshot = await backend.recoverAccount(code.trim());
      _apply(snapshot);
      isAdult = true;
      acceptedTerms = true;
      recoveryBusy = false;
      _hasAccount = true;
      _go(AppScreen.home);
      unawaited(_poll());
      return true;
    } on RecoveryException catch (e) {
      recoveryBusy = false;
      recoveryProblem = e.problem;
      notifyListeners();
      return false;
    }
  }

  void clearRecoveryProblem() {
    if (recoveryProblem == null) return;
    recoveryProblem = null;
    notifyListeners();
  }

  void _forgetEverything() {
    deleteFailed = false;
    recoveryCode = null;
    recoveryProblem = null;
    syncProblem = false;
    _unsaved.clear();
    _newestSave.clear();
    setupProblem = null;
    _hasAccount = false;
    _pushAsked = false;
    _epoch++;
    _savesSent++;
    _missedPolls = 0;
    _peerStates = const {};
    _stopVoice();
    _callId = null;
    _unsettledId = null;
    _unansweredCredit = null;
    _callRate = null;
    _moneyEndsAt = null;
    testCreditOn = false;
    ownGender = OwnGender.unspecified;
    acceptsOffers = false;
    ownAge = null;
    _mutualIds.clear();
    calls.clear();
    walletEntries.clear();
    favourites.clear();
    blocked.clear();
    _returnTo.clear();
    name = '';
    isAdult = false;
    acceptedTerms = false;
    mood = Mood.heart;
    role = TalkRole.talk;
    languages = {SpokenLanguage.bangla};
    age = AgeRange.all;
    partner = PartnerGender.any;
    adviceSide = AdviceSide.take;
    adviceTopic = AdviceTopic.social;
    smartMatching = false;
    allowedExpansions = {Expansion.age, Expansion.language};
    continuousSearch = true;
    activeExpansions = {};
    searchStopped = false;
    online = false;
    acceptedMoods = {Mood.fun, Mood.adda, Mood.heart};
    acceptsAdvice = false;
    peer = null;
    incoming = null;
    inCall = false;
    balancePaise = 0;
    spentTodayPaise = 0;
    dailyLimitRupees = 50;
    _go(AppScreen.welcome);
  }

  // ---------------------------------------------------------------- Choices

  void setMood(Mood value) {
    mood = value;
    notifyListeners();
  }

  void setRole(TalkRole value) {
    role = value;
    notifyListeners();
    _syncPreferences();
  }

  /// Adds or removes a language. At least one always stays selected.
  void toggleLanguage(SpokenLanguage value) {
    final next = {...languages};
    if (!next.remove(value)) next.add(value);
    if (next.isEmpty) return;
    languages = next;
    notifyListeners();
    _syncPreferences();
  }

  void setOwnGender(OwnGender value) {
    ownGender = value;
    notifyListeners();
    _syncPreferences();
  }

  void toggleAcceptsOffers() {
    acceptsOffers = !acceptsOffers;
    notifyListeners();
    _syncPreferences();
  }

  void setAge(AgeRange value) {
    age = value;
    notifyListeners();
  }

  void setPartner(PartnerGender value) {
    partner = value;
    notifyListeners();
  }

  void setAdviceSide(AdviceSide value) {
    adviceSide = value;
    notifyListeners();
  }

  void setAdviceTopic(AdviceTopic value) {
    adviceTopic = value;
    notifyListeners();
    if (acceptsAdvice) _syncPreferences();
  }

  void setSmartMatching(bool value) {
    smartMatching = value;
    notifyListeners();
  }

  /// Allows or forbids widening one thing when nobody fits.
  void toggleExpansion(Expansion value) {
    final next = {...allowedExpansions};
    if (!next.remove(value)) next.add(value);
    allowedExpansions = next;
    notifyListeners();
  }

  void setContinuousSearch(bool value) {
    continuousSearch = value;
    notifyListeners();
  }

  // --------------------------------------------------------------- Consent

  void toggleOnline() {
    if (!online && !callsAllowed) return;
    _setOnline(!online);
    notifyListeners();
    _sendOnline();
  }

  /// Tells the server, and puts the switch back when that did not work.
  void _sendOnline() {
    if (_matching == null) return;
    final wanted = online;
    unawaited(
      _act((api) async {
        try {
          await api.setOnline(wanted);
        } on BackendException catch (e) {
          online = !wanted;
          _noticeFor(e);
          return;
        }
        if (wanted) unawaited(_registerPush());
      }),
    );
  }

  Future<void> _registerPush() async {
    _pushAsked = true;
    final token = await pushToken?.call();
    if (token == null || !_hasAccount) return;
    try {
      await _matching?.registerPush(token);
    } on BackendException {
      // Calls still arrive while the app is open. Tried again next time.
    }
  }

  /// Turns calls for one mood on or off.
  void toggleAcceptedMood(Mood value) {
    assert(value != Mood.any);
    final next = {...acceptedMoods};
    if (!next.remove(value)) next.add(value);
    acceptedMoods = next;
    _setOnline(online);
    notifyListeners();
    _syncPreferences();
  }

  void toggleAcceptsAdvice() {
    acceptsAdvice = !acceptsAdvice;
    _setOnline(online);
    notifyListeners();
    _syncPreferences();
  }

  /// Agrees to advice calls on the chosen topic and goes online.
  void waitForAdviceCalls() {
    if (!callsAllowed) return;
    acceptsAdvice = true;
    _setOnline(true);
    _go(AppScreen.home);
    _syncPreferences();
    _sendOnline();
  }

  void _setOnline(bool value) {
    online = value;
    _sampleCallShown = false;
    _onlineSeconds = 0;
  }

  // ------------------------------------------------------------------ Calls

  void findByMood() => _startSearch(CallSubject.mood(mood));

  void findByAdvice() => _startSearch(CallSubject.advice(adviceTopic));

  void _startSearch(CallSubject about) {
    if (!callsAllowed || !_canAffordCall()) return;
    subject = about;
    peer = null;
    nobodyFound = false;
    activeExpansions = {};
    searchStopped = false;
    _go(AppScreen.search);
    if (_matching == null) return;
    final request = _requestWith(const {});
    unawaited(
      _act((api) async {
        try {
          await api.startSearch(request);
        } on BackendException catch (e) {
          await _couldNotStart(e, AppScreen.home);
        }
      }),
    );
  }

  /// The server refused a search or a call. It knows best, so look again at
  /// the account: it may be paused, or out of money.
  Future<void> _couldNotStart(BackendException e, AppScreen back) async {
    if (e.problem == BackendProblem.offline) {
      _goWithNotice(back, MatchNotice.noConnection);
      return;
    }
    await _reload();
    if (screen != AppScreen.search && screen != AppScreen.outgoing) return;
    _go(back);
    if (callsAllowed) _canAffordCall();
  }

  /// Runs only when the user asks for it after nobody was found.
  void searchAddaInstead() {
    mood = Mood.adda;
    _startSearch(const CallSubject.mood(Mood.adda));
  }

  /// After a search that was not continuous has stopped.
  void searchAgain() => _startSearch(subject);

  void callFavourite(Peer person) {
    if (!callsAllowed || isBlocked(person) || !_canAffordCall()) return;
    subject = const CallSubject.mood(Mood.adda);
    _ring(person);
    if (_matching == null) return;
    unawaited(
      _act((api) async {
        try {
          if (await api.callFavourite(person)) return;
        } on BackendException catch (e) {
          await _couldNotStart(e, AppScreen.favourites);
          return;
        }
        if (screen == AppScreen.outgoing) {
          _goWithNotice(AppScreen.favourites, MatchNotice.favouriteNotFree);
        }
      }),
    );
  }

  void _ring(Peer person) {
    peer = person;
    _go(AppScreen.outgoing);
  }

  void cancelSearch() {
    peer = null;
    _go(AppScreen.home);
    if (_matching == null) return;
    unawaited(
      _act((api) async {
        try {
          await api.cancelSearch();
        } on BackendException catch (e) {
          // The search may still be running there. The next poll shows it
          // again; without a connection the server ends it by itself.
          _noticeFor(e);
        }
      }),
    );
  }

  void accept() {
    final ring = incoming;
    if (ring == null || !callsAllowed || !_canAffordCall()) return;
    final id = ring.requestId;
    if (_matching == null || id == null) {
      _startCall();
      return;
    }
    if (_answering) return;
    _answering = true;
    unawaited(
      _act((api) async {
        try {
          // When this works, the poll that follows opens the call screen.
          if (await api.respond(id, accept: true)) return;
          _ringIsOver(MatchNotice.callGone);
        } on BackendException catch (e) {
          if (e.problem != BackendProblem.offline) {
            _ringIsOver(MatchNotice.callGone);
          } else {
            _noticeFor(e);
          }
        } finally {
          _answering = false;
        }
      }),
    );
  }

  void decline() {
    final id = incoming?.requestId;
    incoming = null;
    peer = null;
    _go(AppScreen.home);
    if (_matching == null || id == null) return;
    _declinedId = id;
    unawaited(
      _act((api) async {
        try {
          await api.respond(id, accept: false);
        } on BackendException {
          // The ring runs out by itself after a few seconds.
        }
      }),
    );
  }

  void _ringIsOver(MatchNotice why) {
    if (screen != AppScreen.incoming) return;
    incoming = null;
    peer = null;
    _goWithNotice(AppScreen.home, why);
  }

  bool _canAffordCall() {
    if (spendablePaise >= DemoServer.minimumPaise) return true;
    _go(AppScreen.wallet);
    walletNotice = balancePaise < DemoServer.minimumPaise
        ? WalletNotice.needMoney
        : WalletNotice.limitReached;
    notifyListeners();
    return false;
  }

  void _startCall() {
    inCall = true;
    callSeconds = 0;
    muted = false;
    soundOutput = SoundOutput.phone;
    soundOutputs = {SoundOutput.phone, SoundOutput.speaker};
    rating = null;
    reportReason = null;
    reported = false;
    _go(AppScreen.call);
  }

  void endCall() {
    final id = _callId;
    _closeCall();
    if (_matching == null || id == null || _endedCallId == id) return;
    _endedCallId = id;
    _sendHangUp(id);
  }

  void _sendHangUp(String id) {
    _hungUpAt = _seconds;
    unawaited(
      _act((api) async {
        try {
          await api.endCall(id);
          // The server has settled the call by now: fetch the real charge.
          unawaited(_reload());
        } on BackendException {
          // Sent again when a later poll still shows this call.
        }
      }),
    );
  }

  /// Ends the call on this phone and shows the receipt. Someone who is busy
  /// with a report or the help page is left there and sees the receipt next.
  ///
  /// With a real server nothing is taken from the balance here. The receipt
  /// shows no amount until the server has sent it.
  void _closeCall({bool moneyEnded = false}) {
    final person = peer;
    if (!inCall || person == null) return;
    final charge = callChargePaise;
    final id = _callId;
    inCall = false;
    _stopVoice();
    _callId = null;
    incoming = null;
    if (backend.isRemote) {
      _unsettledId = id;
    } else {
      balancePaise -= charge;
      spentTodayPaise += charge;
    }
    calls.insert(
      0,
      CallRecord(
        peer: person,
        subject: subject,
        daysAgo: 0,
        seconds: callSeconds,
        chargePaise: charge,
        id: id,
        settled: !backend.isRemote,
        moneyEnded: moneyEnded,
      ),
    );
    if (charge > 0 && !backend.isRemote) {
      walletEntries.insert(
        0,
        WalletEntry(peer: person, daysAgo: 0, paise: -charge),
      );
    }
    _go(AppScreen.receipt);
  }

  void toggleMute() {
    muted = !muted;
    _session?.setMuted(muted);
    notifyListeners();
  }

  /// The next place for the sound: Bluetooth, headphones, the ear, the
  /// loudspeaker, then round again. Without Bluetooth or headphones this is
  /// the ear and the loudspeaker in turn.
  void toggleSpeaker() {
    final places = [
      for (final place in SoundOutput.values)
        if (soundOutputs.contains(place)) place,
    ];
    final at = places.indexOf(soundOutput);
    soundOutput = places[(at + 1) % places.length];
    final session = _session;
    if (session != null) {
      unawaited(session.setOutput(soundOutput));
      // Earbuds may have come or gone since the last look.
      unawaited(_lookForOutputs(session));
    }
    notifyListeners();
  }

  /// Finds out where the sound can go. At the start of a call the phone itself
  /// prefers Bluetooth, then headphones, then the ear.
  Future<void> _lookForOutputs(CallSession session, {bool first = false}) async {
    final found = await session.outputs();
    if (!identical(_session, session)) return;
    soundOutputs = found;
    if (first) {
      soundOutput = found.contains(SoundOutput.bluetooth)
          ? SoundOutput.bluetooth
          : found.contains(SoundOutput.headset)
          ? SoundOutput.headset
          : SoundOutput.phone;
    } else if (!found.contains(soundOutput)) {
      // The earbuds went away, and Android moved the sound to the ear.
      soundOutput = SoundOutput.phone;
    }
    notifyListeners();
  }

  void setRating(CallRating value) {
    rating = value;
    notifyListeners();
  }

  /// Sample only. In production the server decides this. A pause turns the
  /// user offline and drops any search or ring that has not connected yet.
  /// A call that is already running is ended by the server, not here.
  void setAccountStatus(AccountStatus value) {
    accountStatus = value;
    if (!callsAllowed) {
      _setOnline(false);
      if (screen == AppScreen.search ||
          screen == AppScreen.outgoing ||
          screen == AppScreen.incoming) {
        incoming = null;
        peer = null;
        _go(AppScreen.home);
        return;
      }
    }
    notifyListeners();
  }

  // ----------------------------------------------------------------- People

  void toggleFavourite(Peer person) {
    final wasFavourite = favourites.remove(person.id) != null;
    if (wasFavourite) {
      _mutualIds.remove(person.id);
      _sync(
        'favourite ${person.id}',
        () => backend.setFavourite(person, on: false),
      );
    } else if (!isBlocked(person)) {
      favourites[person.id] = person;
      _sync(
        'favourite ${person.id}',
        () => backend.setFavourite(person, on: true),
      );
    }
    notifyListeners();
  }

  void toggleBlock(Peer person) {
    if (blocked.remove(person.id) == null) {
      _block(person);
      // Nobody stays on the line with a person they have just blocked.
      if (inCall && peer?.id == person.id) endCall();
    } else {
      _sync(
        'block ${person.id}',
        () => backend.setBlocked(person, blocked: false),
      );
    }
    notifyListeners();
  }

  void _block(Peer person) {
    blocked[person.id] = person;
    favourites.remove(person.id);
    _mutualIds.remove(person.id);
    _sync(
      'block ${person.id}',
      () => backend.setBlocked(person, blocked: true),
    );
  }

  void setReportReason(ReportReason value) {
    if (reported) return;
    reportReason = value;
    notifyListeners();
  }

  void sendReport() {
    final reason = reportReason;
    final person = peer;
    if (reason == null) return;
    reported = true;
    final callId = _callId ?? _endedCallId;
    if (person != null) {
      _sendReport(person, reason, callId);
    }
    notifyListeners();
  }

  void _sendReport(Peer person, ReportReason reason, String? callId) => _sync(
    'report ${callId ?? person.id}',
    () => backend.report(person, reason, callId: callId),
  );

  /// One tap to leave a bad call: hangs up, blocks and reports.
  void endBlockReport() {
    final person = peer;
    if (!inCall || person == null) return;
    final reason = reportReason ??= ReportReason.abuse;
    // A report that went out earlier in this call is not sent twice.
    if (!reported) _sendReport(person, reason, _callId);
    reported = true;
    _block(person);
    endCall();
  }

  // ----------------------------------------------------------------- Wallet

  void setTopUp(int rupees) {
    topUpRupees = rupees;
    notifyListeners();
  }

  /// Adds pretend money: on the phone in the offline preview, on the server
  /// otherwise. Real money is not part of this app yet.
  void addMoney() {
    if (!canAddMoney || addingMoney) return;
    if (backend.isRemote) {
      unawaited(_addTestCredit(topUpRupees * 100));
      return;
    }
    balancePaise += topUpRupees * 100;
    walletEntries.insert(0, WalletEntry(daysAgo: 0, paise: topUpRupees * 100));
    walletNotice = null;
    notifyListeners();
  }

  Future<void> _addTestCredit(int paise) async {
    final earlier = _unansweredCredit;
    final id = earlier != null && earlier.$1 == paise
        ? earlier.$2
        : newRequestId();
    _unansweredCredit = (paise, id);
    addingMoney = true;
    walletNotice = null;
    notifyListeners();
    WalletNotice? problem;
    try {
      await backend.addTestCredit(paise, requestId: id);
      _unansweredCredit = null;
      await _reload();
    } on BackendException catch (e) {
      if (e.problem != BackendProblem.offline) _unansweredCredit = null;
      problem = (e.detail ?? '').contains('limit for today')
          ? WalletNotice.creditLimit
          : WalletNotice.addFailed;
    }
    addingMoney = false;
    if (problem != null && screen == AppScreen.wallet) walletNotice = problem;
    notifyListeners();
  }

  void cycleDailyLimit() {
    dailyLimitRupees = switch (dailyLimitRupees) {
      30 => 50,
      50 => 100,
      _ => 30,
    };
    walletNotice = null;
    notifyListeners();
    final paise = dailyLimitRupees * 100;
    _sync('daily limit', () => backend.setDailyLimit(paise));
  }

  // ------------------------------------------------------------------ Clock

  /// Advances the app by one second.
  void tick() {
    if (_matching != null) {
      _tickRemote();
      return;
    }
    if (inCall) {
      callSeconds++;
      if (callSeconds >= server.secondsFor(spendablePaise)) {
        _closeCall(moneyEnded: true);
      } else {
        notifyListeners();
      }
      return;
    }
    switch (screen) {
      case AppScreen.search:
        _tickSearch();
      case AppScreen.outgoing:
        _stepSeconds++;
        if (_stepSeconds >= DemoServer.ringingSeconds) _startCall();
      case AppScreen.incoming:
        _stepSeconds++;
        if (_stepSeconds >= DemoServer.answerSeconds) {
          decline();
        } else {
          notifyListeners();
        }
      case AppScreen.home:
        _tickHome();
      default:
        break;
    }
  }

  void _tickSearch() {
    if (searchStopped) return;
    _stepSeconds++;
    if (_stepSeconds < DemoServer.lookingSeconds) return;
    // A continuous search ends when the money runs out.
    if (!_canAffordCall()) return;
    final found = server.match(_requestWith(activeExpansions));
    if (found != null) {
      _ring(found);
      return;
    }
    final next = _nextExpansion();
    if (next != null) {
      // Widen one allowed thing, show it on screen, and try again.
      activeExpansions = {...activeExpansions, next};
      _stepSeconds = 0;
      notifyListeners();
      return;
    }
    final changed = !nobodyFound || (!continuousSearch && !searchStopped);
    nobodyFound = true;
    if (!continuousSearch) searchStopped = true;
    if (changed) notifyListeners();
  }

  /// Mood, role, gender, blocks and the 18+ rule are copied as they are.
  MatchRequest _requestWith(Set<Expansion> widened) => MatchRequest(
    subject: subject,
    role: role,
    adviceSide: adviceSide,
    languages: widened.contains(Expansion.language)
        ? SpokenLanguage.values.toSet()
        : languages,
    age: widened.contains(Expansion.age) ? AgeRange.all : age,
    partner: partner,
    blockedIds: blocked.keys.toSet(),
    smart: smartMatching,
    mayWiden: allowedExpansions,
    continuous: continuousSearch,
  );

  /// The next thing the user allowed us to widen, or null. Steps that would
  /// change nothing are skipped.
  Expansion? _nextExpansion() {
    if (!smartMatching) return null;
    for (final step in Expansion.values) {
      final allowed = allowedExpansions.contains(step);
      if (!allowed || activeExpansions.contains(step)) continue;
      final changesNothing = switch (step) {
        Expansion.age => age == AgeRange.all,
        Expansion.language => languages.length == SpokenLanguage.values.length,
      };
      if (!changesNothing) return step;
    }
    return null;
  }

  void _tickHome() {
    if (!online || _sampleCallShown) return;
    _onlineSeconds++;
    if (_onlineSeconds < DemoServer.incomingDelaySeconds) return;
    final call = server.nextIncoming(
      CallConsent(
        moods: acceptedMoods,
        advice: acceptsAdvice,
        adviceTopic: adviceTopic,
        role: role,
        languages: languages,
        blockedIds: blocked.keys.toSet(),
      ),
    );
    if (call == null) return;
    _sampleCallShown = true;
    incoming = call;
    peer = call.peer;
    subject = call.subject;
    _go(AppScreen.incoming);
  }

  // ------------------------------------------------------------- Real server

  /// How often to ask the server what is going on.
  int get _pollEvery {
    if (inCall) return _session != null && !_serverConnected ? 2 : 3;
    return switch (screen) {
      AppScreen.search || AppScreen.outgoing || AppScreen.incoming => 2,
      _ => online ? 3 : 30,
    };
  }

  /// With the app in the background only a search or a call keeps the line
  /// open. Otherwise the server sees that the app is closed and wakes the
  /// phone with a push message instead.
  bool get _listening =>
      _hasAccount &&
      (_foreground ||
          inCall ||
          screen == AppScreen.search ||
          screen == AppScreen.outgoing);

  void _tickRemote() {
    _seconds++;
    if (_accountUnknown && !_hasAccount && !setupBusy && _seconds % 5 == 0) {
      unawaited(_findAccount());
    }
    if (inCall) {
      final session = _session;
      if (session == null) {
        callSeconds++;
      } else {
        // Only time with sound on both phones counts. The server decides.
        if (mediaState == MediaState.connected && _serverConnected) {
          callSeconds++;
        }
        unawaited(session.tick());
      }
      notifyListeners();
    } else if (screen == AppScreen.incoming && _ringSeconds > 0) {
      _ringSeconds--;
      notifyListeners();
    }
    // The receipt is waiting for the server's numbers.
    if (_unsettledId != null && _foreground && _reloadsWaiting == 0) {
      final every = screen == AppScreen.receipt ? 3 : 15;
      if (_seconds - _lastReload >= every) unawaited(_reload());
    }
    if (!_listening) return;
    if (_seconds - _lastPoll >= _pollEvery) unawaited(_poll());
    if (screen == AppScreen.favourites && _seconds - _lastStates >= 8) {
      unawaited(_loadPeerStates());
    }
  }

  /// The app came to the front or went to the back.
  void setForeground(bool value) {
    _foreground = value;
    if (screen == AppScreen.incoming) notifyListeners(); // Ring or be quiet.
    if (value) wake();
  }

  /// Looks at the server at once, for example when a push message arrives.
  void wake() {
    if (_matching != null && _hasAccount) unawaited(_poll());
  }

  /// Sends one tap to the server, after the ones before it, and then looks at
  /// what came of it.
  Future<void> _act(Future<void> Function(MatchingApi api) send) {
    final api = _matching!;
    _epoch++;
    _queued++;
    return _queue = _queue.then((_) async {
      try {
        await send(api);
      } finally {
        _queued--;
        _epoch++;
        if (_queued == 0 && _hasAccount) unawaited(_poll());
      }
    });
  }

  void _noticeFor(BackendException e) {
    notice = e.problem == BackendProblem.offline
        ? MatchNotice.noConnection
        : notice;
    notifyListeners();
  }

  Future<void> _poll() async {
    final api = _matching;
    // A tap that is still on its way ends with a poll of its own.
    if (api == null || _queued > 0) return;
    if (_polling) {
      _pollAgain = true;
      return;
    }
    _polling = true;
    _lastPoll = _seconds;
    final asked = _epoch;
    try {
      final live = await api.sync();
      _missedPolls = 0;
      _lastFailure = null;
      if (notice == MatchNotice.noConnection) notice = null;
      if (_hasAccount) _saveAgain();
      if (asked == _epoch && _hasAccount) _show(live);
    } on BackendException catch (e) {
      _missedPolls++;
      _lastFailure = e;
      if (_missedPolls == 2) notifyListeners();
    } finally {
      _polling = false;
      if (_pollAgain) {
        _pollAgain = false;
        unawaited(_poll());
      }
    }
  }

  /// Makes the screens agree with the server.
  void _show(LiveState live) {
    accountStatus = live.status;
    online = live.online;
    rate = live.rate ?? rate;
    if (online && !_pushAsked) unawaited(_registerPush());
    final call = live.call;
    if (call != null) {
      _showCall(call);
      return;
    }
    if (inCall) {
      // The other person hung up, or the server ended the call.
      _endedCallId = _callId;
      final reading = screen == AppScreen.problem || screen == AppScreen.help;
      final stay = screen;
      _closeCall();
      unawaited(_reload());
      if (reading) {
        _returnTo.updateAll(
          (_, to) => to == AppScreen.call ? AppScreen.receipt : to,
        );
        _go(stay);
      }
      return;
    }
    final ring = live.incoming;
    if (ring != null && ring.requestId != _declinedId) {
      _ringSeconds = ring.secondsLeft;
      if (incoming?.requestId == ring.requestId &&
          screen == AppScreen.incoming) {
        notifyListeners();
        return;
      }
      incoming = ring;
      peer = ring.peer;
      subject = ring.subject;
      _go(AppScreen.incoming);
      return;
    }
    if (screen == AppScreen.incoming) {
      _ringIsOver(MatchNotice.callGone);
      return;
    }
    _showSearch(live.search);
  }

  void _showCall(LiveCall call) {
    if (call.id == _endedCallId) {
      // This phone has hung up but the server has not heard it.
      if (_seconds - _hungUpAt >= 3) _sendHangUp(call.id);
      return;
    }
    final moneyLeft = call.moneySecondsLeft;
    final moneyEndsAt = moneyLeft == null
        ? null
        : call.connectedSeconds + moneyLeft;
    if (inCall && call.id == _callId) {
      _moneyEndsAt = moneyEndsAt;
      // The server's clock counts. Small differences are only the network.
      if (_session != null) {
        _serverConnected = call.connected;
        if ((callSeconds - call.connectedSeconds).abs() > 2) {
          callSeconds = call.connectedSeconds;
        }
      } else if ((callSeconds - call.seconds).abs() > 2) {
        callSeconds = call.seconds;
      }
      notifyListeners();
      return;
    }
    _callId = call.id;
    incoming = null;
    peer = call.peer;
    subject = call.subject;
    _callRate = call.rate;
    _moneyEndsAt = moneyEndsAt;
    _startCall();
    callSeconds = call.seconds;
    _startVoice(call);
    notifyListeners();
  }

  /// Opens the sound for a call that has just started, when this build has it.
  void _startVoice(LiveCall call) {
    final factory = audioFactory;
    final line = _line;
    if (factory == null || line == null) return;
    mediaState = MediaState.connecting;
    voiceProblem = null;
    _serverConnected = call.connected;
    callSeconds = call.connectedSeconds;
    late final CallSession session;
    session = CallSession(
      callId: call.id,
      isCaller: call.isCaller,
      line: line,
      audio: factory(),
      onState: (state) {
        if (!identical(_session, session)) return;
        mediaState = state;
        notifyListeners();
      },
      onProblem: (problem) {
        if (!identical(_session, session)) return;
        voiceProblem = problem;
        notifyListeners();
      },
      onMicrophone: () {
        if (!identical(_session, session)) return;
        microphoneOpen = true;
        notifyListeners();
        unawaited(_lookForOutputs(session, first: true));
      },
    );
    _session = session;
    unawaited(session.start());
  }

  void _stopVoice() {
    final session = _session;
    _session = null;
    microphoneOpen = false;
    voiceProblem = null;
    _serverConnected = false;
    if (session != null) unawaited(session.close());
  }

  void _showSearch(LiveSearch? search) {
    final waiting = screen == AppScreen.search || screen == AppScreen.outgoing;
    if (search == null || (!waiting && !search.status.isActive)) {
      if (waiting) _go(AppScreen.home);
      notifyListeners();
      return;
    }
    if (!waiting) subject = search.subject;
    activeExpansions = search.widened;
    switch (search.status) {
      case SearchStatus.searching:
        nobodyFound = search.nobody;
        searchStopped = false;
        peer = null;
        if (screen != AppScreen.search) {
          _go(AppScreen.search);
        } else {
          notifyListeners();
        }
      case SearchStatus.ringing:
        peer = search.peer;
        if (screen != AppScreen.outgoing) {
          _go(AppScreen.outgoing);
        } else {
          notifyListeners();
        }
      case SearchStatus.matched:
        // Answered and already over again before this phone looked.
        _go(AppScreen.home);
      case SearchStatus.stopped when search.direct:
        _goWithNotice(AppScreen.favourites, MatchNotice.favouriteNotFree);
      case SearchStatus.stopped ||
          SearchStatus.expired ||
          SearchStatus.cancelled:
        if (!callsAllowed) {
          _go(AppScreen.home);
          return;
        }
        if (!_canAffordCall()) return;
        if (screen != AppScreen.search) _go(AppScreen.search);
        nobodyFound = true;
        searchStopped = true;
        peer = null;
        notifyListeners();
    }
  }

  /// Fetches money, calls and people again. A reply that crosses with a change
  /// the person just made is ignored, so nothing jumps back on the screen.
  Future<void> _reload() async {
    if (!backend.isRemote || !_hasAccount) return;
    _lastReload = _seconds;
    final sent = _savesSent;
    final number = ++_reloadsSent;
    _reloadsWaiting++;
    try {
      final snapshot = await backend.restore();
      if (snapshot == null || sent != _savesSent || !_hasAccount) return;
      if (number < _reloadShown) return;
      _reloadShown = number;
      _applyRecords(snapshot);
      notifyListeners();
    } on BackendException {
      // What is on the screen stays until the next try.
    } finally {
      _reloadsWaiting--;
    }
  }

  Future<void> _loadPeerStates() async {
    final api = _matching;
    if (api == null || !_hasAccount) return;
    _lastStates = _seconds;
    try {
      _peerStates = await api.favouriteStates();
      notifyListeners();
    } on BackendException {
      // Tried again in a few seconds.
    }
  }
}
