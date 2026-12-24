import 'package:flutter_test/flutter_test.dart';
import 'package:palier/core/reminders/reminders_io.dart';

import 'samples.dart';

void main() {
  final day = DateTime(2026, 3, 10);

  test('an exercise is announced on the day it is due', () {
    final plan = planReminders(board([progression(dueOn: '2026-03-14')]), firstDay: day);
    expect(plan, hasLength(1));
    expect(plan.single.day, DateTime(2026, 3, 14));
    expect(plan.single.title, 'Lat pulldown: 62.5 kg');
    expect(plan.single.path, '/exercise/lat');
  });

  test('exercises due the same day share one notification', () {
    final plan = planReminders(board([progression(dueOn: '2026-03-14'), progression(id: 'face', name: 'Face pull', dueOn: '2026-03-14')]), firstDay: day);
    expect(plan, hasLength(1));
    expect(plan.single.title, '2 exercises to move up today');
    expect(plan.single.body, contains('Face pull 60 → 62.5 kg'));
    expect(plan.single.path, '/');
  });

  test('what is already due is announced on the first possible day', () {
    final plan = planReminders(board([progression(status: 'due', attention: true, dueOn: '2026-03-01')]), firstDay: day);
    expect(plan.single.day, day);
  });

  test('a snooze moves the reminder, muting removes it', () {
    final plan = planReminders(
      board([
        progression(status: 'due', attention: true, dueOn: '2026-03-01', snoozedUntil: '2026-03-17'),
        progression(id: 'muted', dueOn: '2026-03-12', muted: true),
      ]),
      firstDay: day,
    );
    expect(plan.single.day, DateTime(2026, 3, 17));
  });

  test('exercises given up weeks ago stay quiet', () {
    expect(planReminders(board([progression(status: 'comeback', dueOn: '2026-01-01')]), firstDay: day), isEmpty);
  });
}
