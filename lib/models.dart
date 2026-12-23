import 'package:material_ui/material_ui.dart';

import 'widgets/vox_icon_data.dart';

// Nothing in this file contains text for the user. Labels live in the .arb
// files and are picked in l10n/labels.dart, so every language works the same.

enum AppScreen {
  welcome,
  setup,
  home,
  filter,
  advice,
  search,
  outgoing,
  incoming,
  call,
  receipt,
  problem,
  history,
  favourites,
  wallet,
  settings,
  blocked,
  help;

  /// Screens that show the bottom navigation bar.
  bool get isTab => switch (this) {
    home || history || favourites || wallet || settings => true,
    _ => false,
  };

  bool get isDark => switch (this) {
    welcome || home || search || outgoing || incoming || call => true,
    _ => false,
  };
}

/// Language of the app itself. Separate from [SpokenLanguage].
enum AppLanguage {
  bangla(Locale('bn'), 'বাংলা'),
  hindi(Locale('hi'), 'हिन्दी'),
  english(Locale('en'), 'English');

  const AppLanguage(this.locale, this.endonym);

  final Locale locale;

  /// The language's name in the language itself. Never translated.
  final String endonym;

  /// Uses the phone's language, or English when it is not one of the three.
  static AppLanguage fromLocale(Locale phone) {
    for (final language in values) {
      if (language.locale.languageCode == phone.languageCode) return language;
    }
    return english;
  }
}

/// Language used while talking. This is the one that matching looks at.
enum SpokenLanguage { bangla, hindi, english }

enum Mood {
  fun(VoxIcon.laugh, Color(0xFFFFD34D)),
  adda(VoxIcon.people, Color(0xFF5BE0FF)),
  heart(VoxIcon.heart, Color(0xFFFF7DB0)),
  sad(VoxIcon.frown, Color(0xFFCDB0FF)),
  lonely(VoxIcon.moon, Color(0xFF9DBBFF)),
  any(VoxIcon.sparkle, Color(0xFFFFFFFF));

  const Mood(this.icon, this.tint);

  final VoxIcon icon;
  final Color tint;

  /// Reaches only people who chose to take such calls (decisions D11, D19).
  bool get needsConsent => this == sad || this == lonely;
}

enum TalkRole {
  talk(VoxIcon.mic),
  listen(VoxIcon.headphones),
  both(VoxIcon.chats);

  const TalkRole(this.icon);

  final VoxIcon icon;

  /// Two people who only want to talk, or only to listen, do not match.
  bool matches(TalkRole other) =>
      this == both || other == both || this != other;
}

enum AdviceSide {
  take(VoxIcon.bulb),
  give(VoxIcon.note);

  const AdviceSide(this.icon);

  final VoxIcon icon;
}

enum AdviceTopic {
  social(VoxIcon.people),
  family(VoxIcon.family);

  const AdviceTopic(this.icon);

  final VoxIcon icon;
}

/// Age ranges always start at 18. Younger users are not allowed.
enum AgeRange { all, from18, from26, from36 }

enum PartnerGender { any, female, male }

/// The person's own gender. Optional, used only for matching, never shown
/// (decision D10).
enum OwnGender { unspecified, female, male }

/// Whether a favourite can be called right now.
enum PeerState { free, busy, offline }

/// Things Smart Matching may widen when nobody fits, only if the user agreed.
/// The order here is the order they are tried. Mood, role, blocks, an excluded
/// gender and the 18+ rule are never widened.
enum Expansion { age, language }

enum CallRating { good, okay, bad }

enum ReportReason {
  abuse,
  money,
  fraud,
  privateInfo,
  harmfulAdvice,
  fakeExpert,
  selfHarm,

  /// The person seems to be under 18. Goes to staff as urgent.
  underage,
}

/// What the server says about the account. Anything but [active] pauses calls
/// (master document, section 09: suspended people cannot search, receive or
/// start calls). Help and the wallet keep working.
enum AccountStatus { active, restricted, suspended, closed }

/// Why a call could not start. Screens turn this into text.
enum WalletNotice {
  needMoney,
  limitReached,

  /// No more test credit can be added today.
  creditLimit,

  /// The server could not add the money.
  addFailed,
}

/// What one line in the wallet is. Screens turn this into text.
enum WalletEntryKind { call, added, refund, adjustment }

/// Something about finding people or calling that the person should know.
/// Screens turn this into text.
enum MatchNotice {
  /// The favourite is offline, busy or did not answer. The app never says
  /// which of these it was.
  favouriteNotFree,

  /// The caller hung up, or the ring ended, before it was answered.
  callGone,

  /// The server could not be reached.
  noConnection,

  /// The server answered, but could not do what was asked. Saying "check your
  /// internet" would send the person looking in the wrong place.
  serverTrouble,

  /// A change waits on the phone until the server can be reached again.
  savedLater,

  /// The server did not take a change.
  notSaved,

  /// The account's recovery code was used on another phone, which signed this
  /// one out.
  accountMoved,
}

/// What the call screen says about the sound. Screens turn this into text.
enum VoiceNotice { none, connecting, reconnecting, failed, microphone }

/// Why the server could not be used. Screens turn this into text.
enum BackendProblem {
  /// No internet, or the server did not answer.
  offline,

  /// The server answered and said no.
  rejected,

  /// Signing in without a phone number did not work.
  signInFailed,

  /// The check that a person, not a script, is making the account did not
  /// pass or was closed.
  humanCheck,
}

/// Why a recovery code did not bring an account back.
enum RecoveryProblem {
  /// No internet, or the server did not answer.
  offline,

  /// No account has this code.
  wrongCode,

  /// Too many wrong codes; the server asks to wait.
  tooManyTries,

  /// The server could not move the account.
  failed,

  /// The check that a person, not a script, is asking did not pass or was
  /// closed.
  humanCheck,
}

/// What talking costs each person. The server decides it; a call keeps the rate
/// it started with (decision D8).
class TalkRate {
  const TalkRate({required this.paise, required this.seconds});

  /// 10 rupees for 10 minutes. Used by the offline preview, and until the
  /// server has said what the rate is.
  static const standard = TalkRate(paise: 1000, seconds: 600);

  final int paise;
  final int seconds;

  int get minutes => seconds ~/ 60;

  /// Whole paise, rounded down, exactly as the server works it out (D7).
  int chargeFor(int connectedSeconds) => connectedSeconds * paise ~/ seconds;

  /// How long this much money lasts.
  int secondsFor(int money) => money <= 0 ? 0 : money * seconds ~/ paise;

  @override
  bool operator ==(Object other) =>
      other is TalkRate && other.paise == paise && other.seconds == seconds;

  @override
  int get hashCode => Object.hash(paise, seconds);
}

/// Warnings shown while money for the current call runs out.
enum CallWarning { none, twoMinutes, thirtySeconds }

/// What a call is about: either a mood or an advice topic.
class CallSubject {
  const CallSubject.mood(Mood this.mood) : topic = null;

  const CallSubject.advice(AdviceTopic this.topic) : mood = null;

  final Mood? mood;
  final AdviceTopic? topic;

  bool get isAdvice => topic != null;

  /// Calls where the screens are gentler and offer help afterwards.
  bool get isTender => mood?.needsConsent ?? false;

  VoxIcon get icon => topic?.icon ?? mood?.icon ?? VoxIcon.sparkle;

  @override
  bool operator ==(Object other) =>
      other is CallSubject && other.mood == mood && other.topic == topic;

  @override
  int get hashCode => Object.hash(mood, topic);
}

/// The other person in a call. Only a display name is ever shown.
///
/// The name is never bent by grammar ("রিয়াকে", "Riya's") because that breaks
/// in other languages and can give away gender.
class Peer {
  const Peer({required this.id, required this.name});

  final String id;
  final String name;

  @override
  bool operator ==(Object other) => other is Peer && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class IncomingCall {
  const IncomingCall({
    required this.peer,
    required this.subject,
    this.callerRole = TalkRole.both,
    this.adviceSide = AdviceSide.take,
    this.requestId,
    this.secondsLeft = 0,
  });

  final Peer peer;
  final CallSubject subject;
  final TalkRole callerRole;

  /// For advice calls: whether the caller wants advice or offers it.
  final AdviceSide adviceSide;

  /// Set for calls from the real server.
  final String? requestId;
  final int secondsLeft;
}

/// Everything the server needs to find someone.
class MatchRequest {
  const MatchRequest({
    required this.subject,
    required this.role,
    required this.adviceSide,
    required this.languages,
    required this.age,
    required this.partner,
    required this.blockedIds,
    this.smart = false,
    this.mayWiden = const {},
    this.continuous = true,
  });

  final CallSubject subject;
  final TalkRole role;
  final AdviceSide adviceSide;
  final Set<SpokenLanguage> languages;
  final AgeRange age;
  final PartnerGender partner;
  final Set<String> blockedIds;

  /// Smart Matching, and the things it may widen.
  final bool smart;
  final Set<Expansion> mayWiden;

  /// Keeps looking until the user stops it.
  final bool continuous;
}

/// Which calls the user has agreed to take.
class CallConsent {
  const CallConsent({
    required this.moods,
    required this.advice,
    required this.adviceTopic,
    required this.role,
    required this.languages,
    required this.blockedIds,
  });

  final Set<Mood> moods;
  final bool advice;
  final AdviceTopic adviceTopic;
  final TalkRole role;
  final Set<SpokenLanguage> languages;
  final Set<String> blockedIds;
}

class CallRecord {
  const CallRecord({
    required this.peer,
    required this.subject,
    required this.daysAgo,
    required this.seconds,
    required this.chargePaise,
    this.id,
    this.settled = true,
    this.moneyEnded = false,
  });

  final Peer peer;
  final CallSubject subject;
  final int daysAgo;
  final int seconds;
  final int chargePaise;

  /// The server's id for this call. Null in the offline preview.
  final String? id;

  /// False from the moment a real call ends until the server has sent the
  /// final time and charge. Until then no amount is shown.
  final bool settled;

  /// The call stopped because this person's own money or daily limit was used
  /// up. The app is never told that about the other person.
  final bool moneyEnded;
}

class WalletEntry {
  const WalletEntry({
    required this.daysAgo,
    required this.paise,
    this.peer,
    this.serverKind,
  });

  /// Set for calls, null for money that was added.
  final Peer? peer;
  final int daysAgo;

  /// Positive for money added, negative for money spent.
  final int paise;

  /// What the server says this is. Null in the offline preview.
  final WalletEntryKind? serverKind;

  WalletEntryKind get kind =>
      serverKind ??
      (peer == null ? WalletEntryKind.added : WalletEntryKind.call);
}

/// Formats paise as rupees, for example 450 becomes "₹4.50".
String formatRupees(int paise) => '₹${(paise / 100).toStringAsFixed(2)}';

/// For prices: "₹10" when it is whole rupees, otherwise "₹12.50".
String formatPrice(int paise) =>
    paise % 100 == 0 ? '₹${paise ~/ 100}' : formatRupees(paise);

/// Same as [formatRupees] with a leading plus or minus sign.
String formatSignedRupees(int paise) =>
    '${paise < 0 ? '−' : '+'}${formatRupees(paise.abs())}';

/// Clock format used during a call, for example "4:30".
String formatClock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
