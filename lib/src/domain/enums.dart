/// Looks up an enum by its database name.
T enumByWire<T extends Enum>(List<T> values, String wire) =>
    values.firstWhere((value) => value.wire == wire);

extension WireName on Enum {
  /// `orderUpdate` in Dart is `order_update` in the database.
  String get wire =>
      name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
}

enum MemberRole {
  staff,
  manager,
  owner;

  bool atLeast(MemberRole other) => index >= other.index;
}

enum OrderStatus {
  pending,
  confirmed,
  preparing,
  ready,
  served,
  cancelled,
  refunded;

  /// The step the kitchen takes next, if the order is still moving.
  OrderStatus? get next => switch (this) {
    pending => confirmed,
    confirmed => preparing,
    preparing => ready,
    ready => served,
    served || cancelled || refunded => null,
  };

  bool get isOpen => next != null;

  /// Mirrors `app_private.can_transition` in the database, which has the final
  /// say; this copy only decides which buttons to show.
  bool canBecome(OrderStatus to) =>
      to == next ||
      (to == cancelled && isOpen) ||
      (to == refunded && this == served);
}

enum PaymentStatus { pending, completed, refunded }

enum PaymentMethod { cash, card, momo }

enum NotificationType { orderUpdate, promotion, loyaltyReward, general }

enum Diet {
  vegetarian,
  vegan,
  glutenFree,
  dairyFree,
  nutFree,
  keto,
  kosher,
  lowCarb,
  spicy,
  halal,
  organic;

  static List<Diet> fromNames(Object? names) => _byNames(values, names);
}

enum Allergen {
  nuts,
  dairy,
  gluten,
  soy,
  seafood,
  eggs,
  wheat,
  sesame,
  shellfish,
  mustard,
  sulfites,
  lupin,
  fish;

  static List<Allergen> fromNames(Object? names) => _byNames(values, names);
}

/// Ignores names this version of the app does not know.
List<T> _byNames<T extends Enum>(List<T> values, Object? names) {
  final wanted = {...?(names as List?)?.cast<String>()};
  return [
    for (final value in values)
      if (wanted.contains(value.name)) value,
  ];
}
