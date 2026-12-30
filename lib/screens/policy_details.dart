/// One policy: its card, how to claim on it, its document and what to do when it runs out.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/reminders.dart';
import '../data/store.dart';
import '../notify/reminders.dart';
import '../phone.dart';
import '../theme.dart';
import '../ui/controls.dart';
import '../ui/object_view.dart';
import '../ui/pick.dart';
import '../ui/policy_card.dart';
import 'item_details.dart';
import 'policy_file.dart';
import 'policy_form.dart';

/// Renewing is offered up front from this many days before the end.
const _renewFrom = 45;

class PolicyDetailsScreen extends StatefulWidget {
  const PolicyDetailsScreen({super.key, required this.store, required this.id});
  final Store store;
  final int id;

  @override
  State<PolicyDetailsScreen> createState() => _PolicyDetailsScreenState();
}

class _PolicyDetailsScreenState extends State<PolicyDetailsScreen> {
  Policy? _last;

  Store get store => widget.store;

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _edit(Policy policy) => _push(PolicyFormScreen(store: store, policy: policy.copy()));
  void _renew(Policy policy) => _push(PolicyFormScreen(store: store, policy: policy.copy(), renew: true));

  Future<void> _delete(Policy policy) async {
    final yes = await confirmDelete(
      context,
      title: 'Delete this ${policy.name.toLowerCase()}?',
      message: policy.file == null
          ? 'Its reminders go too. This can\'t be undone.'
          : 'Its reminders and policy file go too. This can\'t be undone.',
    );
    if (!yes || !mounted) return;
    Navigator.of(context).pop();
    await store.deletePolicy(widget.id);
  }

  Future<void> _call(String number) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await dial(number);
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message ?? 'Couldn\'t open the dialler')));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      // while the screen slides away after deleting, keep showing what was there
      final policy = store.policyById(widget.id) ?? _last;
      if (policy == null) return const Scaffold();
      _last = policy;
      return _page(context, policy);
    },
  );

  Widget _page(BuildContext context, Policy policy) {
    final accent = Theme.of(context).colorScheme.primary;
    final today = store.today;
    final due = daysBetween(today, policy.endsOn) <= _renewFrom;
    final item = policy.itemId == null ? null : store.byId(policy.itemId!);

    return ScreenPage(
      header: ScreenHeader(title: policy.name, subtitle: policy.insurer),
      footer: Row(
        children: [
          Expanded(
            flex: 10,
            child: due
                ? PillButton(label: 'Edit', primary: false, onTap: () => _edit(policy))
                : PillButton(label: 'Delete', primary: false, onTap: () => _delete(policy)),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 22,
            child: due
                ? PillButton(label: 'Renew policy', onTap: () => _renew(policy))
                : PillButton(label: 'Edit', onTap: () => _edit(policy)),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 16),
        children: [
          PolicyCard(
            kind: policy.kind,
            insurer: policy.insurer,
            number: policy.number,
            premium: policy.premium,
            startsOn: policy.startsOn,
            endsOn: policy.endsOn,
            today: today,
            accent: accent,
          ),
          const SizedBox(height: 10),
          _reminder(context, policy),
          const SizedBox(height: 14),
          if (policy.number.isNotEmpty)
            _row(
              'Policy number',
              policy.number,
              'Copy policy number',
              Icons.copy_rounded,
              () => Clipboard.setData(ClipboardData(text: policy.number)),
            ),
          if (item != null)
            _row(
              'Covers',
              item.name,
              'Open ${item.name}',
              Icons.chevron_right_rounded,
              () => _push(ItemDetailsScreen(store: store, id: item.id!)),
              picture: Portrait(item.kind.model, size: const Size(32, 32)),
            ),
          if (policy.phone.isNotEmpty) ...[
            const SizedBox(height: 14),
            PillButton(label: 'Call insurer on ${policy.phone}', primary: false, onTap: () => _call(policy.phone)),
          ] else
            _link('+ Add the number to call for a claim', () => _edit(policy)),
          const SizedBox(height: 14),
          _fileTile(context, policy),
          const SizedBox(height: 6),
          if (due)
            _link('Delete this policy', () => _delete(policy))
          else
            _link('Renewed it? Set the new dates', () => _renew(policy)),
        ],
      ),
    );
  }

  Widget _reminder(BuildContext context, Policy policy) {
    final over = policy.endsOn.isBefore(store.today);
    final coming = comingOn(policy.endsOn, policy.remindDays, store.now);
    final text = over
        ? 'Ended ${formatDay(policy.endsOn)}. Renew it to be covered again'
        : coming.isEmpty
        ? 'No reminder left before it ends'
        : 'Next reminder on ${formatDay(coming.first)}, around $remindHour am';
    final reminders = RemindersScope.of(context);
    final blocked = reminders?.allowed == false && coming.isNotEmpty;
    return Column(
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: body(13, color: grey, height: 1.5),
        ),
        if (blocked)
          Pressable(
            label: 'Notifications are off. Turn on',
            onTap: reminders!.turnOn,
            child: SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text('Notifications are off.', style: body(13, color: Theme.of(context).colorScheme.primary)),
                  ),
                  const SizedBox(width: 8),
                  Text('Turn on', style: body(13, weight: FontWeight.w700)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _row(String label, String value, String spoken, IconData icon, VoidCallback onTap, {Widget? picture}) => Pressable(
    label: spoken,
    onTap: onTap,
    scale: .99,
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: line(.16))),
      ),
      child: Row(
        children: [
          Text(label, style: body(14, color: grey)),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (picture != null) ...[picture, const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: body(15, weight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(icon, size: 18, color: grey),
        ],
      ),
    ),
  );

  Widget _link(String text, VoidCallback onTap) => Pressable(
    label: text,
    onTap: onTap,
    child: SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: body(14, weight: FontWeight.w700)),
      ),
    ),
  );

  /// The document at hand for a claim, or a place to put it.
  Widget _fileTile(BuildContext context, Policy policy) {
    final file = store.policyFile(policy);
    final has = file != null;
    return Pressable(
      label: has ? 'Policy file. Open' : 'Add policy file',
      scale: .98,
      onTap: () async {
        if (has) {
          _push(PolicyFileScreen(store: store, id: policy.id!));
          return;
        }
        final choice = await chooseFile(
          context,
          store,
          note: PickNote.policy(policy.id!),
          title: 'Policy file',
          hint: 'The PDF your insurer sent, or a photo of the policy.',
          documents: true,
        );
        if (choice?.path != null) await store.setPolicyFile(policy.id!, choice!.path);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: ShapeDecoration(shape: squircle(rPill, side: line(has ? .32 : .2))),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: ShapeDecoration(color: panel, shape: squircle(rField)),
              child: Icon(has ? Icons.description_outlined : Icons.upload_file_outlined, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(has ? 'Policy file' : 'Add policy file', style: body(15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    has ? 'Open it or share it for a claim' : 'The PDF or a photo, for claim time',
                    style: body(13, color: grey),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: grey),
          ],
        ),
      ),
    );
  }
}
