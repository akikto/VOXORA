import '../models.dart';
import 'demo_server.dart';
import 'matching.dart';

/// Version of the terms the person accepted. The real terms are not written
/// yet (master document, 4.5), so this says "draft". Change it when they are.
const termsVersion = 'draft-1';

/// What the database stores for a person's own age range.
extension AgeBand on AgeRange {
  /// Null for [AgeRange.all], which is only a search choice, never a person's age.
  String? get band => switch (this) {
    AgeRange.all => null,
    AgeRange.from18 => '18-25',
    AgeRange.from26 => '26-35',
    AgeRange.from36 => '36+',
  };
}

AgeRange? ageFromBand(String? band) => switch (band) {
  '18-25' => AgeRange.from18,
  '26-35' => AgeRange.from26,
  '36+' => AgeRange.from36,
  _ => null,
};

/// A saved favourite. [mutual] is true only when the other person has added
/// the user as well.
class FavouriteEntry {
  const FavouriteEntry(this.peer, {required this.mutual});

  final Peer peer;
  final bool mutual;
}

/// Choices that the server keeps so that matching can use them.
class ServerPreferences {
  const ServerPreferences({
    required this.languages,
    required this.role,
    required this.acceptedMoods,
    required this.adviceGives,
    this.adviceTakes = const {},
    this.gender = OwnGender.unspecified,
  });

  final Set<SpokenLanguage> languages;
  final TalkRole role;

  /// Never contains [Mood.any].
  final Set<Mood> acceptedMoods;

  /// Topics the person agreed to give advice on. Empty means none.
  final Set<AdviceTopic> adviceGives;

  /// Topics on which people who offer advice may call. Empty means none.
  final Set<AdviceTopic> adviceTakes;
  final OwnGender gender;
}

/// Everything the server knows about the signed-in person.
class AccountSnapshot {
  const AccountSnapshot({
    required this.balancePaise,
    this.name = '',
    this.age,
    this.status = AccountStatus.active,
    this.language,
    this.preferences,
    this.dailyLimitPaise = 5000,
    this.spentTodayPaise = 0,
    this.rate,
    this.testCredit = false,
    this.calls = const [],
    this.walletEntries = const [],
    this.favourites = const [],
    this.blocked = const [],
  });

  final String name;
  final AgeRange? age;
  final AccountStatus status;
  final AppLanguage? language;
  final ServerPreferences? preferences;
  final int balancePaise;
  final int dailyLimitPaise;
  final int spentTodayPaise;

  /// What a new call costs. Null when the server did not say.
  final TalkRate? rate;

  /// Whether the person may add test credit by themselves.
  final bool testCredit;

  /// Newest first.
  final List<CallRecord> calls;
  final List<WalletEntry> walletEntries;
  final List<FavouriteEntry> favourites;
  final List<Peer> blocked;
}

/// What the person typed on the setup screen.
class SetupRequest {
  const SetupRequest({
    required this.name,
    required this.age,
    required this.language,
    this.terms = termsVersion,
  });

  final String name;
  final AgeRange age;
  final AppLanguage language;
  final String terms;
}

class BackendException implements Exception {
  const BackendException(this.problem, [this.detail]);

  final BackendProblem problem;

  /// Technical, with no personal data. Not shown on its own: only when the
  /// person taps the connection notice and so asks for it (for support).
  final String? detail;

  @override
  String toString() => 'BackendException($problem, $detail)';
}

/// The app's only way to reach the server: the account, the choices, the
/// favourites, blocks and reports, the wallet and, through [matching], finding
/// people. Charging for a call (P5) happens on the server alone; the app has no
/// way to ask for it.
abstract class Backend {
  /// False for the offline preview, which keeps everything on the phone.
  bool get isRemote;

  /// Sample content for the offline preview. Null for a real server.
  AccountSnapshot? get preview => null;

  /// Finding people and ringing. Null for the offline preview, which uses
  /// sample people instead.
  MatchingApi? get matching;

  /// The signed-in person's account, or null when there is none yet.
  Future<AccountSnapshot?> restore();

  /// Signs in without a phone number, makes the profile and returns it.
  Future<AccountSnapshot> createAccount(SetupRequest request);

  /// Changes the nickname or the age range of an existing account.
  Future<void> updateProfile({required String name, AgeRange? age});

  Future<void> savePreferences(ServerPreferences preferences);

  Future<void> saveAppLanguage(AppLanguage language);

  Future<void> setFavourite(Peer peer, {required bool on});

  Future<void> setBlocked(Peer peer, {required bool blocked});

  /// [callId] ties the report to the call it is about, when there is one.
  Future<void> report(Peer peer, ReportReason reason, {String? callId});

  Future<void> setDailyLimit(int paise);

  /// Adds pretend money. Sending the same [requestId] again adds nothing.
  Future<void> addTestCredit(int paise, {required String requestId});

  /// Closes the account on the server and signs out.
  Future<void> deleteAccount();
}

/// The offline preview: sample people and sample money, nothing is saved.
/// Used by the tests and by any build that is not given a server address.
class DemoBackend implements Backend {
  const DemoBackend();

  @override
  bool get isRemote => false;

  @override
  MatchingApi? get matching => null;

  @override
  AccountSnapshot get preview {
    const server = DemoServer();
    return AccountSnapshot(
      balancePaise: DemoServer.startingBalancePaise,
      calls: server.pastCalls(),
      walletEntries: server.pastWalletEntries(),
      favourites: const [FavouriteEntry(DemoServer.neel, mutual: true)],
    );
  }

  @override
  Future<AccountSnapshot?> restore() async => null;

  @override
  Future<AccountSnapshot> createAccount(SetupRequest request) async => preview;

  @override
  Future<void> updateProfile({required String name, AgeRange? age}) async {}

  @override
  Future<void> savePreferences(ServerPreferences preferences) async {}

  @override
  Future<void> saveAppLanguage(AppLanguage language) async {}

  @override
  Future<void> setFavourite(Peer peer, {required bool on}) async {}

  @override
  Future<void> setBlocked(Peer peer, {required bool blocked}) async {}

  @override
  Future<void> report(Peer peer, ReportReason reason, {String? callId}) async {}

  @override
  Future<void> setDailyLimit(int paise) async {}

  @override
  Future<void> addTestCredit(int paise, {required String requestId}) async {}

  @override
  Future<void> deleteAccount() async {}
}
