import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/parent_gate/parent_gate_cubit.dart';

void main() {
  late DateTime now;
  late ParentGateCubit cubit;

  setUp(() {
    now = DateTime(2026, 11, 28, 10);
    cubit = ParentGateCubit(random: Random(7), clock: () => now, startTimer: false);
  });

  tearDown(() => cubit.close());

  void enter(List<int> digits) => digits.forEach(cubit.press);

  List<int> wrongCode() {
    final c = cubit.state.challenge;
    return [c[1], c[0], c[2]];
  }

  test('challenge is three distinct digits from 1–9', () {
    final c = cubit.state.challenge;
    expect(c, hasLength(3));
    expect(c.toSet(), hasLength(3));
    expect(c.every((d) => d >= 1 && d <= 9), isTrue);
  });

  test('correct code unlocks', () {
    enter(cubit.state.challenge);
    expect(cubit.state.status, GateStatus.unlocked);
  });

  test('wrong code counts a failure and draws a new challenge', () {
    final before = cubit.state.challenge;
    enter(wrongCode());
    expect(cubit.state.status, GateStatus.wrong);
    expect(cubit.state.triesLeft, 2);
    expect(cubit.state.entered, isEmpty);
    expect(cubit.state.challenge, isNot(equals(before)));
  });

  test('backspace removes the last digit', () {
    cubit
      ..press(cubit.state.challenge.first)
      ..backspace();
    expect(cubit.state.entered, isEmpty);
  });

  test('three failures lock the gate, then it reopens after the lockout', () {
    for (var i = 0; i < ParentGateCubit.maxFailures; i++) {
      enter(wrongCode());
    }
    expect(cubit.state.status, GateStatus.lockedOut);
    expect(cubit.state.secondsLeft, ParentGateCubit.lockout.inSeconds);

    // Input is ignored while locked.
    enter(cubit.state.challenge);
    expect(cubit.state.status, GateStatus.lockedOut);

    now = now.add(const Duration(seconds: 10));
    cubit.tick();
    expect(cubit.state.secondsLeft, 20);

    now = now.add(ParentGateCubit.lockout);
    cubit.tick();
    expect(cubit.state.status, GateStatus.entering);
    expect(cubit.state.failures, 0);
  });
}
