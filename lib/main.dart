import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/models.dart';
import 'data/store.dart';
import 'lock/lock.dart';
import 'lock/lock_gate.dart';
import 'notify/notifier.dart';
import 'notify/reminders.dart';
import 'screens/home.dart';
import 'screens/add_item.dart';
import 'screens/item_details.dart';
import 'screens/policy_details.dart';
import 'screens/policy_form.dart';
import 'theme.dart';
import 'ui/pick.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(systemBars);
  addFontLicences();
  final store = await Store.open();
  runApp(WarrantyKeeper(store: store, reminders: Reminders(store, PhoneNotifier())));
}

/// Show the fonts' licences with the other licences.
void addFontLicences() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['Bricolage Grotesque'], await rootBundle.loadString('assets/fonts/BricolageGrotesque-OFL.txt'));
    yield LicenseEntryWithLineBreaks(['Satoshi'], await rootBundle.loadString('assets/fonts/Satoshi-LICENSE.txt'));
  });
}

class WarrantyKeeper extends StatefulWidget {
  const WarrantyKeeper({super.key, required this.store, this.reminders});
  final Store store;

  /// Left out where there is no phone to notify, as in tests.
  final Reminders? reminders;

  @override
  State<WarrantyKeeper> createState() => _WarrantyKeeperState();
}

class _WarrantyKeeperState extends State<WarrantyKeeper> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final Lock _lock = Lock(widget.store);
  bool _canPop = false;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    // added before the app's own observers, so a locked app can keep "back" from them
    WidgetsBinding.instance.addObserver(this);
    _lock.addListener(_tellBack);
    // once there is a screen for the permission question and a tapped reminder
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _recover();
      widget.reminders?.start(_openReminder);
    });
  }

  /// While locked, "back" is left to the phone, so it can't close pages out of sight.
  void _tellBack() => SystemNavigator.setFrameworkHandlesBack(_canPop && !_lock.locked);

  @override
  Future<bool> didPopRoute() async {
    if (!_lock.locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  void _push(Widget screen) => _navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Takes up again what was being done when Android closed the app under the camera.
  Future<void> _recover() async {
    final lost = await recoverPick(store);
    if (lost == null || !mounted) return;
    final (:note, :path) = lost;
    final draft = note.draft;
    final id = note.id ?? draft?['id'] as int?;
    switch (note.target) {
      case 'item':
        if (path == null || store.byId(id!) == null) return;
        await store.setBill(id, path);
        _push(ItemDetailsScreen(store: store, id: id));
      case 'policy':
        if (path == null || store.policyById(id!) == null) return;
        await store.setPolicyFile(id, path);
        _push(PolicyDetailsScreen(store: store, id: id));
      case 'item_form':
        final item = id == null ? null : store.byId(id);
        final kind = ItemKind.values.asNameMap()[draft!['kind']];
        if (kind == null || (id != null && item == null)) return;
        _push(ItemFormScreen(
          store: store,
          kind: kind,
          room: Room.values.asNameMap()[draft['from']],
          item: item?.copy(),
          draft: draft,
          picked: path,
        ));
      case 'policy_form':
        final policy = id == null ? null : store.policyById(id);
        if (id != null && policy == null) return;
        _push(PolicyFormScreen(
          store: store,
          policy: policy?.copy(),
          renew: draft!['renew'] == true,
          draft: draft,
          picked: path,
        ));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lock.dispose();
    super.dispose();
  }

  /// Time has passed, or notifications were allowed in the phone's settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _lock.left();
    if (state == AppLifecycleState.resumed) {
      _lock.back();
      widget.reminders?.sync();
    }
  }

  /// A tapped reminder opens what it is about: an item's id, or a policy's with a p in front.
  void _openReminder(String payload) {
    final policy = payload.startsWith('p');
    final id = int.tryParse(policy ? payload.substring(1) : payload);
    if (id == null) return;
    if (policy && store.policyById(id) != null) _push(PolicyDetailsScreen(store: store, id: id));
    if (!policy && store.byId(id) != null) _push(ItemDetailsScreen(store: store, id: id));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, child) => MaterialApp(
          title: 'Warranty Keeper',
          navigatorKey: _navigator,
          debugShowCheckedModeBanner: false,
          onNavigationNotification: (notification) {
            _canPop = notification.canHandlePop;
            _tellBack();
            return true;
          },
          theme: buildTheme(accents[store.accentIndex.clamp(0, accents.length - 1)].$2),
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: systemBars,
            // very large text settings would break the fixed layouts, so cap them
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: RemindersScope(
                reminders: widget.reminders,
                child: LockScope(lock: _lock, child: LockGate(lock: _lock, child: child!)),
              ),
            ),
          ),
          home: child,
        ),
        child: HomeScreen(store: store),
      );
}
