import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'account_parser.dart';
import 'backend.dart';
import 'calling.dart';
import 'human_check.dart';
import 'matching.dart';

/// The real server: Supabase. Every call goes to a database function that
/// checks who is asking (see supabase/migrations). The anon key in the app is
/// public by design; what protects the data is the database's own rules.
///
/// People sign in with Supabase's anonymous sign-in, so no phone number or
/// email exists anywhere. The session is kept on the phone. If the app is
/// uninstalled or its data is cleared, the account cannot be reached again
/// until passkeys and recovery codes (decision D2) are built.
class SupabaseBackend implements Backend, MatchingApi, CallLineApi {
  SupabaseBackend(this._client, {HumanCheck? humanCheck})
    : _humanCheck = humanCheck;

  final SupabaseClient _client;

  /// Null when the build has no CAPTCHA site key: the server then must not ask
  /// for a token either.
  final HumanCheck? _humanCheck;

  /// A CAPTCHA token for a new anonymous sign-in, or null when none is needed.
  /// Asked before any time limit starts, because the person may have to tap.
  Future<String?> _tokenForNewSignIn() async {
    final check = _humanCheck;
    if (check == null || _client.auth.currentSession != null) return null;
    final token = await check.token();
    if (token == null || token.isEmpty) {
      throw const BackendException(BackendProblem.humanCheck, 'no captcha token');
    }
    return token;
  }

  /// A phone with a bad connection must not leave the app waiting for ever.
  static const _patience = Duration(seconds: 20);

  @override
  bool get isRemote => true;

  @override
  AccountSnapshot? get preview => null;

  @override
  MatchingApi get matching => this;

  /// Turns every failure into a [BackendException] the screens understand.
  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(_patience);
    } on BackendException {
      rethrow;
    } on AuthRetryableFetchException catch (e) {
      throw BackendException(BackendProblem.offline, e.message);
    } on AuthException catch (e) {
      throw BackendException(BackendProblem.signInFailed, e.message);
    } on PostgrestException catch (e) {
      throw BackendException(BackendProblem.rejected, e.message);
    } on FunctionException catch (e) {
      throw BackendException(BackendProblem.rejected, '${e.details}');
    } catch (e) {
      // No connection, a timeout, or a reply that could not be read.
      throw BackendException(BackendProblem.offline, '$e');
    }
  }

  Future<AccountSnapshot?> _load() async {
    final results = await Future.wait<dynamic>([
      _client.rpc('my_account'),
      _client.rpc('my_calls'),
      _client.rpc('my_wallet_entries'),
      _client.rpc('my_blocks'),
      _client.rpc('my_favourites'),
    ]);
    return parseAccount(
      account: Map<String, dynamic>.from(results[0] as Map),
      calls: results[1] as List<dynamic>,
      walletEntries: results[2] as List<dynamic>,
      blocked: results[3] as List<dynamic>,
      favourites: results[4] as List<dynamic>,
    );
  }

  @override
  Future<AccountSnapshot?> restore() => _run(() async {
    // No saved sign-in means a new person. A failed lookup is never answered
    // by signing out: the sign-in is the only key to an anonymous account.
    if (_client.auth.currentSession == null) return null;
    return _load();
  });

  @override
  Future<AccountSnapshot> createAccount(SetupRequest request) async {
    final band = request.age.band;
    if (band == null) {
      throw const BackendException(BackendProblem.rejected, 'no age range');
    }
    final captcha = await _tokenForNewSignIn();
    return _run(() => _createAccount(request, band, captcha));
  }

  Future<AccountSnapshot> _createAccount(
    SetupRequest request,
    String band,
    String? captcha,
  ) async {
    if (_client.auth.currentSession == null) {
      await _client.auth.signInAnonymously(captchaToken: captcha);
    }
    // Safe to repeat: the server ignores a second call for the same person.
    await _client.rpc(
      'create_profile',
      params: {
        'p_display_name': request.name,
        'p_age_band': band,
        'p_adult': true,
        'p_terms_version': request.terms,
        'p_app_language': appLanguageCode(request.language),
      },
    );
    final snapshot = await _load();
    if (snapshot == null) {
      throw const BackendException(BackendProblem.rejected, 'no profile');
    }
    return snapshot;
  }

  @override
  Future<void> updateProfile({required String name, AgeRange? age}) => _run(
    () => _client.rpc(
      'update_profile',
      params: {'p_display_name': name, 'p_age_band': age?.band},
    ),
  );

  @override
  Future<void> savePreferences(ServerPreferences preferences) => _run(
    () => _client.rpc(
      'set_match_preferences',
      params: {
        'p_languages': [for (final l in preferences.languages) l.name],
        'p_talk_role': preferences.role.name,
        'p_accepted_moods': [for (final m in preferences.acceptedMoods) m.name],
        'p_advice_gives': [for (final t in preferences.adviceGives) t.name],
        'p_advice_takes': [for (final t in preferences.adviceTakes) t.name],
        'p_gender': preferences.gender.name,
      },
    ),
  );

  @override
  Future<void> saveAppLanguage(AppLanguage language) => _run(
    () => _client.rpc(
      'update_profile',
      params: {'p_app_language': appLanguageCode(language)},
    ),
  );

  @override
  Future<void> setFavourite(Peer peer, {required bool on}) => _run(
    () => _client.rpc(
      'set_favourite',
      params: {'target': peer.id, 'on_list': on},
    ),
  );

  @override
  Future<void> setBlocked(Peer peer, {required bool blocked}) => _run(
    () => _client.rpc(
      blocked ? 'block_user' : 'unblock_user',
      params: {'target': peer.id},
    ),
  );

  @override
  Future<void> report(Peer peer, ReportReason reason, {String? callId}) => _run(
    () => _client.rpc(
      'report_user',
      params: {
        'target': peer.id,
        'category': reportCategory(reason),
        'call': callId,
      },
    ),
  );

  @override
  Future<void> setDailyLimit(int paise) =>
      _run(() => _client.rpc('set_daily_limit', params: {'p_paise': paise}));

  @override
  Future<void> addTestCredit(int paise, {required String requestId}) => _run(
    () => _client.rpc(
      'add_test_credit',
      params: {'p_paise': paise, 'p_request': requestId},
    ),
  );

  @override
  Future<void> deleteAccount() => _run(() async {
    await _client.rpc('delete_my_account');
    _signingOut = true;
    try {
      await _client.auth.signOut();
    } finally {
      _signingOut = false;
    }
  });

  /// True while the app itself signs out, so that is not taken for a lost
  /// sign-in.
  bool _signingOut = false;

  @override
  Stream<void> get signInLost => _client.auth.onAuthStateChange
      .where((s) => s.event == AuthChangeEvent.signedOut && !_signingOut)
      .map((_) {});

  @override
  Future<String> makeRecoveryCode() => _run(() async {
    final code = await _client.rpc<dynamic>('make_recovery_code');
    if (code is! String) {
      throw const BackendException(BackendProblem.rejected, 'no code');
    }
    return code;
  });

  @override
  Future<AccountSnapshot> recoverAccount(String code) async {
    final String? captcha;
    try {
      captcha = await _tokenForNewSignIn();
    } on BackendException {
      throw const RecoveryException(RecoveryProblem.humanCheck);
    }
    final String refresh;
    try {
      refresh = await _askToRecover(code, captcha).timeout(_patience);
    } on RecoveryException {
      rethrow;
    } on FunctionException catch (e) {
      throw RecoveryException(recoveryProblemFor(e.status));
    } on AuthRetryableFetchException {
      throw const RecoveryException(RecoveryProblem.offline);
    } on AuthException {
      throw const RecoveryException(RecoveryProblem.failed);
    } catch (_) {
      throw const RecoveryException(RecoveryProblem.offline);
    }
    // The code still works, so a failure from here on can simply be retried.
    try {
      return await _run(() async {
        await _client.auth.setSession(refresh);
        final snapshot = await _load();
        if (snapshot == null) {
          throw const BackendException(BackendProblem.rejected, 'no profile');
        }
        return snapshot;
      });
    } on BackendException catch (e) {
      throw RecoveryException(
        e.problem == BackendProblem.offline
            ? RecoveryProblem.offline
            : RecoveryProblem.failed,
      );
    }
  }

  /// The function needs a sign-in to count wrong tries, so a new phone signs
  /// in anonymously first.
  Future<String> _askToRecover(String code, String? captcha) async {
    if (_client.auth.currentSession == null) {
      await _client.auth.signInAnonymously(captchaToken: captcha);
    }
    final reply = await _client.functions.invoke(
      'recover-account',
      body: {'code': code},
    );
    final data = reply.data;
    final refresh = data is Map ? data['refresh_token'] : null;
    if (refresh is! String) {
      throw const RecoveryException(RecoveryProblem.failed);
    }
    return refresh;
  }

  // --------------------------------------------------------------- Matching

  @override
  Future<LiveState> sync() => _run(() async {
    final reply = await _client.rpc<dynamic>('sync_matching');
    return parseLive(Map<String, dynamic>.from(reply as Map));
  });

  @override
  Future<void> setOnline(bool online) =>
      _run(() => _client.rpc('set_presence', params: {'go_online': online}));

  @override
  Future<void> startSearch(MatchRequest request) =>
      _run(() => _client.rpc('start_search', params: searchParams(request)));

  @override
  Future<void> cancelSearch() => _run(() => _client.rpc('cancel_search'));

  @override
  Future<bool> callFavourite(Peer peer) => _run(() async {
    final id = await _client.rpc<dynamic>(
      'call_favourite',
      params: {'target': peer.id},
    );
    return id != null;
  });

  @override
  Future<bool> respond(String requestId, {required bool accept}) =>
      _run(() async {
        final call = await _client.rpc<dynamic>(
          'respond_to_request',
          params: {'req': requestId, 'accept': accept},
        );
        return call != null;
      });

  @override
  Future<void> endCall(String callId) =>
      _run(() => _client.rpc('end_call', params: {'call': callId}));

  @override
  Future<Map<String, PeerState>> favouriteStates() => _run(() async {
    final rows = await _client.rpc<dynamic>('my_favourite_states');
    return parsePeerStates(rows as List<dynamic>);
  });

  @override
  Future<void> registerPush(String token) => _run(
    () => _client.rpc('register_push_device', params: {'p_token': token}),
  );

  // ------------------------------------------------------------------ Voice

  @override
  Future<IceConfig> iceServers(String callId) => _run(
    () => loadIceConfig(
      () => _client.rpc<dynamic>('ice_servers', params: {'call': callId}),
      () async {
        final reply = await _client.functions.invoke(
          'call-servers',
          body: {'call': callId},
        );
        return reply.data;
      },
    ),
  );

  @override
  Future<void> sendSignal(String callId, OutgoingSignal signal) => _run(
    () => _client.rpc(
      'send_signal',
      params: {
        'call': callId,
        'kind': signal.kind.name,
        'payload': signal.payload,
      },
    ),
  );

  @override
  Future<List<Signal>> pollSignals(String callId, {required int after}) =>
      _run(() async {
        final rows = await _client.rpc<dynamic>(
          'poll_signals',
          params: {'call': callId, 'after_id': after},
        );
        return parseSignals(rows as List<dynamic>);
      });

  @override
  Future<void> reportAudio(
    String callId, {
    required int sent,
    required int received,
  }) => _run(
    () => _client.rpc(
      'report_audio',
      params: {'call': callId, 'sent': sent, 'received': received},
    ),
  );

  @override
  Future<void> reportMedia(String callId, MediaState state) => _run(
    () => _client.rpc(
      'report_media',
      params: {'call': callId, 'state': state.name},
    ),
  );
}
