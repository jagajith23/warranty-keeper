import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../three_d/room.dart';
import '../ui/controls.dart';
import '../ui/pick.dart';
import 'add_item.dart';
import 'all_items.dart';
import 'backup.dart';
import 'item_details.dart';
import 'policy_details.dart';
import 'policy_form.dart';
import 'settings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});
  final Store store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late Room _room;
  final _picked = <Room, int>{};

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _room = _firstRoom();
    store.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  /// The room that needs attention first.
  Room _firstRoom() {
    final item = store.sorted().firstOrNull, policy = store.sortedPolicies().firstOrNull;
    final a = item?.stateOn(store.today), b = policy?.stateOn(store.today);
    final paperFirst = b != null && b.status != Status.expired && (a == null || soonestFirst(b, '', a, '') < 0);
    if (paperFirst) return Room.papers;
    return a != null && a.status != Status.expired ? item!.room : Room.kitchen;
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back on another day changes what is left.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  /// Show whatever was saved last where it stands.
  void _changed() {
    final item = store.justSaved == null ? null : store.byId(store.justSaved!);
    final policy = store.justSavedPolicy == null ? null : store.policyById(store.justSavedPolicy!);
    store.justSaved = null;
    store.justSavedPolicy = null;
    setState(() {
      if (item != null) {
        _room = item.room;
        _picked[item.room] = item.id!;
      }
      if (policy != null) {
        _room = Room.papers;
        _picked[Room.papers] = policy.id!;
      }
    });
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _addItem() => _push(AddItemScreen(store: store, room: _room));
  void _addPolicy() => _push(PolicyFormScreen(store: store));

  /// "+": an item or a policy, the likelier one for this room first.
  Future<void> _add() async {
    const item = ('item', 'Add an item'), policy = ('policy', 'Add insurance');
    final answer = await showChoiceSheet(context,
        title: 'Add to your list', choices: _room == Room.papers ? [policy, item] : [item, policy]);
    if (!mounted || answer == null) return;
    answer == 'item' ? _addItem() : _addPolicy();
  }

  void _open(Standing thing) => _push(thing is Policy
      ? PolicyDetailsScreen(store: store, id: thing.id!)
      : ItemDetailsScreen(store: store, id: thing.id!));

  void _go(Room room) => setState(() => _room = room);

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final today = store.today;
    final items = store.sorted();
    final policies = store.sortedPolicies();
    final papers = _room == Room.papers;
    final itemStates = {for (final i in items) i.id!: i.stateOn(today)};
    final policyStates = {for (final p in policies) p.id!: p.stateOn(today)};
    // ids are only unique among their own, and a room holds only one sort
    final states = papers ? policyStates : itemStates;
    final inRoom = [for (final i in items) if (i.room == _room) i];
    final List<Standing> here = papers ? policies : inRoom;
    final layout = papers
        ? (placed: layoutPapers(policies, prefer: _picked[_room]), more: const <Item>[])
        : layoutRoom(_room, inRoom, prefer: _picked[_room]);
    final shown = {for (final p in layout.placed) p.item.id};
    final selected = here.where((t) => t.id == _picked[_room]).firstOrNull ?? here.where((t) => shown.contains(t.id)).firstOrNull;
    // the others of the same kind as the one picked
    final List<({Standing thing, String name})> kin = switch (selected) {
      final Item s => () {
          final group = [for (final i in inRoom) if (i.kind == s.kind) i];
          return [for (final i in group) (thing: i as Standing, name: tellApart(i, group))];
        }(),
      final Policy s => () {
          final group = [for (final p in policies) if (p.kind == s.kind) p];
          return [for (final p in group) (thing: p as Standing, name: tellPoliciesApart(p, group))];
        }(),
      _ => const [],
    };
    final soonRooms = {
      for (final i in items) if (itemStates[i.id]!.status == Status.expiring) i.room,
      if (policyStates.values.any((s) => s.status == Status.expiring)) Room.papers,
    };

    return Scaffold(
      // nothing to type here, so another page's keyboard shouldn't squeeze the room
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Row(children: [
              Expanded(child: Text('Warranty Keeper', style: body(14, weight: FontWeight.w700))),
              TileButton(
                label: 'Settings',
                icon: const _SlidersIcon(),
                onTap: () => _push(SettingsScreen(store: store)),
              ),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 0), child: _tabs(accent, soonRooms)),
          SizedBox(
            height: 28,
            child: soonRooms.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(left: 24, top: 8),
                    child: Row(children: [
                      _Dot(accent, 8),
                      const SizedBox(width: 8),
                      Text('Ends within $soonDays days', style: body(15, color: grey)),
                    ]),
                  ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() < 200) return;
                final next = _room.index + (v < 0 ? 1 : -1);
                if (next >= 0 && next < Room.values.length) _go(Room.values[next]);
              },
              child: Center(
                child: RoomScene(
                  room: _room,
                  placed: layout.placed,
                  states: states,
                  selected: selected?.id,
                  accent: accent,
                  onPick: (thing) {
                    if (thing.id == selected?.id) {
                      _open(thing);
                    } else {
                      setState(() => _picked[_room] = thing.id!);
                    }
                  },
                ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: kin.length > 1
                ? _Names(
                    names: kin,
                    selected: selected!.id!,
                    states: states,
                    accent: accent,
                    onPick: (thing) => setState(() => _picked[_room] = thing.id!),
                    trailing: layout.more.isEmpty ? null : _moreChip(layout.more),
                  )
                : _hint(items.isEmpty && policies.isEmpty, here, layout.more),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: _card(selected, states, accent, items.isEmpty),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 18), child: _bottom()),
        ]),
      ),
    );
  }

  Widget _tabs(Color accent, Set<Room> soon) => SizedBox(
        height: 52,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomLeft,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final room in Room.values) ...[
              if (room != Room.values.first) const SizedBox(width: 11),
              Pressable(
                label: soon.contains(room) ? '${room.label}, something ends soon' : room.label,
                selected: room == _room,
                onTap: () => _go(room),
                child: Container(
                  height: 52,
                  alignment: Alignment.bottomCenter,
                  padding: EdgeInsets.only(bottom: room == _room ? 3 : 6),
                  child: Stack(clipBehavior: Clip.none, children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      style: display(room == _room ? 34 : 20, color: room == _room ? white : const Color(0xFF8E8E8E), height: 1, spacing: -.035),
                      child: Text(room.label),
                    ),
                    if (soon.contains(room)) Positioned(top: -8, right: -3, child: _Dot(accent, 7)),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      );

  Widget _hint(bool empty, List<Standing> here, List<Item> more) {
    // nothing at all yet: perhaps a new phone, or a fresh install
    if (empty) {
      return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Flexible(child: Text('Been here before?', maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, color: grey))),
        const SizedBox(width: 10),
        Pressable(
          label: 'Restore a backup',
          onTap: () => _push(RestoreScreen(store: store)),
          child: SizedBox(
            height: 44,
            child: Center(
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: ShapeDecoration(shape: squircle(rMini + 2, side: line(.28))),
                child: Text('Restore a backup', style: body(12, weight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ]);
    }
    final String text;
    if (_room == Room.papers) {
      text = here.isEmpty ? 'No policies yet. Tap + to add one.' : 'Tap a policy';
    } else if (here.isEmpty) {
      text = 'Nothing in ${_room.label} yet.';
    } else {
      text = 'Tap what broke';
    }
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, color: grey))),
      if (more.isNotEmpty) ...[const SizedBox(width: 10), _moreChip(more)],
    ]);
  }

  Widget _moreChip(List<Item> more) => Pressable(
        label: '${more.length} more in ${_room.label}',
        onTap: () => _push(AllItemsScreen(store: store, room: _room)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: ShapeDecoration(shape: squircle(rMini + 2, side: line(.28))),
          child: Text('+${more.length} more', style: body(12, weight: FontWeight.w700)),
        ),
      );

  Widget _card(Standing? thing, Map<int, ItemState> states, Color accent, bool empty) {
    final String name, verdict;
    var tone = grey;
    final VoidCallback go;
    if (thing != null) {
      final state = states[thing.id]!;
      name = thing.name;
      verdict = state.verdict;
      tone = switch (state.status) { Status.expiring => accent, Status.active => white, Status.expired => grey };
      go = () => _open(thing);
    } else if (_room == Room.papers) {
      name = 'Add a policy';
      verdict = 'Insurer, dates and the document';
      go = _addPolicy;
    } else {
      name = empty ? 'Add your first item' : 'Add to ${_room.label}';
      verdict = 'Name, date and how long it is covered';
      go = _addItem;
    }
    return Pressable(
      label: '$name. $verdict',
      onTap: go,
      scale: .98,
      child: Container(
        height: 92,
        decoration: BoxDecoration(border: Border(top: BorderSide(color: line(.27)))),
        child: Row(children: [
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(28, weight: 600)),
              const SizedBox(height: 6),
              Text(verdict, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, color: tone)),
            ]),
          ),
          const SizedBox(width: 14),
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(color: white, shape: BoxShape.circle),
            child: const Icon(Icons.chevron_right_rounded, color: black, size: 30),
          ),
        ]),
      ),
    );
  }

  Widget _bottom() => Row(children: [
        Expanded(
          child: Pressable(
            label: 'Search',
            onTap: () => _push(AllItemsScreen(store: store)),
            scale: .98,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: ShapeDecoration(color: panel, shape: squircle(rPill, side: line(.24))),
              child: Row(children: [
                const Icon(Icons.search_rounded, size: 21, color: Color(0xFFD2D2D2)),
                const SizedBox(width: 12),
                Text('Search', style: body(15, weight: FontWeight.w500, color: const Color(0xFFD2D2D2))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Pressable(
          label: 'Add',
          onTap: _add,
          child: Container(
            width: 56,
            height: 56,
            decoration: ShapeDecoration(color: white, shape: squircle(rPill)),
            child: const Icon(Icons.add_rounded, color: black, size: 28),
          ),
        ),
      ]);
}

/// Two or more of one kind: their names, soonest to end first. A dot marks one ending soon.
class _Names extends StatefulWidget {
  const _Names({required this.names, required this.selected, required this.states, required this.accent, required this.onPick, this.trailing});
  final List<({Standing thing, String name})> names;
  final int selected;
  final Map<int, ItemState> states;
  final Color accent;
  final ValueChanged<Standing> onPick;
  final Widget? trailing;

  @override
  State<_Names> createState() => _NamesState();
}

class _NamesState extends State<_Names> {
  final _keys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_Names old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  /// Keep the picked name in view when the row is longer than the screen.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _keys[widget.selected]?.currentContext;
        if (at == null || !at.mounted) return;
        Scrollable.ensureVisible(at, alignment: .5, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, limits) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: limits.maxWidth - 48),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final (n, (:thing, :name)) in widget.names.indexed) ...[
                if (n > 0) const SizedBox(width: 8),
                KeyedSubtree(
                  key: _keys.putIfAbsent(thing.id!, GlobalKey.new),
                  child: Chip2(
                    label: name,
                    on: thing.id == widget.selected,
                    // the accent is faint on white, so the picked chip's dot is black
                    dot: widget.states[thing.id]!.status != Status.expiring
                        ? null
                        : (thing.id == widget.selected ? black : widget.accent),
                    onTap: () => widget.onPick(thing),
                  ),
                ),
              ],
              if (widget.trailing != null) ...[const SizedBox(width: 10), widget.trailing!],
            ]),
          ),
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot(this.colour, this.size);
  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: colour, shape: BoxShape.circle));
}

/// Two sliders, as on the design.
class _SlidersIcon extends StatelessWidget {
  const _SlidersIcon();

  @override
  Widget build(BuildContext context) => const CustomPaint(size: Size(20, 20), painter: _SlidersPainter());
}

class _SlidersPainter extends CustomPainter {
  const _SlidersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in const [(Offset(4, 8), Offset(13, 8)), (Offset(18, 8), Offset(20, 8)), (Offset(4, 16), Offset(6, 16)), (Offset(11, 16), Offset(20, 16))]) {
      canvas.drawLine(a, b, p);
    }
    canvas.drawCircle(const Offset(15.5, 8), 2.3, p);
    canvas.drawCircle(const Offset(8.5, 16), 2.3, p);
  }

  @override
  bool shouldRepaint(_SlidersPainter old) => false;
}

