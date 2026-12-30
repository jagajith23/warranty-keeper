import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../three_d/paint.dart';
import '../ui/controls.dart';
import '../ui/object_view.dart';
import 'item_details.dart';
import 'policy_details.dart';

/// Every item, soonest to end first, with search.
class AllItemsScreen extends StatefulWidget {
  const AllItemsScreen({super.key, required this.store, this.room});
  final Store store;

  /// Only this room's items.
  final Room? room;

  @override
  State<AllItemsScreen> createState() => _AllItemsScreenState();
}

class _AllItemsScreenState extends State<AllItemsScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.store, _query]),
          builder: (context, _) {
            final store = widget.store;
            final today = store.today;
            final q = _query.text.trim().toLowerCase();
            final items = [
              for (final i in store.sorted())
                if ((widget.room == null || i.room == widget.room) && (q.isEmpty || i.matches(q))) i
            ];
            // one room's list is its items; the whole list has the policies too
            final policies = [
              if (widget.room == null)
                for (final p in store.sortedPolicies())
                  if (q.isEmpty || p.matches(q, item: _itemName(p))) p
            ];
            final rows = <({ItemState state, String name, Widget row})>[
              for (final i in items) (state: i.stateOn(today), name: i.name, row: _row(i, i.stateOn(today), accent)),
              for (final p in policies) (state: p.stateOn(today), name: p.name, row: _policyRow(p, p.stateOn(today), accent)),
            ]..sort((a, b) => soonestFirst(a.state, a.name, b.state, b.name));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Row(children: [
                  TileButton(
                    size: 48,
                    label: 'Back',
                    icon: const Icon(Icons.chevron_left_rounded, size: 26),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _field()),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Text(
                  q.isNotEmpty
                      ? '${rows.length} ${rows.length == 1 ? 'match' : 'matches'}'
                      : widget.room == null
                          ? 'Soonest to end first'
                          : '${widget.room!.label}, soonest to end first',
                  style: body(13, weight: FontWeight.w500, color: grey),
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          store.items.isEmpty && store.policies.isEmpty
                              ? 'Nothing here yet. Add your first item from Home.'
                              : 'Nothing by that name.',
                          style: body(15, color: grey),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        itemCount: rows.length,
                        itemBuilder: (context, n) => rows[n].row,
                      ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  String _itemName(Policy p) => p.itemId == null ? '' : widget.store.byId(p.itemId!)?.name ?? '';

  Widget _field() => Container(
        height: 48,
        padding: const EdgeInsets.only(left: 14),
        decoration: ShapeDecoration(color: panel, shape: squircle(rTile, side: line(.24))),
        child: Row(children: [
          const Icon(Icons.search_rounded, size: 19, color: white),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _query,
              autofocus: widget.room == null && widget.store.items.isNotEmpty,
              style: body(16, weight: FontWeight.w500),
              decoration: InputDecoration.collapsed(hintText: 'Try fridge, AC or mixie', hintStyle: body(16, color: grey)),
            ),
          ),
          if (_query.text.isNotEmpty)
            Pressable(
              label: 'Clear',
              onTap: _query.clear,
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.close_rounded, size: 18)),
            ),
        ]),
      );

  static String _status(ItemState s) => switch (s.status) {
        Status.expired => 'Not covered',
        Status.expiring => s.daysLeft == 0 ? 'Last day' : '${plural(s.daysLeft!, 'day')} left',
        Status.active => s.verdict.startsWith('Only') || s.verdict.startsWith('Partly') ? 'Partly covered' : 'Covered',
      };

  Widget _row(Item item, ItemState state, Color accent) => _line(
        name: item.name,
        when: state.nextEnd != null ? 'Until ${formatDay(state.nextEnd!)}' : 'Ended ${formatDay(state.lastEnd)}',
        status: _status(state),
        state: state,
        model: item.kind.model,
        accent: accent,
        open: () => ItemDetailsScreen(store: widget.store, id: item.id!),
      );

  Widget _policyRow(Policy policy, ItemState state, Color accent) => _line(
        name: policy.name,
        // the date first, so that a long insurer's name never pushes it off
        when: [
          '${state.status == Status.expired ? 'Ended' : 'Until'} ${formatDay(policy.endsOn)}',
          if (policy.insurer.isNotEmpty) policy.insurer,
        ].join(', '),
        status: state.status == Status.active ? 'Insured' : (state.status == Status.expired ? 'Ended' : _status(state)),
        state: state,
        model: policy.model,
        accent: accent,
        open: () => PolicyDetailsScreen(store: widget.store, id: policy.id!),
      );

  Widget _line({
    required String name,
    required String when,
    required String status,
    required ItemState state,
    required String model,
    required Color accent,
    required Widget Function() open,
  }) {
    final tone = switch (state.status) { Status.expiring => accent, Status.active => white, Status.expired => grey };
    return Pressable(
      label: '$name, $status',
      scale: .98,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => open())),
      child: Container(
        height: 76,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line(.12)))),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: line(.27))),
            child: Portrait(
              model,
              size: const Size(34, 34),
              colour: state.status == Status.expiring ? rgbOf(accent) : plainColour,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, weight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(12, color: grey)),
            ]),
          ),
          const SizedBox(width: 10),
          Text(status, style: body(13, weight: FontWeight.w500, color: tone)),
        ]),
      ),
    );
  }
}
