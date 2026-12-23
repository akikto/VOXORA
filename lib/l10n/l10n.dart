import 'package:flutter/widgets.dart';

import '../models.dart';
import 'gen/app_localizations.dart';

export 'gen/app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Text for every enum and value in models.dart.
extension VoxLabels on AppLocalizations {
  String mood(Mood value) => switch (value) {
    Mood.fun => moodFun,
    Mood.adda => moodAdda,
    Mood.heart => moodHeart,
    Mood.sad => moodSad,
    Mood.lonely => moodLonely,
    Mood.any => moodAny,
  };

  String role(TalkRole value) => switch (value) {
    TalkRole.talk => roleTalk,
    TalkRole.listen => roleListen,
    TalkRole.both => roleBoth,
  };

  String spokenLanguage(SpokenLanguage value) => switch (value) {
    SpokenLanguage.bangla => languageBangla,
    SpokenLanguage.hindi => languageHindi,
    SpokenLanguage.english => languageEnglish,
  };

  String ageRange(AgeRange value) => switch (value) {
    AgeRange.all => ageAll,
    AgeRange.from18 => '18–25',
    AgeRange.from26 => '26–35',
    AgeRange.from36 => '36+',
  };

  String problem(BackendProblem value) => switch (value) {
    BackendProblem.offline => setupErrorOffline,
    BackendProblem.rejected ||
    BackendProblem.signInFailed => setupErrorRejected,
    BackendProblem.humanCheck => humanCheckFailed,
  };

  String expansion(Expansion value) => switch (value) {
    Expansion.age => expandAge,
    Expansion.language => expandLanguage,
  };

  String partner(PartnerGender value) => switch (value) {
    PartnerGender.any => whoAny,
    PartnerGender.female => whoFemale,
    PartnerGender.male => whoMale,
  };

  String adviceSide(AdviceSide value) => switch (value) {
    AdviceSide.take => adviceTake,
    AdviceSide.give => adviceGive,
  };

  String topic(AdviceTopic value) => switch (value) {
    AdviceTopic.social => topicSocial,
    AdviceTopic.family => topicFamily,
  };

  String topicHint(AdviceTopic value) => switch (value) {
    AdviceTopic.social => topicSocialHint,
    AdviceTopic.family => topicFamilyHint,
  };

  String rating(CallRating value) => switch (value) {
    CallRating.good => ratingGood,
    CallRating.okay => ratingOkay,
    CallRating.bad => ratingBad,
  };

  String reason(ReportReason value) => switch (value) {
    ReportReason.abuse => reasonAbuse,
    ReportReason.money => reasonMoney,
    ReportReason.fraud => reasonFraud,
    ReportReason.privateInfo => reasonPrivate,
    ReportReason.harmfulAdvice => reasonHarmfulAdvice,
    ReportReason.fakeExpert => reasonFakeExpert,
    ReportReason.selfHarm => reasonSelfHarm,
    ReportReason.underage => reasonUnderage,
  };

  String voiceNotice(VoiceNotice value) => switch (value) {
    VoiceNotice.none => '',
    VoiceNotice.connecting => voiceConnecting,
    VoiceNotice.reconnecting => voiceReconnecting,
    VoiceNotice.failed => voiceFailed,
    VoiceNotice.microphone => voiceMicDenied,
  };

  String subject(CallSubject value) => switch (value.topic) {
    AdviceTopic.social => socialAdvice,
    AdviceTopic.family => familyAdvice,
    null => mood(value.mood ?? Mood.any),
  };

  /// Describes the person being looked for.
  String seeks(CallSubject subject, TalkRole role, AdviceSide side) {
    if (subject.isAdvice) {
      return side == AdviceSide.take ? seekAdviser : seekAdvisee;
    }
    return switch (role) {
      TalkRole.talk => seekListener,
      TalkRole.listen => seekTalker,
      TalkRole.both => seekChat,
    };
  }

  /// What talking costs, shown before anyone agrees to a call.
  String priceOf(TalkRate rate) =>
      price(formatPrice(rate.paise), '${rate.minutes}');

  String incomingPrice(TalkRate rate) =>
      incomingCost(formatPrice(rate.paise), '${rate.minutes}');

  String walletNotice(WalletNotice value) => switch (value) {
    WalletNotice.needMoney => needMoney,
    WalletNotice.limitReached => limitReached,
    WalletNotice.creditLimit => creditLimit,
    WalletNotice.addFailed => addFailed,
  };

  String walletEntry(WalletEntry entry) => switch (entry.kind) {
    WalletEntryKind.call => callWith(entry.peer?.name ?? '—'),
    WalletEntryKind.added => moneyAdded,
    WalletEntryKind.refund => moneyReturned,
    WalletEntryKind.adjustment => moneyAdjusted,
  };

  String notice(MatchNotice value) => switch (value) {
    MatchNotice.favouriteNotFree => favouriteNotFree,
    MatchNotice.callGone => callGone,
    MatchNotice.serverTrouble => serverTrouble,
    MatchNotice.savedLater => savedLater,
    MatchNotice.notSaved => notSaved,
    MatchNotice.noConnection => noConnection,
    MatchNotice.accountMoved => accountMoved,
  };

  String peerState(PeerState value) => switch (value) {
    PeerState.free => stateFree,
    PeerState.busy => stateBusy,
    PeerState.offline => offline,
  };

  String ownGender(OwnGender value) => switch (value) {
    OwnGender.female => genderFemale,
    OwnGender.male => genderMale,
    OwnGender.unspecified => genderUnspecified,
  };

  /// What the caller wants, shown before the call is answered.
  String incomingWish(CallSubject value, AdviceSide side) =>
      switch (value.topic) {
        AdviceTopic.social =>
          side == AdviceSide.give ? incomingSocialGive : incomingSocialTake,
        AdviceTopic.family =>
          side == AdviceSide.give ? incomingFamilyGive : incomingFamilyTake,
        null => switch (value.mood ?? Mood.any) {
          Mood.fun => incomingFun,
          Mood.adda => incomingAdda,
          Mood.heart => incomingHeart,
          Mood.sad => incomingSad,
          Mood.lonely => incomingLonely,
          Mood.any => incomingAny,
        },
      };

  String callerRole(TalkRole value) => switch (value) {
    TalkRole.talk => callerWillTalk,
    TalkRole.listen => callerWillListen,
    TalkRole.both => callerWillBoth,
  };

  /// For example "4 মিনিট 30 সেকেন্ড" or "5 min".
  String duration(int total) {
    final wholeMinutes = total ~/ 60;
    final rest = total % 60;
    return [
      if (wholeMinutes > 0) minutes('$wholeMinutes'),
      if (rest > 0 || wholeMinutes == 0) seconds('$rest'),
    ].join(' ');
  }

  String day(int ago) => switch (ago) {
    0 => today,
    1 => yesterday,
    _ => daysAgo('$ago'),
  };
}
