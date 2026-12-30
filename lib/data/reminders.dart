/// Which notifications there should be, worked out from the items alone.
library;

import 'expiry.dart';
import 'models.dart';

/// The hour of the day reminders arrive.
const remindHour = 10;

/// Android limits how many alarms an app may hold, so only the soonest are set.
const mostReminders = 200;

class Reminder {
  const Reminder({required this.id, this.itemId, this.policyId, required this.at, required this.title, required this.body});

  /// The notification's id: the same reminder keeps the same one from run to run. Never 0.
  final int id;

  /// What it is about: one of the two.
  final int? itemId, policyId;

  /// What a tap should open: an item's id, or a policy's with a p in front.
  String get payload => policyId == null ? '$itemId' : 'p$policyId';
  final DateTime at;
  final String title;
  final String body;
}

/// The moment the reminder [days] before [end] is due.
DateTime remindAt(DateTime end, int days) => DateTime(end.year, end.month, end.day - days, remindHour);

/// When [w] will still send a reminder, soonest first. Days already past are skipped.
List<DateTime> comingFor(Warranty w, DateTime now) => comingOn(w.expiresOn, w.remindDays, now);

/// The same for any end date.
List<DateTime> comingOn(DateTime end, Iterable<int> days, DateTime now) =>
    [for (final d in days.toSet()) remindAt(end, d)].where((at) => at.isAfter(now)).toList()..sort();

/// Every reminder still to come, soonest first.
List<Reminder> planReminders(Iterable<Item> items, DateTime now, {Iterable<Policy> policies = const []}) {
  final all = <Reminder>[];
  final names = {for (final i in items) i.id: i.name};
  for (final policy in policies) {
    for (final days in policy.remindDays.toSet()) {
      final at = remindAt(policy.endsOn, days);
      if (!at.isAfter(now)) continue;
      all.add(Reminder(
        // the upper half of the ids, so that no warranty's reminder can share one
        id: 0x40000000 + (policy.id! * 4001 + days % 4001) % 0x3fffffff,
        policyId: policy.id!,
        at: at,
        title: '${names[policy.itemId] == null ? policy.kind.title : '${names[policy.itemId]} insurance'} ${_when(days)}',
        // never the policy number: this shows on the lock screen
        body: 'Renew by ${formatDay(policy.endsOn)}.${policy.insurer.isEmpty ? '' : ' With ${_stopped(policy.insurer)}'}',
      ));
    }
  }
  for (final item in items) {
    for (var n = 0; n < item.warranties.length; n++) {
      final w = item.warranties[n];
      for (final days in w.remindDays.toSet()) {
        final at = remindAt(w.expiresOn, days);
        if (!at.isAfter(now)) continue;
        all.add(Reminder(
          // fits in 31 bits for any number of items a person could own
          id: ((item.id! * 31 + n % 31) * 4001 + days % 4001) % 0x7fffffff,
          itemId: item.id!,
          at: at,
          title: _title(item, w, days),
          body: _body(item, w),
        ));
      }
    }
  }
  all.sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.id.compareTo(b.id));
  return all.length > mostReminders ? all.sublist(0, mostReminders) : all;
}

/// "Refrigerator: compressor warranty ends in 7 days".
String _title(Item item, Warranty w, int days) {
  final only = item.warranties.length == 1 && w.label.toLowerCase() == 'product';
  final what = only ? '${item.name} warranty' : '${item.name}: ${w.label.toLowerCase()} warranty';
  return '$what ${_when(days)}';
}

String _when(int days) => switch (days) { 0 => 'ends today', 1 => 'ends tomorrow', _ => 'ends in $days days' };

/// A name that ends a sentence, without doubling the stop in "Co.".
String _stopped(String name) => name.endsWith('.') ? name : '$name.';

String _body(Item item, Warranty w) {
  final shop = item.shop.isEmpty ? '' : ' Bought at ${_stopped(item.shop)}';
  return 'Covered until ${formatDay(w.expiresOn)}.$shop';
}
