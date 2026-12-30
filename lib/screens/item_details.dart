import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/reminders.dart';
import '../data/store.dart';
import '../notify/reminders.dart';
import '../theme.dart';
import '../ui/bill.dart';
import '../ui/controls.dart';
import '../three_d/paint.dart';
import '../ui/object_view.dart';
import '../ui/pick.dart';
import 'add_item.dart';
import 'policy_details.dart';
import 'policy_form.dart';

class ItemDetailsScreen extends StatefulWidget {
  const ItemDetailsScreen({super.key, required this.store, required this.id});
  final Store store;
  final int id;

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  int? _warranty;
  Item? _last;

  /// The warranty that matters most: the soonest still running, else the last one.
  Warranty? _first(Item item, DateTime today) {
    if (item.warranties.isEmpty) return null;
    final sorted = [...item.warranties]..sort((a, b) => a.expiresOn.compareTo(b.expiresOn));
    return sorted.firstWhere((w) => !w.expiresOn.isBefore(today), orElse: () => sorted.last);
  }

  Future<void> _delete(Item item) async {
    final insured = widget.store.policiesFor(item.id!).isNotEmpty;
    final gone = item.bill == null ? 'Its warranties and reminders go too.' : 'Its warranties, reminders and bill photo go too.';
    final yes = await confirmDelete(
      context,
      title: 'Delete ${item.name}?',
      message: '$gone This can\'t be undone.${insured ? ' Its insurance stays in Papers.' : ''}',
    );
    if (!yes || !mounted) return;
    Navigator.of(context).pop();
    await widget.store.delete(widget.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          // while the screen slides away after deleting, keep showing what was there
          final item = widget.store.byId(widget.id) ?? _last;
          if (item == null) return const Scaffold();
          _last = item;
          return _page(context, item);
        },
      );

  Widget _page(BuildContext context, Item item) {
    final accent = Theme.of(context).colorScheme.primary;
    final today = widget.store.today;
    final picked = item.warranties.where((w) => w.id == _warranty).firstOrNull ?? _first(item, today);
    final facts = [if (item.shop.isNotEmpty) item.shop, if (item.amount != null) formatAmount(item.amount!), formatDay(item.boughtOn)];

    return ScreenPage(
      header: ScreenHeader(title: item.name, subtitle: facts.join(', ')),
      footer: Row(children: [
        Expanded(flex: 10, child: PillButton(label: 'Delete', primary: false, onTap: () => _delete(item))),
        const SizedBox(width: 12),
        Expanded(
          flex: 22,
          child: PillButton(
            label: 'Edit',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<bool>(builder: (_) => ItemFormScreen(store: widget.store, item: item.copy())),
            ),
          ),
        ),
      ]),
      child: ListView(padding: EdgeInsets.zero, children: [
        const SizedBox(height: 4),
        TurnTable(item: item, warranty: picked, today: today, accent: accent),
        Center(
          child: Text(
            item.warranties.length > 1 ? 'Drag to turn. Tap a warranty to see what it covers' : 'Drag to turn',
            style: body(12, color: grey),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
          child: LayoutBuilder(builder: (context, limits) {
            final one = item.warranties.length == 1;
            final width = one ? limits.maxWidth : (limits.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final w in item.warranties)
                SizedBox(width: width, child: _card(item, w, w == picked, today)),
            ]);
          }),
        ),
        if (picked != null) Padding(padding: const EdgeInsets.fromLTRB(24, 14, 24, 0), child: _about(context, item, picked, today)),
        Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 0), child: _bill(context, item)),
        Padding(padding: const EdgeInsets.fromLTRB(24, 10, 24, 16), child: _insurance(context, item, today)),
      ]),
    );
  }

  /// The bill at hand for a claim, or a place to put it.
  Widget _bill(BuildContext context, Item item) {
    final file = widget.store.billFile(item);
    final has = file != null;
    return Pressable(
      label: has ? 'Bill photo. Open' : 'Add bill photo',
      scale: .98,
      onTap: () async {
        if (has) {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BillScreen(store: widget.store, id: item.id!)));
          return;
        }
        final choice = await chooseBill(context, widget.store, note: PickNote.item(item.id!));
        if (choice?.path != null) await widget.store.setBill(item.id!, choice!.path);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: ShapeDecoration(shape: squircle(rPill, side: line(has ? .32 : .2))),
        child: Row(children: [
          if (has)
            BillThumb(file)
          else
            Container(
              width: 56,
              height: 56,
              decoration: ShapeDecoration(color: panel, shape: squircle(rField)),
              child: const Icon(Icons.photo_camera_outlined, size: 20),
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(has ? 'Bill photo' : 'Add bill photo', style: body(15, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(has ? 'Open it or share it for a claim' : 'Keep it here before the print fades', style: body(13, color: grey)),
            ]),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: grey),
        ]),
      ),
    );
  }

  /// The policies on this item, and a way to add one.
  Widget _insurance(BuildContext context, Item item, DateTime today) {
    final accent = Theme.of(context).colorScheme.primary;
    void push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    final kind = item.kind == ItemKind.car || item.kind == ItemKind.scooter ? PolicyKind.vehicle : PolicyKind.device;
    final policies = widget.store.policiesFor(item.id!);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in policies)
        () {
          final state = p.stateOn(today);
          // two of one kind on an item are told apart by who they are with
          final twins = policies.where((x) => x.kind == p.kind).length > 1;
          final title = twins && p.insurer.isNotEmpty ? '${p.kind.label}, ${p.insurer}' : p.name;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Pressable(
              label: '${p.name}, ${state.verdict}. Open',
              scale: .98,
              onTap: () => push(PolicyDetailsScreen(store: widget.store, id: p.id!)),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: ShapeDecoration(shape: squircle(rPill, side: line(.32))),
                child: Row(children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(color: panel, shape: squircle(rField)),
                    child: Portrait(p.model,
                        size: const Size(40, 44), colour: state.status == Status.expiring ? rgbOf(accent) : plainColour),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(state.verdict,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: body(13, color: state.status == Status.expiring ? accent : grey)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_rounded, color: grey),
                ]),
              ),
            ),
          );
        }(),
      Pressable(
        label: 'Add insurance for this item',
        onTap: () => push(PolicyFormScreen(store: widget.store, itemId: item.id, kind: kind)),
        child: SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(policies.isEmpty ? '+ Add insurance for this item' : '+ Add another policy',
                style: body(14, weight: FontWeight.w700)),
          ),
        ),
      ),
    ]);
  }

  Widget _card(Item item, Warranty w, bool on, DateTime today) {
    final over = w.expiresOn.isBefore(today);
    final length = lengthWords(item.boughtOn, w.expiresOn);
    final left = leftShort(today, w.expiresOn);
    final under = over ? '$length, now over' : 'left of $length';
    final ink = on ? black : white, soft = on ? const Color(0xFF5C5C5C) : grey;
    return Pressable(
      label: '${w.label}, $left, $under',
      selected: on,
      onTap: () => setState(() => _warranty = w.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(16),
        decoration: ShapeDecoration(color: on ? white : black, shape: squircle(rPill, side: on ? white : line(.32))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, weight: FontWeight.w500, color: soft)),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(left, style: display(30, color: ink))),
          ),
          const SizedBox(height: 4),
          Text(under, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, color: soft)),
        ]),
      ),
    );
  }

  Widget _about(BuildContext context, Item item, Warranty w, DateTime today) {
    final over = w.expiresOn.isBefore(today);
    final String first, second;
    if (over) {
      final ago = daysBetween(w.expiresOn, today);
      first = 'Ended ${formatDay(w.expiresOn)}, ${plural(ago, 'day')} ago';
      final still = item.warranties.where((x) => !x.expiresOn.isBefore(today)).firstOrNull;
      second = still == null ? 'Nothing on this item is covered now' : 'The ${still.label.toLowerCase()} is still covered';
    } else {
      first = 'Covered until ${formatDay(w.expiresOn)}';
      final coming = comingFor(w, widget.store.now);
      second = coming.isEmpty ? 'No reminder left before it ends' : 'Next reminder on ${formatDay(coming.first)}, around $remindHour am';
    }
    final reminders = RemindersScope.of(context);
    final blocked = !over && reminders?.allowed == false && comingFor(w, widget.store.now).isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(first, style: body(13, height: 1.6)),
      Text(second, style: body(13, color: grey, height: 1.6)),
      if (blocked)
        Pressable(
          label: 'Notifications are off. Turn on',
          onTap: reminders!.turnOn,
          child: SizedBox(
            height: 44,
            child: Row(children: [
              Flexible(child: Text('Notifications are off.', style: body(13, color: Theme.of(context).colorScheme.primary))),
              const SizedBox(width: 8),
              Text('Turn on', style: body(13, weight: FontWeight.w700)),
            ]),
          ),
        ),
    ]);
  }
}
