/// Adding, editing or renewing a policy, on one screen with its card at the top.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../ui/controls.dart';
import '../ui/object_view.dart';
import '../ui/pick.dart';
import '../ui/policy_card.dart';
import '../ui/reminder_days.dart';
import 'date_sheet.dart';

class PolicyFormScreen extends StatefulWidget {
  const PolicyFormScreen({
    super.key,
    required this.store,
    this.policy,
    this.renew = false,
    this.itemId,
    this.kind,
    this.draft,
    this.picked,
  });

  final Store store;

  /// The policy being edited or renewed; null when adding.
  final Policy? policy;

  /// Start from the next term's dates.
  final bool renew;

  /// The item a new policy is for, and what kind that makes it.
  final int? itemId;
  final PolicyKind? kind;

  /// What had been typed when the app was closed, and the file picked then.
  final Map<String, Object?>? draft;
  final String? picked;

  @override
  State<PolicyFormScreen> createState() => _PolicyFormScreenState();
}

class _PolicyFormScreenState extends State<PolicyFormScreen> {
  Store get store => widget.store;
  Policy? get old => widget.policy;
  Map<String, Object?> get _was => widget.draft ?? const {};

  late PolicyKind _kind = _was['kind'] != null
      ? PolicyKind.named(_was['kind'] as String)
      : old?.kind ?? widget.kind ?? PolicyKind.health;
  late final _insurer = TextEditingController(text: _was['insurer'] as String? ?? old?.insurer ?? '');
  late final _number = TextEditingController(text: _was['number'] as String? ?? old?.number ?? '');
  late final _premium = TextEditingController(text: _was['premium'] as String? ?? _money(old?.premium));
  late final _phone = TextEditingController(text: _was['phone'] as String? ?? old?.phone ?? '');
  late DateTime _startsOn;
  late DateTime _endsOn;

  /// True once the end date is the person's own, so moving the start leaves it alone.
  late bool _endSet = _was['endSet'] as bool? ?? (old != null && !widget.renew);
  late int? _itemId = widget.draft != null ? _was['item'] as int? : old?.itemId ?? widget.itemId;
  late String? _file = _firstFile();
  late List<int> _remind = [
    ...((_was['days'] as List?)?.cast<int>() ?? old?.remindDays ?? const [30, 7]),
  ];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final today = store.today;
    final next = old != null && widget.renew ? renewalOf(old!, today) : null;
    DateTime? typed(String key) => DateTime.tryParse(_was[key] as String? ?? '');
    _startsOn = typed('starts') ?? next?.start ?? old?.startsOn ?? today;
    _endsOn = typed('ends') ?? next?.end ?? old?.endsOn ?? yearFrom(_startsOn);
  }

  String? _firstFile() {
    final draft = widget.draft;
    var file = widget.picked ?? (draft != null ? draft['file'] as String? : old?.file);
    // a file picked but not yet saved may have been cleared away since
    if (file != null && file.startsWith('/') && !File(file).existsSync()) file = old?.file;
    return file;
  }

  static String _money(double? a) {
    if (a == null) return '';
    return a == a.truncateToDouble() ? a.truncate().toString() : a.toStringAsFixed(2);
  }

  double? get _paid => double.tryParse(_premium.text.replaceAll(',', ''));

  @override
  void dispose() {
    _insurer.dispose();
    _number.dispose();
    _premium.dispose();
    _phone.dispose();
    super.dispose();
  }

  Map<String, Object?> _draft() => {
    'id': old?.id,
    'renew': widget.renew,
    'kind': _kind.name,
    'insurer': _insurer.text,
    'number': _number.text,
    'premium': _premium.text,
    'phone': _phone.text,
    'starts': _startsOn.toIso8601String(),
    'ends': _endsOn.toIso8601String(),
    'endSet': _endSet,
    'item': _itemId,
    'file': _file,
    'days': _remind,
  };

  Future<void> _pickStart() async {
    FocusScope.of(context).unfocus();
    final picked = await showDateSheet(
      context,
      title: 'Cover starts',
      initial: _startsOn,
      first: DateTime(1990),
      last: DateTime(store.today.year + 5, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      final term = spanBetween(_startsOn, DateTime(_endsOn.year, _endsOn.month, _endsOn.day + 1));
      _startsOn = picked;
      if (!_endSet) {
        _endsOn = termEnd(picked, term.days == 0 && term.months > 0 ? term.months : 12);
      } else if (_endsOn.isBefore(picked)) {
        _endsOn = yearFrom(picked);
      }
    });
  }

  Future<void> _pickEnd() async {
    FocusScope.of(context).unfocus();
    final picked = await showDateSheet(
      context,
      title: 'Cover ends',
      initial: _endsOn,
      first: _startsOn,
      last: DateTime(_startsOn.year + 50, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      _endsOn = picked;
      _endSet = true;
    });
  }

  Future<void> _pickFile() async {
    final choice = await chooseFile(
      context,
      store,
      note: PickNote.policyForm(_draft()),
      title: 'Policy file',
      hint: 'The PDF your insurer sent, or a photo of the policy.',
      documents: true,
      remove: _file == null ? null : 'Remove file',
    );
    if (choice != null && mounted) setState(() => _file = choice.path);
  }

  Future<void> _pickItem() async {
    FocusScope.of(context).unfocus();
    final answer = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: black,
      barrierColor: const Color(0xB3000000),
      shape: RoundedSuperellipseBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(rSheet)),
        side: BorderSide(color: line(.24)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
                child: Text('Which item does it cover?', style: display(22, weight: 600)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  children: [
                    _choice(context, -1, 'None', const Icon(Icons.link_off_rounded, size: 20, color: grey)),
                    for (final i in store.sorted())
                      _choice(context, i.id!, i.name, Portrait(i.kind.model, size: const Size(36, 36))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (answer != null && mounted) setState(() => _itemId = answer < 0 ? null : answer);
  }

  Widget _choice(BuildContext context, int value, String name, Widget picture) {
    final on = value == (_itemId ?? -1);
    return Pressable(
      label: name,
      selected: on,
      scale: .98,
      onTap: () => Navigator.of(context).pop(value),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: line(.12))),
        ),
        child: Row(
          children: [
            SizedBox(width: 40, child: Center(child: picture)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(15, weight: FontWeight.w700),
              ),
            ),
            if (on) const Icon(Icons.check_rounded, size: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await store.savePolicy(
        Policy(
          id: old?.id,
          kind: _kind,
          insurer: _insurer.text.trim(),
          number: _number.text.trim(),
          startsOn: _startsOn,
          endsOn: _endsOn,
          premium: _paid,
          phone: _phone.text.trim(),
          itemId: _itemId == null || store.byId(_itemId!) == null ? null : _itemId,
          file: _file,
          remindDays: _remind,
          createdAt: old?.createdAt,
        ),
      );
    } on FileSystemException {
      messenger.showSnackBar(const SnackBar(content: Text('Couldn\'t copy that file. Add it again.')));
      if (mounted) {
        setState(() {
          _saving = false;
          _file = old?.file;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final linked = _itemId == null ? null : store.byId(_itemId!);
    return ScreenPage(
      header: ScreenHeader(
        title: widget.renew ? 'Renew policy' : (old == null ? 'Add insurance' : 'Edit policy'),
        subtitle: widget.renew ? 'Check the new dates and premium' : null,
      ),
      footer: ListenableBuilder(
        listenable: _insurer,
        builder: (context, _) => PillButton(
          label: widget.renew ? 'Save renewal' : 'Save policy',
          onTap: _insurer.text.trim().isEmpty || _saving ? null : _save,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([_insurer, _number, _premium]),
            builder: (context, _) => PolicyCard(
              kind: _kind,
              insurer: _insurer.text,
              number: _number.text,
              premium: _paid,
              startsOn: _startsOn,
              endsOn: _endsOn,
              today: store.today,
              accent: accent,
            ),
          ),
          const SizedBox(height: 6),
          _segments(),
          const SizedBox(height: 6),
          _row('Insurer', _field(_insurer, 'Who it is with', capital: TextCapitalization.words)),
          _row('Policy number', _field(_number, 'Optional', capital: TextCapitalization.characters)),
          _date('Starts', _startsOn, _pickStart),
          _date('Ends', _endsOn, _pickEnd),
          _row(
            'Premium (₹)',
            _field(
              _premium,
              'Optional',
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            ),
          ),
          _row(
            'Claim phone',
            _field(
              _phone,
              'Add number',
              keyboard: TextInputType.phone,
              formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]'))],
            ),
          ),
          Pressable(
            label: 'Linked item, ${linked?.name ?? 'none'}. Change',
            onTap: _pickItem,
            scale: .99,
            child: _row(
              'Linked item',
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      linked?.name ?? 'None',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(15, weight: FontWeight.w700),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20, color: grey),
                ],
              ),
            ),
          ),
          _fileRow(),
          const SizedBox(height: 14),
          ReminderDays(
            chosen: _remind,
            onToggle: (d) => setState(() => _remind = toggleDay(_remind, d)),
            note: reminderNote(_endsOn, _remind, store.now),
          ),
        ],
      ),
    );
  }

  Widget _segments() => Container(
    padding: const EdgeInsets.all(3),
    decoration: ShapeDecoration(shape: squircle(rPill, side: line(.27))),
    child: Row(
      children: [
        for (final k in PolicyKind.values)
          Expanded(
            child: Pressable(
              label: k.label,
              selected: _kind == k,
              onTap: () => setState(() => _kind = k),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 44,
                alignment: Alignment.center,
                decoration: ShapeDecoration(color: _kind == k ? white : black, shape: squircle(rChip)),
                child: Text(
                  k.label,
                  maxLines: 1,
                  style: body(13, weight: FontWeight.w700, color: _kind == k ? black : white),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _fileRow() {
    final file = _file;
    if (file == null) {
      return Pressable(
        label: 'Add policy file',
        onTap: _pickFile,
        scale: .99,
        child: SizedBox(
          height: 52,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('+ Policy file', style: body(14, weight: FontWeight.w700)),
          ),
        ),
      );
    }
    final kept = widget.renew && file == old?.file;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          label: 'Policy file added. Change',
          onTap: _pickFile,
          scale: .99,
          child: _row(
            'Policy file',
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(file.toLowerCase().endsWith('.pdf') ? 'PDF added' : 'Photo added', style: body(15, weight: FontWeight.w700)),
                const SizedBox(width: 12),
                Text('Change', style: body(13, color: grey)),
              ],
            ),
          ),
        ),
        if (kept)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('This is last term\'s file. Change it when the new one arrives.', style: body(12, color: grey)),
          ),
      ],
    );
  }

  Widget _date(String label, DateTime day, VoidCallback onTap) => Pressable(
    label: '$label, ${formatDay(day)}. Change',
    onTap: onTap,
    scale: .99,
    child: _row(
      label,
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(formatDay(day), style: body(15, weight: FontWeight.w700)),
          const SizedBox(width: 8),
          const Icon(Icons.calendar_today_outlined, size: 17),
        ],
      ),
    ),
  );

  Widget _row(String label, Widget value) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: line(.16))),
    ),
    child: Row(
      children: [
        Text(label, style: body(14, color: grey)),
        const SizedBox(width: 12),
        Expanded(child: value),
      ],
    ),
  );

  Widget _field(
    TextEditingController c,
    String hint, {
    TextCapitalization capital = TextCapitalization.none,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) => TextField(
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
      contentPadding: const EdgeInsets.symmetric(vertical: 15),
      hintText: hint,
      hintStyle: body(15, color: const Color(0xFF7E7E7E)),
    ),
  );
}
