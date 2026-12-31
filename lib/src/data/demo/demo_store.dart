import 'dart:async';

import '../../core/app_exception.dart';
import '../../domain/account.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/order.dart';
import '../../domain/organization.dart';
import '../../domain/restaurant.dart';

/// State shared by the demo repositories. The demo user is both a diner and
/// the owner of the sample business, so an order placed from the menu can be
/// worked in the console.
class DemoStore {
  DemoStore() {
    _seed();
  }

  static const tableToken = '11111111-1111-4111-8111-111111111111';

  AppUser? user = const AppUser(
    id: 'demo',
    email: 'demo@menuscan.example',
    isAnonymous: false,
  );
  Profile profile = const Profile(displayName: 'Demo');
  final organizations = <Organization>[];
  final restaurants = <String, Restaurant>{};
  final categories = <String, MenuCategory>{};
  final dishes = <String, Dish>{};

  /// Tables by id, with the restaurant each belongs to.
  final tables = <String, ({String restaurantId, DiningTable table})>{};
  final orders = <String, Order>{};
  final reviews = <({String restaurantId, String orderId, Review review})>[];
  final points = <String, int>{};
  final earnedByOrder = <String, int>{};
  final notifications = <AppNotification>[];
  final members = <Member>[];
  final invitations = <Invitation>[];
  final lastPromotion = <String, DateTime>{};
  final orderIdsByClientRef = <String, String>{};

  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;

  String newId() => 'demo-${_nextId++}';

  void changed() => _changes.add(null);

  /// Emits [read] now and after every change.
  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  Restaurant restaurant(String id) =>
      restaurants[id] ?? (throw AppException.notFound);

  Plan planOf(String restaurantId) => organizations
      .firstWhere((o) => o.id == restaurant(restaurantId).organizationId)
      .plan;

  /// Organizations hold their restaurants by value, so rebuild on read.
  List<Organization> currentOrganizations() => [
    for (final o in organizations)
      Organization(
        id: o.id,
        name: o.name,
        plan: o.plan,
        role: o.role,
        restaurants: [
          for (final r in restaurants.values)
            if (r.organizationId == o.id) r,
        ],
      ),
  ];

  List<MenuCategory> menuOf(String restaurantId) => [
    for (final category in categories.values)
      if (category.restaurantId == restaurantId)
        category.withDishes(
          [
            for (final dish in dishes.values)
              if (dish.categoryId == category.id) dish,
          ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
        ),
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  void addPoints(String restaurantId, int delta) => points.update(
    restaurantId,
    (balance) => balance + delta,
    ifAbsent: () => delta,
  );

  /// Credits points once an order is both served and paid for.
  void awardPoints(String orderId) {
    final order = orders[orderId]!;
    if (order.status != OrderStatus.served ||
        order.paymentStatus != PaymentStatus.completed ||
        earnedByOrder.containsKey(orderId)) {
      return;
    }
    final spent = order.subtotalMinor - order.discountMinor;
    final earned =
        spent * restaurant(order.restaurantId).loyaltyEarnBp ~/ 10000;
    earnedByOrder[orderId] = earned;
    addPoints(order.restaurantId, earned);
  }

  /// Applies the same rules as `app_private.set_order_status`.
  void setStatus(String orderId, OrderStatus status) {
    final order = orders[orderId] ?? (throw AppException.notFound);
    if (!order.status.canBecome(status)) {
      throw const AppException('invalid_transition');
    }
    final undone =
        status == OrderStatus.cancelled || status == OrderStatus.refunded;
    orders[orderId] = order.copyWith(
      status: status,
      paymentStatus: undone && order.paymentStatus == PaymentStatus.completed
          ? PaymentStatus.refunded
          : null,
    );
    if (undone) {
      final earned = earnedByOrder.remove(orderId) ?? 0;
      addPoints(order.restaurantId, order.discountMinor - earned);
    } else {
      awardPoints(orderId);
    }
    notifications.insert(
      0,
      AppNotification(
        id: newId(),
        type: NotificationType.orderUpdate,
        title: '#${order.number} ${status.wire}',
        orderId: orderId,
        createdAt: DateTime.now(),
      ),
    );
    changed();
  }

  void _seed() {
    const plan = Plan(
      code: 'growth',
      name: 'Growth',
      maxRestaurants: 5,
      maxDishes: 300,
      maxMembers: 25,
      hasAnalytics: true,
      hasPromotions: true,
    );
    organizations.add(
      const Organization(
        id: 'org',
        name: 'Umuseke Hospitality',
        plan: plan,
        role: MemberRole.owner,
        restaurants: [],
      ),
    );
    members.addAll(const [
      Member(
        userId: 'demo',
        displayName: 'Demo',
        email: 'demo@menuscan.example',
        role: MemberRole.owner,
      ),
      Member(
        userId: 'floor',
        displayName: 'Floor team',
        email: 'floor@menuscan.example',
        role: MemberRole.staff,
      ),
    ]);
    restaurants['umuseke'] = const Restaurant(
      id: 'umuseke',
      organizationId: 'org',
      name: 'Umuseke Kitchen',
      slug: 'umuseke-kitchen',
      description: 'Charcoal grill and garden plates, all day.',
      address: 'KN 5 Rd, Kigali',
      currency: 'RWF',
      timezone: 'Africa/Kigali',
      taxRateBp: 1800,
      loyaltyEarnBp: 500,
    );
    restaurants['lakeside'] = const Restaurant(
      id: 'lakeside',
      organizationId: 'org',
      name: 'Lakeside Coffee',
      slug: 'lakeside-coffee',
      description: 'Single-origin coffee and breakfast by the water.',
      address: 'Rubavu',
      currency: 'RWF',
      timezone: 'Africa/Kigali',
      brandColor: '#1F7A6B',
      taxRateBp: 1800,
    );
    for (var i = 1; i <= 6; i++) {
      tables['t$i'] = (
        restaurantId: 'umuseke',
        table: DiningTable(
          id: 't$i',
          label: '$i',
          qrToken: i == 1
              ? tableToken
              : '11111111-1111-4111-8111-11111111111$i',
        ),
      );
    }

    void category(String id, String restaurantId, String name, String fr) {
      categories[id] = MenuCategory(
        id: id,
        restaurantId: restaurantId,
        name: name,
        translations: {
          'fr': {'name': fr},
        },
        sortOrder: categories.length,
      );
    }

    category('grill', 'umuseke', 'From the grill', 'Au gril');
    category('garden', 'umuseke', 'Garden plates', 'Assiettes du jardin');
    category('drinks', 'umuseke', 'Drinks', 'Boissons');
    category('coffee', 'lakeside', 'Coffee', 'Café');

    void dish(Dish dish) => dishes[dish.id] = dish;
    const side = OptionGroup(
      id: 'side',
      name: 'Side',
      min: 1,
      max: 1,
      options: [
        DishOption(id: 'fries', name: 'Fries'),
        DishOption(id: 'plantain', name: 'Fried plantain'),
        DishOption(id: 'salad', name: 'Green salad', priceMinor: 500),
      ],
    );
    dish(
      const Dish(
        id: 'brochettes',
        restaurantId: 'umuseke',
        categoryId: 'grill',
        name: 'Goat brochettes',
        description: 'Three skewers over charcoal with pili-pili and lime.',
        translations: {
          'fr': {
            'name': 'Brochettes de chèvre',
            'description':
                'Trois brochettes au charbon, pili-pili et citron vert.',
          },
        },
        priceMinor: 6500,
        dietary: [Diet.spicy, Diet.halal],
        optionGroups: [
          side,
          OptionGroup(
            id: 'extras',
            name: 'Extras',
            min: 0,
            max: 2,
            options: [
              DishOption(id: 'skewer', name: 'Extra skewer', priceMinor: 2000),
              DishOption(id: 'pili', name: 'More pili-pili'),
            ],
          ),
        ],
        isPopular: true,
        calories: 640,
        ratingSum: 9,
        ratingCount: 2,
      ),
    );
    dish(
      const Dish(
        id: 'tilapia',
        restaurantId: 'umuseke',
        categoryId: 'grill',
        name: 'Whole grilled tilapia',
        description: 'Lake fish, tomato and onion relish.',
        priceMinor: 9800,
        dietary: [Diet.glutenFree],
        allergens: [Allergen.fish],
        optionGroups: [side],
        sortOrder: 1,
      ),
    );
    dish(
      const Dish(
        id: 'isombe',
        restaurantId: 'umuseke',
        categoryId: 'garden',
        name: 'Isombe',
        description: 'Cassava leaves slow-cooked with groundnut.',
        priceMinor: 4200,
        dietary: [Diet.vegan, Diet.vegetarian, Diet.glutenFree],
        allergens: [Allergen.nuts],
        isPopular: true,
      ),
    );
    dish(
      const Dish(
        id: 'avocado',
        restaurantId: 'umuseke',
        categoryId: 'garden',
        name: 'Avocado and bean bowl',
        description: 'Red beans, avocado, grilled corn, lime dressing.',
        priceMinor: 4800,
        dietary: [Diet.vegan, Diet.vegetarian, Diet.glutenFree, Diet.nutFree],
        calories: 520,
        sortOrder: 1,
      ),
    );
    dish(
      const Dish(
        id: 'treetomato',
        restaurantId: 'umuseke',
        categoryId: 'drinks',
        name: 'Tree tomato juice',
        description: 'Pressed to order.',
        priceMinor: 2000,
        dietary: [Diet.vegan, Diet.vegetarian, Diet.glutenFree],
      ),
    );
    dish(
      const Dish(
        id: 'ginger',
        restaurantId: 'umuseke',
        categoryId: 'drinks',
        name: 'Ginger and lemon tea',
        priceMinor: 1500,
        dietary: [Diet.vegan, Diet.vegetarian],
        isAvailable: false,
        sortOrder: 1,
      ),
    );
    dish(
      const Dish(
        id: 'flatwhite',
        restaurantId: 'lakeside',
        categoryId: 'coffee',
        name: 'Flat white',
        description: 'Double shot, steamed whole milk.',
        priceMinor: 2500,
        dietary: [Diet.vegetarian],
        allergens: [Allergen.dairy],
      ),
    );
    points['umuseke'] = 850;
    final now = DateTime.now();
    for (final (id, author, rating, comment) in const [
      ('r1', 'Aline', 5, 'Smoky, tender, gone in five minutes.'),
      ('r2', 'Marc', 4, 'Great skewers. Ask for extra lime.'),
    ]) {
      reviews.add((
        restaurantId: 'umuseke',
        orderId: 'seed',
        review: Review(
          id: id,
          dishId: 'brochettes',
          authorName: author,
          rating: rating,
          comment: comment,
          createdAt: now.subtract(Duration(days: rating)),
        ),
      ));
    }

    void order(
      int number,
      Duration age,
      OrderStatus status,
      List<OrderItem> items,
    ) {
      final total = items.fold(
        0,
        (sum, item) => sum + item.unitPriceMinor * item.quantity,
      );
      final id = newId();
      orders[id] = Order(
        id: id,
        restaurantId: 'umuseke',
        restaurantName: 'Umuseke Kitchen',
        number: number,
        tableLabel: '${number % 6 + 1}',
        status: status,
        paymentStatus: status == OrderStatus.served
            ? PaymentStatus.completed
            : PaymentStatus.pending,
        paymentMethod: PaymentMethod.momo,
        currency: 'RWF',
        subtotalMinor: total,
        discountMinor: 0,
        taxMinor: total * 1800 ~/ 11800,
        tipMinor: 0,
        totalMinor: total,
        note: '',
        createdAt: now.subtract(age),
        items: items,
      );
    }

    const brochettes = OrderItem(
      dishId: 'brochettes',
      name: 'Goat brochettes',
      options: ['Fried plantain'],
      unitPriceMinor: 6500,
      quantity: 2,
    );
    const isombe = OrderItem(
      dishId: 'isombe',
      name: 'Isombe',
      options: [],
      unitPriceMinor: 4200,
      quantity: 1,
    );
    const juice = OrderItem(
      dishId: 'treetomato',
      name: 'Tree tomato juice',
      options: [],
      unitPriceMinor: 2000,
      quantity: 3,
    );
    for (var day = 13; day > 0; day--) {
      for (var n = 0; n < 1 + day * 7 % 4; n++) {
        order(
          orders.length + 1,
          Duration(days: day, minutes: n),
          OrderStatus.served,
          [if (n.isEven) brochettes, if (day.isOdd || n.isOdd) isombe, juice],
        );
      }
    }
    order(
      orders.length + 1,
      const Duration(minutes: 18),
      OrderStatus.preparing,
      [brochettes, juice],
    );
    order(orders.length + 1, const Duration(minutes: 4), OrderStatus.pending, [
      isombe,
      juice,
    ]);
  }
}
