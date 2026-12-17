import '../models.dart';

/// A sample person together with what they have agreed to.
class _DemoPerson {
  const _DemoPerson({
    required this.peer,
    required this.moods,
    required this.role,
    required this.languages,
    required this.gender,
    required this.age,
    this.givesAdvice = const {},
    this.takesAdvice = const {},
  });

  final Peer peer;

  /// Moods this person takes calls for.
  final Set<Mood> moods;
  final TalkRole role;
  final Set<SpokenLanguage> languages;
  final PartnerGender gender;
  final AgeRange age;
  final Set<AdviceTopic> givesAdvice;
  final Set<AdviceTopic> takesAdvice;

  bool fits(MatchRequest request) {
    if (request.blockedIds.contains(peer.id)) return false;
    if (request.languages.intersection(languages).isEmpty) return false;
    if (request.age != AgeRange.all && request.age != age) return false;
    if (request.partner != PartnerGender.any && request.partner != gender) {
      return false;
    }
    final topic = request.subject.topic;
    if (topic != null) {
      return request.adviceSide == AdviceSide.take
          ? givesAdvice.contains(topic)
          : takesAdvice.contains(topic);
    }
    final mood = request.subject.mood;
    final moodFits = mood == Mood.any || moods.contains(mood);
    return moodFits && role.matches(request.role);
  }
}

/// Stand-in for the real VOXORA backend.
///
/// In production the server alone decides matches, connected time and money.
/// The app only shows what the server says. Everything here is sample data, so
/// replacing this class is the first step when the backend is ready.
class DemoServer {
  const DemoServer();

  static const rate = TalkRate.standard;

  /// Balance needed before a call can connect (decision D5).
  static const minimumPaise = 100;

  /// Seconds spent looking before the first answer.
  static const lookingSeconds = 4;

  /// Seconds the other phone rings before it is answered.
  static const ringingSeconds = 4;

  /// Seconds between going online and the sample incoming call.
  static const incomingDelaySeconds = 4;

  /// Seconds the user has to answer an incoming call.
  static const answerSeconds = 20;

  static const startingBalancePaise = 8450;

  static const riya = Peer(id: 'riya', name: 'রিয়া');
  static const neel = Peer(id: 'neel', name: 'নীল');
  static const asha = Peer(id: 'asha', name: 'আশা');

  static const _people = [
    _DemoPerson(
      peer: riya,
      moods: {Mood.fun, Mood.adda, Mood.heart, Mood.lonely},
      role: TalkRole.both,
      languages: {SpokenLanguage.bangla, SpokenLanguage.english},
      gender: PartnerGender.female,
      age: AgeRange.from26,
      givesAdvice: {AdviceTopic.social, AdviceTopic.family},
      takesAdvice: {AdviceTopic.social, AdviceTopic.family},
    ),
    _DemoPerson(
      peer: asha,
      moods: {Mood.adda, Mood.heart, Mood.sad},
      role: TalkRole.listen,
      languages: {SpokenLanguage.bangla},
      gender: PartnerGender.female,
      age: AgeRange.from36,
      givesAdvice: {AdviceTopic.family},
    ),
    _DemoPerson(
      peer: neel,
      moods: {Mood.fun, Mood.adda},
      role: TalkRole.both,
      languages: {SpokenLanguage.bangla, SpokenLanguage.hindi},
      gender: PartnerGender.male,
      age: AgeRange.from18,
    ),
  ];

  /// Sample callers. The tender ones come first so that turning them on in
  /// settings is easy to try out.
  static const _callers = [
    IncomingCall(peer: asha, subject: CallSubject.mood(Mood.sad)),
    IncomingCall(peer: riya, subject: CallSubject.mood(Mood.lonely)),
    IncomingCall(peer: riya, subject: CallSubject.mood(Mood.heart)),
    IncomingCall(peer: neel, subject: CallSubject.mood(Mood.fun)),
    IncomingCall(peer: asha, subject: CallSubject.mood(Mood.adda)),
  ];

  /// Charge per person: floor(connected seconds x 1000 / 600) paise.
  int chargePaise(int connectedSeconds) => rate.chargeFor(connectedSeconds);

  /// How long [paise] lasts at the current rate.
  int secondsFor(int paise) => rate.secondsFor(paise);

  /// Returns someone who fits every choice, or null. Choices are never
  /// loosened here; only the user may change them.
  Peer? match(MatchRequest request) {
    for (final person in _people) {
      if (person.fits(request)) return person.peer;
    }
    return null;
  }

  /// Returns a call the user has agreed to take, or null.
  IncomingCall? nextIncoming(CallConsent consent) {
    if (consent.advice) {
      for (final person in _people) {
        if (person.takesAdvice.contains(consent.adviceTopic) &&
            _sharesLanguage(person.peer, consent.languages) &&
            !consent.blockedIds.contains(person.peer.id)) {
          return IncomingCall(
            peer: person.peer,
            subject: CallSubject.advice(consent.adviceTopic),
            callerRole: TalkRole.talk,
          );
        }
      }
    }
    for (final caller in _callers) {
      if (consent.moods.contains(caller.subject.mood) &&
          consent.role.matches(caller.callerRole) &&
          _sharesLanguage(caller.peer, consent.languages) &&
          !consent.blockedIds.contains(caller.peer.id)) {
        return caller;
      }
    }
    return null;
  }

  bool _sharesLanguage(Peer peer, Set<SpokenLanguage> languages) => _people.any(
    (person) =>
        person.peer == peer &&
        person.languages.intersection(languages).isNotEmpty,
  );

  /// People who have already asked to talk to the user again.
  bool likesUser(Peer peer) => peer == neel;

  List<CallRecord> pastCalls() => const [
    CallRecord(
      peer: neel,
      subject: CallSubject.mood(Mood.adda),
      daysAgo: 1,
      seconds: 600,
      chargePaise: 1000,
    ),
    CallRecord(
      peer: asha,
      subject: CallSubject.advice(AdviceTopic.family),
      daysAgo: 2,
      seconds: 300,
      chargePaise: 500,
    ),
    CallRecord(
      peer: riya,
      subject: CallSubject.mood(Mood.fun),
      daysAgo: 3,
      seconds: 270,
      chargePaise: 450,
    ),
  ];

  List<WalletEntry> pastWalletEntries() => const [
    WalletEntry(peer: neel, daysAgo: 1, paise: -1000),
    WalletEntry(daysAgo: 2, paise: 5000),
    WalletEntry(peer: asha, daysAgo: 2, paise: -500),
  ];
}
