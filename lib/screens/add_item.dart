/// Adding by hand: what it is, then the details, then how long it is covered.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../ui/bill.dart';
import '../ui/controls.dart';
import '../ui/object_view.dart';
import '../ui/pick.dart';
import 'date_sheet.dart';
import 'warranty_length.dart';

/// Step one: pick the thing you bought.
class AddItemScreen extends StatelessWidget {
  const AddItemScreen({super.key, required this.store, required this.room});
  final Store store;

  /// The room that was open, so its things come first.
  final Room room;

  @override
  Widget build(BuildContext context) {
    final kinds = [
      ...ItemKind.values.where((k) => k.room == room && k != ItemKind.other),
      ...ItemKind.values.where((k) => k.room != room && k != ItemKind.other),
      ItemKind.other,
    ];
    return ScreenPage(
      header: const ScreenHeader(title: 'Add an item', subtitle: 'What did you buy?'),
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 124,
        ),
        itemCount: kinds.length,
        itemBuilder: (context, n) {
          final kind = kinds[n];
          return Pressable(
            label: kind.label,
            onTap: () async {
              final saved = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => ItemFormScreen(store: store, kind: kind, room: room)),
              );
              if (saved == true && context.mounted) Navigator.of(context).pop();
            },
            child: Container(
              decoration: ShapeDecoration(shape: squircle(rPill, side: line(.22))),
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
              child: Column(children: [
                Expanded(child: Center(child: Portrait(kind.model, size: const Size(86, 68)))),
                const SizedBox(height: 6),
                SizedBox(
                  height: 28,
                  child: Center(
                    child: Text(kind.label,
                        textAlign: TextAlign.center, maxLines: 2, style: body(12, weight: FontWeight.w700, height: 1.15)),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

/// Step two: name, room, date, shop and amount. Also used to edit an item.
class ItemFormScreen extends StatefulWidget {
  const ItemFormScreen({super.key, required this.store, this.kind, this.room, this.item, this.draft, this.picked});
  final Store store;
  final ItemKind? kind;
  final Room? room;

  /// The item being edited; null when adding.
  final Item? item;

  /// What had been typed when the app was closed, and the photo taken then.
  final Map<String, Object?>? draft;
  final String? picked;

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  late final ItemKind kind = widget.item?.kind ?? widget.kind!;
  Map<String, Object?> get _was => widget.draft ?? const {};
  late final _name = TextEditingController(
      text: _was['name'] as String? ??
          widget.item?.name ??
          (kind == ItemKind.other ? '' : freshName(kind.label, widget.store.items)));
  late final _shop = TextEditingController(text: _was['shop'] as String? ?? widget.item?.shop ?? '');
  late final _amount = TextEditingController(text: _was['amount'] as String? ?? _initialAmount());
  late Room _room = Room.values.asNameMap()[_was['room']] ?? widget.item?.room ?? _defaultRoom();
  late DateTime _boughtOn = DateTime.tryParse(_was['boughtOn'] as String? ?? '') ?? widget.item?.boughtOn ?? widget.store.today;
  late String? _bill = widget.picked ?? (widget.draft != null ? _was['bill'] as String? : widget.item?.bill);

  /// Everything typed so far, in case the app is closed while the camera is open.
  Map<String, Object?> _draft() => {
        'id': widget.item?.id,
        'kind': kind.name,
        'from': widget.room?.name,
        'name': _name.text,
        'shop': _shop.text,
        'amount': _amount.text,
        'room': _room.name,
        'boughtOn': _boughtOn.toIso8601String(),
        'bill': _bill,
      };

  bool get _vehicle => kind == ItemKind.car || kind == ItemKind.scooter;

  /// Things that live in one room go there; a box of something goes where you were.
  Room _defaultRoom() => kind == ItemKind.other && Room.forItems.contains(widget.room) ? widget.room! : kind.room;

  String _initialAmount() {
    final a = widget.item?.amount;
    if (a == null) return '';
    return a == a.truncateToDouble() ? a.truncate().toString() : a.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _name.dispose();
    _shop.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showDateSheet(
      context,
      title: 'Bought on',
      initial: _boughtOn,
      first: DateTime(1990),
      last: widget.store.today,
    );
    if (picked != null) setState(() => _boughtOn = picked);
  }

  Future<void> _pickBill() async {
    final choice = await chooseBill(context, widget.store, note: PickNote.itemForm(_draft()), canRemove: _bill != null);
    if (choice != null && mounted) setState(() => _bill = choice.path);
  }

  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    final old = widget.item;
    // if the purchase date moved, each warranty moves with it
    final moved = old != null && old.boughtOn != _boughtOn;
    final draft = Item(
      id: old?.id,
      name: _name.text.trim(),
      kind: kind,
      room: _room,
      boughtOn: _boughtOn,
      shop: _shop.text.trim(),
      amount: double.tryParse(_amount.text.replaceAll(',', '')),
      bill: _bill,
      createdAt: old?.createdAt,
      warranties: [
        for (final w in old?.warranties ?? const <Warranty>[])
          w.copy()..expiresOn = moved ? addMonths(_boughtOn, w.months) : w.expiresOn
      ],
    );
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => WarrantyScreen(store: widget.store, item: draft)),
    );
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => ScreenPage(
        header: ScreenHeader(title: widget.item == null ? 'The details' : 'Edit details', subtitle: kind.label),
        footer: ListenableBuilder(
          listenable: _name,
          builder: (context, _) => PillButton(label: 'Next: how long?', onTap: _name.text.trim().isEmpty ? null : _next),
        ),
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 12), children: [
          Center(child: Portrait(kind.model, size: const Size(180, 130))),
          const SizedBox(height: 8),
          _row('Name', _field(_name, 'What is it?', capital: TextCapitalization.sentences)),
          if (!_vehicle)
            _row(
              'Room',
              // large text shrinks the row of rooms before it runs off the screen
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(children: [
                  for (final r in Room.forItems) ...[
                    const SizedBox(width: 6),
                    Chip2(label: r.label, on: _room == r, onTap: () => setState(() => _room = r)),
                  ]
                ]),
              ),
            ),
          Pressable(
            label: 'Bought on, ${formatDay(_boughtOn)}. Change',
            onTap: _pickDate,
            scale: .99,
            child: _row(
              'Bought on',
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(formatDay(_boughtOn), style: body(15, weight: FontWeight.w700)),
                const SizedBox(width: 8),
                const Icon(Icons.calendar_today_outlined, size: 17),
              ]),
            ),
          ),
          _row('Shop', _field(_shop, 'Optional', capital: TextCapitalization.words)),
          _row(
            'Amount (₹)',
            _field(_amount, 'Optional',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]),
          ),
          Pressable(
            label: _bill == null ? 'Bill photo, none. Add' : 'Bill photo added. Change',
            onTap: _pickBill,
            scale: .99,
            child: _row(
              'Bill photo',
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (_bill == null) ...[
                  Text('Add', style: body(15, weight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  const Icon(Icons.photo_camera_outlined, size: 18),
                ] else ...[
                  Text('Change', style: body(13, weight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: BillThumb(
                      widget.store.billFile(Item(name: '', kind: kind, room: _room, boughtOn: _boughtOn, bill: _bill, warranties: []))!,
                      size: 48,
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      );

  Widget _row(String label, Widget value) => Container(
        constraints: const BoxConstraints(minHeight: 57),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line(.16)))),
        child: Row(children: [
          Text(label, style: body(14, color: grey)),
          const SizedBox(width: 12),
          Expanded(child: value),
        ]),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    TextCapitalization capital = TextCapitalization.none,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) =>
      TextField(
        controller: c,
        textAlign: TextAlign.right,
        textCapitalization: capital,
        keyboardType: keyboard,
        inputFormatters: formatters,
        textInputAction: TextInputAction.next,
        style: body(15, weight: FontWeight.w700),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          hintText: hint,
          hintStyle: body(15, color: const Color(0xFF7E7E7E)),
        ),
      );
}
