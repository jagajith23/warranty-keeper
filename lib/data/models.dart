import 'expiry.dart';

/// Something kept in the app that can stand in a room on Home: an item or a policy.
abstract interface class Standing {
  int? get id;
  String get name;

  /// The 3D model that stands for it.
  String get model;
}

/// The places shown on Home. Papers is where the policies hang.
enum Room {
  kitchen('Kitchen'),
  living('Living'),
  parking('Parking'),
  papers('Papers');

  const Room(this.label);
  final String label;

  /// Rooms an item can be put in.
  static const forItems = [kitchen, living, parking];
}

/// Where in a room an object stands.
enum Mount { fridge, floor, counter, wall, tv, console, table, car, scooter }

/// What an item is. It picks the 3D model and the default room.
enum ItemKind {
  fridge('Refrigerator', 'fridge', Room.kitchen, Mount.fridge, 'fridge freezer'),
  washer('Washing machine', 'washer', Room.kitchen, Mount.floor, 'washer laundry'),
  mixer('Mixer grinder', 'mixer', Room.kitchen, Mount.counter, 'mixie mixi grinder blender'),
  fryer('Air fryer', 'fryer', Room.kitchen, Mount.counter, 'airfryer'),
  microwave('Microwave', 'microwave', Room.kitchen, Mount.counter, 'oven'),
  purifier('Water purifier', 'purifier', Room.kitchen, Mount.wall, 'ro filter aquaguard'),
  tv('TV', 'tv', Room.living, Mount.tv, 'television'),
  soundbar('Soundbar', 'soundbar', Room.living, Mount.console, 'sound bar speaker'),
  ac('Air conditioner', 'ac', Room.living, Mount.wall, 'ac aircon cooler'),
  phone('Phone', 'phone', Room.living, Mount.table, 'mobile smartphone'),
  laptop('Laptop', 'laptop', Room.living, Mount.table, 'computer macbook notebook'),
  car('Car', 'car', Room.parking, Mount.car, 'vehicle'),
  scooter('Scooter', 'scooter', Room.parking, Mount.scooter, 'bike scooty vehicle'),
  other('Something else', 'carton', Room.living, Mount.floor, '');

  const ItemKind(this.label, this.model, this.room, this.mount, this.words);
  final String label;
  final String model;
  final Room room;
  final Mount mount;

  /// Other words people type when looking for one.
  final String words;

  static ItemKind named(String? name) =>
      ItemKind.values.firstWhere((k) => k.name == name, orElse: () => ItemKind.other);
}

/// One warranty on an item. A fridge can have one for the product and one for its compressor.
class Warranty {
  Warranty({
    this.id,
    required this.label,
    required this.months,
    required this.expiresOn,
    this.remindDays = const [30, 7],
  });

  int? id;
  String label;
  int months;

  /// The last day it covers.
  DateTime expiresOn;

  /// How many days before the end to remind.
  List<int> remindDays;

  Warranty copy() => Warranty(
        id: id,
        label: label,
        months: months,
        expiresOn: expiresOn,
        remindDays: List.of(remindDays),
      );
}

class Item implements Standing {
  Item({
    this.id,
    required this.name,
    required this.kind,
    required this.room,
    required this.boughtOn,
    this.shop = '',
    this.amount,
    this.bill,
    required this.warranties,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  @override
  int? id;
  @override
  String name;
  @override
  String get model => kind.model;
  ItemKind kind;
  Room room;
  DateTime boughtOn;
  String shop;

  /// In rupees.
  double? amount;

  /// The photo of the bill: a file name in the app's folder, or the full path of one just picked.
  String? bill;
  List<Warranty> warranties;
  DateTime createdAt;

  ItemState stateOn(DateTime today) => ItemState.of(this, today);

  /// Every word of [query] starts a word somewhere in the name, shop, kind or what's covered.
  bool matches(String query) {
    final words = '$name ${kind.label} ${kind.words} $shop ${room.label} ${warranties.map((w) => w.label).join(' ')}'
        .toLowerCase()
        .split(RegExp(r'\s+'));
    return query.toLowerCase().trim().split(RegExp(r'\s+')).every((q) => words.any((w) => w.startsWith(q)));
  }

  Item copy() => Item(
        id: id,
        name: name,
        kind: kind,
        room: room,
        boughtOn: boughtOn,
        shop: shop,
        amount: amount,
        bill: bill,
        warranties: [for (final w in warranties) w.copy()],
        createdAt: createdAt,
      );
}

/// What a policy covers. It picks the mark on its paper.
enum PolicyKind {
  health('Health', 'paperHealth', 'medical mediclaim'),
  vehicle('Vehicle', 'paperVehicle', 'car bike scooter motor'),
  device('Device', 'paperDevice', 'phone mobile laptop gadget'),
  other('Other', 'paperOther', 'life term home travel');

  const PolicyKind(this.label, this.model, this.words);
  final String label;
  final String model;

  /// Other words people type when looking for one.
  final String words;

  /// "Health insurance".
  String get title => this == other ? 'Insurance' : '$label insurance';

  /// "Health cover", as printed on the card.
  String get cover => this == other ? 'Insurance cover' : '$label cover';

  static PolicyKind named(String? name) =>
      PolicyKind.values.firstWhere((k) => k.name == name, orElse: () => PolicyKind.other);
}

class Policy implements Standing {
  Policy({
    this.id,
    required this.kind,
    required this.insurer,
    this.number = '',
    required this.startsOn,
    required this.endsOn,
    this.premium,
    this.phone = '',
    this.itemId,
    this.file,
    this.remindDays = const [30, 7],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  @override
  int? id;
  PolicyKind kind;
  String insurer;
  String number;
  DateTime startsOn;

  /// The last day it covers.
  DateTime endsOn;

  /// In rupees.
  double? premium;

  /// Who to ring to make a claim.
  String phone;

  /// The item it insures, if it insures one.
  int? itemId;

  /// The policy document: a file name in the app's folder, or the full path of one just picked.
  String? file;
  List<int> remindDays;
  DateTime createdAt;

  @override
  String get name => kind.title;
  @override
  String get model => kind.model;

  ItemState stateOn(DateTime today) => ItemState.ofPolicy(this, today);

  /// Every word of [query] starts a word somewhere in what is known about it.
  bool matches(String query, {String item = ''}) {
    final words = '${kind.title} policy ${kind.words} $insurer $number $item'.toLowerCase().split(RegExp(r'\s+'));
    return query.toLowerCase().trim().split(RegExp(r'\s+')).every((q) => words.any((w) => w.startsWith(q)));
  }

  Policy copy() => Policy(
        id: id,
        kind: kind,
        insurer: insurer,
        number: number,
        startsOn: startsOn,
        endsOn: endsOn,
        premium: premium,
        phone: phone,
        itemId: itemId,
        file: file,
        remindDays: List.of(remindDays),
        createdAt: createdAt,
      );
}
