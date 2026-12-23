import 'dart:math';

import '../models.dart';
import 'backend.dart';

// Turns what the database sends into the app's own types. It has no network
// code, so it can be tested without a server.

/// The enum value with this name, or null when the app does not know it.
T? enumByName<T extends Enum>(List<T> values, Object? name) =>
    name is String ? values.asNameMap()[name] : null;

Set<T> enumSet<T extends Enum>(List<T> values, Object? names) => {
  if (names is List)
    for (final name in names) ?enumByName(values, name),
};

int _asInt(Object? value) => (value as num?)?.toInt() ?? 0;

/// Null when the server gave no price, as for a call that is free.
TalkRate? parseRate(Object? paise, Object? seconds) {
  final (p, s) = (_asInt(paise), _asInt(seconds));
  return p > 0 && s > 0 ? TalkRate(paise: p, seconds: s) : null;
}

/// What a line in the wallet is, from the kind column of the ledger.
WalletEntryKind parseEntryKind(Object? kind) => switch (kind) {
  'call_debit' => WalletEntryKind.call,
  'refund' => WalletEntryKind.refund,
  'test_credit' || 'topup_credit' => WalletEntryKind.added,
  _ => WalletEntryKind.adjustment,
};

/// A random id (UUID version 4) for one tap. When a bad connection makes the
/// app send the tap again with the same id, the server acts on it only once.
String newRequestId([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = [for (var i = 0; i < 16; i++) source.nextInt(256)];
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [
    for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

/// Counted by the calendar of the phone: a call late last night was yesterday.
int _daysSince(Object? timestamp, DateTime now) {
  if (timestamp is! String) return 0;
  final then = DateTime.tryParse(timestamp);
  if (then == null) return 0;
  final day = now.isUtc ? then.toUtc() : then.toLocal();
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  return days < 0 ? 0 : days;
}

/// The value the database expects for a report category.
String reportCategory(ReportReason reason) => switch (reason) {
  ReportReason.abuse => 'abuse',
  ReportReason.money => 'money',
  ReportReason.fraud => 'fraud',
  ReportReason.privateInfo => 'private_info',
  ReportReason.harmfulAdvice => 'harmful_advice',
  ReportReason.fakeExpert => 'fake_expert',
  ReportReason.selfHarm => 'self_harm',
  ReportReason.underage => 'underage',
};

String appLanguageCode(AppLanguage language) => language.locale.languageCode;

AppLanguage? appLanguageFromCode(Object? code) {
  for (final language in AppLanguage.values) {
    if (language.locale.languageCode == code) return language;
  }
  return null;
}

/// What a call is about, from the two columns of the calls table.
CallSubject parseSubject(Object? kind, Object? subject) {
  if (kind == 'advice') {
    final topic = enumByName(AdviceTopic.values, subject);
    if (topic != null) return CallSubject.advice(topic);
  }
  return CallSubject.mood(enumByName(Mood.values, subject) ?? Mood.any);
}

ServerPreferences parsePreferences(Map<String, dynamic> json) {
  final languages = enumSet(SpokenLanguage.values, json['languages']);
  return ServerPreferences(
    // At least one language always stays selected.
    languages: languages.isEmpty ? {SpokenLanguage.bangla} : languages,
    role: enumByName(TalkRole.values, json['talk_role']) ?? TalkRole.both,
    acceptedMoods: enumSet(Mood.values, json['accepted_moods'])
      ..remove(Mood.any),
    adviceGives: enumSet(AdviceTopic.values, json['advice_gives']),
    adviceTakes: enumSet(AdviceTopic.values, json['advice_takes']),
    gender:
        enumByName(OwnGender.values, json['gender']) ?? OwnGender.unspecified,
  );
}

/// Returns null when the server says the person has no profile yet.
AccountSnapshot? parseAccount({
  required Map<String, dynamic> account,
  required List<dynamic> calls,
  required List<dynamic> walletEntries,
  required List<dynamic> blocked,
  required List<dynamic> favourites,
  DateTime? now,
}) {
  if (account['exists'] != true) return null;
  final clock = now ?? DateTime.now();
  final wallet = (account['wallet'] as Map?)?.cast<String, dynamic>() ?? {};
  final prefs = (account['preferences'] as Map?)?.cast<String, dynamic>();

  return AccountSnapshot(
    name: (account['display_name'] as String?) ?? '',
    age: ageFromBand(account['age_band'] as String?),
    status:
        enumByName(AccountStatus.values, account['status']) ??
        AccountStatus.suspended,
    language: appLanguageFromCode(account['app_language']),
    preferences: prefs == null ? null : parsePreferences(prefs),
    balancePaise: _asInt(wallet['balance_paise']),
    dailyLimitPaise: wallet['daily_limit_paise'] == null
        ? 5000
        : _asInt(wallet['daily_limit_paise']),
    spentTodayPaise: _asInt(wallet['spent_today_paise']),
    rate: parseRate(wallet['rate_paise'], wallet['rate_seconds']),
    testCredit: wallet['test_credit'] == true,
    calls: [
      for (final row in calls.cast<Map<String, dynamic>>())
        CallRecord(
          peer: Peer(
            id: row['peer_id'] as String,
            name: row['peer_name'] as String,
          ),
          subject: parseSubject(row['subject_kind'], row['subject']),
          daysAgo: _daysSince(row['started_at'], clock),
          seconds: _asInt(row['connected_seconds']),
          chargePaise: _asInt(row['charge_paise']),
          id: row['call_id'] as String?,
          moneyEnded: row['my_money_ended'] == true,
        ),
    ],
    walletEntries: [
      for (final row in walletEntries.cast<Map<String, dynamic>>())
        WalletEntry(
          peer: row['peer_name'] == null
              ? null
              : Peer(
                  id: 'entry-${row['id']}',
                  name: row['peer_name'] as String,
                ),
          daysAgo: _daysSince(row['created_at'], clock),
          paise: _asInt(row['amount_paise']),
          serverKind: parseEntryKind(row['kind']),
        ),
    ],
    blocked: [
      for (final row in blocked.cast<Map<String, dynamic>>())
        Peer(id: row['peer_id'] as String, name: row['peer_name'] as String),
    ],
    favourites: [
      for (final row in favourites.cast<Map<String, dynamic>>())
        FavouriteEntry(
          Peer(id: row['peer_id'] as String, name: row['peer_name'] as String),
          mutual: row['mutual'] == true,
        ),
    ],
  );
}
