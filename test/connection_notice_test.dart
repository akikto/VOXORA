import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

import 'backend_test.dart' show FakeBackend;
import 'matching_test.dart' show FakeMatching, pass;

/// A server whose poll can be made to fail in different ways.
class SometimesFailing extends FakeMatching {
  BackendException? syncFailure;

  @override
  Future<LiveState> sync() async {
    final failure = syncFailure;
    if (failure != null) throw failure;
    return super.sync();
  }
}

Future<(AppState, SometimesFailing)> opened() async {
  final server = SometimesFailing();
  final backend = FakeBackend(
    saved: const AccountSnapshot(name: 'নদী', balancePaise: 10000),
    matching: server,
  );
  final state = AppState(backend: backend);
  await state.start();
  await pumpEventQueue();
  return (state, server);
}

void main() {
  test('a server that says no is not blamed on the internet', () async {
    final (state, server) = await opened();
    server.syncFailure = const BackendException(
      BackendProblem.rejected,
      'function public.sync_matching() does not exist',
    );
    await pass(state, 70);
    expect(state.connectionLost, isTrue);
    expect(state.serverRefusing, isTrue);
    expect(state.connectionDetail, contains('sync_matching'));
    expect(state.connectionDetail, startsWith('rejected: '));
  });

  test('no internet is still said to be no internet', () async {
    final (state, server) = await opened();
    server.syncFailure = const BackendException(
      BackendProblem.offline,
      'SocketException',
    );
    await pass(state, 70);
    expect(state.connectionLost, isTrue);
    expect(state.serverRefusing, isFalse);
    expect(state.connectionDetail, startsWith('offline: '));
  });

  test('one missed poll says nothing, and a good poll clears it', () async {
    final (state, server) = await opened();
    server.syncFailure = const BackendException(BackendProblem.offline);
    await pass(state, 35);
    expect(state.connectionLost, isFalse);
    expect(state.connectionDetail, isNull);

    await pass(state, 35);
    expect(state.connectionLost, isTrue);

    server.syncFailure = null;
    await pass(state, 35);
    expect(state.connectionLost, isFalse);
    expect(state.serverRefusing, isFalse);
    expect(state.connectionDetail, isNull);
  });

  test('a long server message is cut short', () async {
    final (state, server) = await opened();
    server.syncFailure = BackendException(
      BackendProblem.rejected,
      'x' * 500,
    );
    await pass(state, 70);
    expect(state.connectionDetail!.length, lessThan(230));
  });

  test('without a detail the kind of problem is shown', () async {
    final (state, server) = await opened();
    server.syncFailure = const BackendException(BackendProblem.rejected);
    await pass(state, 70);
    expect(state.connectionDetail, 'rejected');
  });
}
