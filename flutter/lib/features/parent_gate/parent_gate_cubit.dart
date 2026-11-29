import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum GateStatus { entering, wrong, unlocked, lockedOut }

class ParentGateState extends Equatable {
  const ParentGateState({
    required this.challenge,
    this.entered = const [],
    this.failures = 0,
    this.status = GateStatus.entering,
    this.lockedUntil,
    this.secondsLeft = 0,
  });

  /// Three distinct digits the adult must tap in order (read as words).
  final List<int> challenge;
  final List<int> entered;
  final int failures;
  final GateStatus status;
  final DateTime? lockedUntil;
  final int secondsLeft;

  int get triesLeft => ParentGateCubit.maxFailures - failures;

  ParentGateState copyWith({
    List<int>? challenge,
    List<int>? entered,
    int? failures,
    GateStatus? status,
    DateTime? lockedUntil,
    bool clearLock = false,
    int? secondsLeft,
  }) => ParentGateState(
    challenge: challenge ?? this.challenge,
    entered: entered ?? this.entered,
    failures: failures ?? this.failures,
    status: status ?? this.status,
    lockedUntil: clearLock ? null : lockedUntil ?? this.lockedUntil,
    secondsLeft: secondsLeft ?? this.secondsLeft,
  );

  @override
  List<Object?> get props => [challenge, entered, failures, status, lockedUntil, secondsLeft];
}

/// Adult verification before the parent area (Google Play Families policy).
///
/// Three wrong codes lock the gate for [lockout]; a new code is drawn after
/// every failure so it cannot be brute-forced by tapping patterns.
class ParentGateCubit extends Cubit<ParentGateState> {
  ParentGateCubit({Random? random, DateTime Function()? clock, this._startTimer = true})
    : _random = random ?? Random.secure(),
      _clock = clock ?? DateTime.now,
      super(ParentGateState(challenge: _draw(random ?? Random.secure())));

  static const maxFailures = 3;
  static const codeLength = 3;
  static const lockout = Duration(seconds: 30);

  final Random _random;
  final DateTime Function() _clock;
  final bool _startTimer;
  Timer? _timer;

  static List<int> _draw(Random random) {
    final digits = List<int>.generate(9, (i) => i + 1)..shuffle(random);
    return digits.take(codeLength).toList();
  }

  void press(int digit) {
    if (state.status == GateStatus.unlocked || state.status == GateStatus.lockedOut) return;
    final entered = [...state.entered, digit];
    if (entered.length < codeLength) {
      emit(state.copyWith(entered: entered, status: GateStatus.entering));
      return;
    }
    if (_listEquals(entered, state.challenge)) {
      emit(state.copyWith(entered: entered, status: GateStatus.unlocked));
      return;
    }
    final failures = state.failures + 1;
    if (failures >= maxFailures) {
      final until = _clock().add(lockout);
      emit(
        state.copyWith(
          entered: const [],
          failures: failures,
          status: GateStatus.lockedOut,
          lockedUntil: until,
          secondsLeft: lockout.inSeconds,
        ),
      );
      if (_startTimer) _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
      return;
    }
    emit(
      state.copyWith(
        entered: const [],
        failures: failures,
        status: GateStatus.wrong,
        challenge: _draw(_random),
      ),
    );
  }

  void backspace() {
    if (state.entered.isEmpty || state.status == GateStatus.lockedOut || state.status == GateStatus.unlocked) return;
    emit(state.copyWith(entered: state.entered.sublist(0, state.entered.length - 1), status: GateStatus.entering));
  }

  /// Advances the lockout countdown; called every second while locked.
  void tick() {
    final until = state.lockedUntil;
    if (state.status != GateStatus.lockedOut || until == null) return;
    final left = until.difference(_clock()).inMilliseconds;
    if (left <= 0) {
      _timer?.cancel();
      emit(ParentGateState(challenge: _draw(_random)));
    } else {
      emit(state.copyWith(secondsLeft: (left / 1000).ceil()));
    }
  }

  static bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
