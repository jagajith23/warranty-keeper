/// Dates, lengths and the words the app uses for them. Everything works on calendar days.
library;

import 'models.dart';

/// An item is "ending soon" when a warranty on it has this many days or fewer left.
const soonDays = 30;

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// The same day [months] later, kept inside that month (31 Aug + 6 months is 28 Feb).
DateTime addMonths(DateTime from, int months) {
  final total = from.month - 1 + months;
  final year = from.year + (total / 12).floor();
  final month = total % 12 + 1;
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, from.day < last ? from.day : last);
}

/// Whole calendar days from [from] to [to]; safe across clock changes.
int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

/// Whole months that fit between two days, and the days left over.
({int months, int days}) spanBetween(DateTime from, DateTime to) {
  var months = (to.year - from.year) * 12 + to.month - from.month;
  if (addMonths(from, months).isAfter(dayOf(to))) months -= 1;
  if (months < 0) months = 0;
  return (months: months, days: daysBetween(addMonths(from, months), to));
}

const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

String shortMonth(int month) => _short[month - 1];

String formatDay(DateTime d) => '${d.day} ${_short[d.month - 1]} ${d.year}';

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

/// "1 year 6 months", "3 months", "12 days".
String lengthWords(DateTime from, DateTime to) {
  final span = spanBetween(from, to);
  final years = span.months ~/ 12;
  final months = span.months % 12;
  final parts = [
    if (years > 0) plural(years, 'year'),
    if (months > 0) plural(months, 'month'),
    if (span.days > 0) plural(span.days, 'day'),
  ];
  return parts.isEmpty ? '0 days' : parts.join(' ');
}

/// What is left of a warranty, short enough to be shown large.
String leftShort(DateTime today, DateTime end) {
  final days = daysBetween(today, end);
  if (days < 0) return 'Lapsed';
  if (days == 0) return 'Last day';
  if (days < 100) return plural(days, 'day');
  final months = spanBetween(today, end).months;
  if (months < 12) return plural(months, 'month');
  final years = months ~/ 12;
  final rest = months % 12;
  return rest == 0 ? plural(years, 'year') : '${years}y ${rest}m';
}

/// ₹8,40,000: Indian grouping, paise only when there are any.
String formatAmount(double amount) {
  final whole = amount.truncate();
  final paise = ((amount - whole).abs() * 100).round();
  var digits = whole.abs().toString();
  if (digits.length > 3) {
    var head = digits.substring(0, digits.length - 3);
    final tail = digits.substring(digits.length - 3);
    final groups = <String>[];
    while (head.length > 2) {
      groups.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    groups.insert(0, head);
    digits = '${groups.join(',')},$tail';
  }
  final rest = paise == 0 ? '' : '.${paise.toString().padLeft(2, '0')}';
  return '${whole < 0 ? '-' : ''}₹$digits$rest';
}

enum Status { expiring, active, expired }

/// Where an item stands on a given day.
class ItemState {
  ItemState._(this.status, this.nextEnd, this.lastEnd, this.daysLeft, this.verdict);

  final Status status;

  /// The first end date still ahead, if anything is still covered.
  final DateTime? nextEnd;

  /// The latest end date of all, covered or not.
  final DateTime lastEnd;

  /// Days until [nextEnd].
  final int? daysLeft;

  final String verdict;

  /// Where a policy stands. It has one end date, so it is insured or it is not.
  static ItemState ofPolicy(Policy policy, DateTime today) {
    final now = dayOf(today);
    final end = dayOf(policy.endsOn);
    if (end.isBefore(now)) return ItemState._(Status.expired, null, end, null, 'Policy ended');
    final days = daysBetween(now, end);
    final soon = days <= soonDays;
    final verdict = !soon ? 'Insured' : (days == 0 ? 'Last day of cover' : 'Insured for ${plural(days, 'more day')}');
    return ItemState._(soon ? Status.expiring : Status.active, end, end, days, verdict);
  }

  static ItemState of(Item item, DateTime today) {
    final now = dayOf(today);
    final all = item.warranties;
    if (all.isEmpty) {
      return ItemState._(Status.expired, null, dayOf(item.boughtOn), null, 'No warranty added');
    }
    final live = [for (final w in all) if (!w.expiresOn.isBefore(now)) w]
      ..sort((a, b) => a.expiresOn.compareTo(b.expiresOn));
    final last = all.map((w) => w.expiresOn).reduce((a, b) => a.isAfter(b) ? a : b);
    if (live.isEmpty) return ItemState._(Status.expired, null, last, null, 'Not covered');

    final next = live.first;
    final days = daysBetween(now, next.expiresOn);
    final soon = days <= soonDays;
    final someLapsed = live.length < all.length;
    final String verdict;
    if (soon) {
      final what = all.length == 1 ? 'Covered' : '${next.label} covered';
      verdict = days == 0 ? 'Last day of cover' : '$what for ${plural(days, 'more day')}';
    } else if (someLapsed && live.length == 1) {
      verdict = 'Only the ${live.first.label.toLowerCase()} is covered';
    } else if (someLapsed) {
      verdict = 'Partly covered';
    } else {
      verdict = 'Covered';
    }
    return ItemState._(soon ? Status.expiring : Status.active, next.expiresOn, last, days, verdict);
  }
}

/// Soonest expiry first; lapsed items last, the most recently lapsed on top.
/// The name offered for a new item: "Phone", then "Phone 2" once there is a Phone.
String freshName(String base, Iterable<Item> items) {
  final taken = {for (final i in items) i.name.trim().toLowerCase()};
  var name = base;
  for (var n = 2; taken.contains(name.toLowerCase()); n++) {
    name = '$base $n';
  }
  return name;
}

/// The name of [item] among others of its [group]. Two with one name get the month they were bought.
String tellApart(Item item, List<Item> group) {
  String dated(Item i) => '${i.name}, ${formatDay(i.boughtOn).split(' ').skip(1).join(' ')}';
  final same = [for (final i in group) if (i.name.toLowerCase() == item.name.toLowerCase()) i];
  if (same.length < 2) return item.name;
  final twins = [for (final i in same) if (dated(i).toLowerCase() == dated(item).toLowerCase()) i]
    ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
  return twins.length < 2 ? dated(item) : '${dated(item)} (${twins.indexWhere((i) => i.id == item.id) + 1})';
}

List<Item> byExpiry(Iterable<Item> items, DateTime today) {
  final states = {for (final i in items) i: ItemState.of(i, today)};
  return items.toList()..sort((a, b) => soonestFirst(states[a]!, a.name, states[b]!, b.name));
}

List<Policy> policiesByExpiry(Iterable<Policy> policies, DateTime today) {
  final states = {for (final p in policies) p: ItemState.ofPolicy(p, today)};
  return policies.toList()..sort((a, b) => soonestFirst(states[a]!, a.insurer, states[b]!, b.insurer));
}

/// The order of the lists: by what ends next, with what has ended at the foot.
int soonestFirst(ItemState x, String xName, ItemState y, String yName) {
  final xOver = x.status == Status.expired, yOver = y.status == Status.expired;
  if (xOver != yOver) return xOver ? 1 : -1;
  final order = xOver ? y.lastEnd.compareTo(x.lastEnd) : x.nextEnd!.compareTo(y.nextEnd!);
  return order != 0 ? order : xName.toLowerCase().compareTo(yName.toLowerCase());
}

/// The last day of a year of cover that starts on [start].
DateTime yearFrom(DateTime start) => termEnd(start, 12);

/// The last day of [months] of cover that starts on [start].
DateTime termEnd(DateTime start, int months) {
  final next = addMonths(start, months);
  return DateTime(next.year, next.month, next.day - 1);
}

/// The dates offered when a policy is renewed: the same length again, from the day after
/// it ends, or from today if it has already lapsed.
({DateTime start, DateTime end}) renewalOf(Policy policy, DateTime today) {
  final old = policy.endsOn;
  final after = DateTime(old.year, old.month, old.day + 1);
  final length = spanBetween(policy.startsOn, after).months;
  final start = old.isBefore(dayOf(today)) ? dayOf(today) : after;
  return (start: start, end: termEnd(start, length < 1 ? 12 : length));
}

/// The name of [policy] among others of its [group]: the insurer, with the month it ends if need be.
String tellPoliciesApart(Policy policy, List<Policy> group) {
  String named(Policy p) => p.insurer.trim().isEmpty ? p.kind.label : p.insurer.trim();
  String dated(Policy p) => '${named(p)}, ${formatDay(p.endsOn).split(' ').skip(1).join(' ')}';
  final same = [for (final p in group) if (named(p).toLowerCase() == named(policy).toLowerCase()) p];
  if (same.length < 2) return named(policy);
  final twins = [for (final p in same) if (dated(p).toLowerCase() == dated(policy).toLowerCase()) p]
    ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
  return twins.length < 2 ? dated(policy) : '${dated(policy)} (${twins.indexWhere((p) => p.id == policy.id) + 1})';
}
