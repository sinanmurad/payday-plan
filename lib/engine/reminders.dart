import 'day.dart';
import 'planner.dart';

enum ReminderKind { payday, paydayHold, shortSoon, checkIn }

class Reminder {
  const Reminder(this.kind, this.date);
  final ReminderKind kind;
  final Day date;
}

/// Plandan hangi gün ne hatırlatılacağı. Bugün ve öncesi üretilmez.
List<Reminder> remindersFor(Plan plan) {
  final result = <Reminder>[];
  void add(ReminderKind kind, Day date) {
    final twice = result.any((r) => r.kind == kind && r.date == date);
    if (date > plan.today && !twice) result.add(Reminder(kind, date));
  }

  for (final p in plan.periods.skip(1)) {
    add(
      p.held > 0 ? ReminderKind.paydayHold : ReminderKind.payday,
      p.start,
    );
  }
  for (final p in plan.openGaps) {
    final unpaid = p.unpaidBills;
    final due = unpaid.isEmpty ? p.start : unpaid.first.date;
    final weekBefore = due.addDays(-7);
    // Bir haftadan az kaldıysa yarın hatırlat; vade geçtiyse hiç hatırlatma.
    final date =
        weekBefore > plan.today ? weekBefore : plan.today.addDays(1);
    if (date <= due) add(ReminderKind.shortSoon, date);
  }
  // Bakiye kontrolü: son kontrolden 4 ve 8 gün sonra; maaş gününe denk gelmez.
  for (final n in const [4, 8]) {
    final date = plan.input.asOf.addDays(n);
    if (date < plan.nextPayday && !result.any((r) => r.date == date)) {
      add(ReminderKind.checkIn, date);
    }
  }
  result.sort((a, b) => a.date.compareTo(b.date));
  // iOS bekleyen bildirimi 64 ile sınırlar.
  return result.take(30).toList();
}
