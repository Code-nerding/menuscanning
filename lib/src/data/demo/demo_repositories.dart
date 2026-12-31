import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../core/app_exception.dart';
import '../../domain/account.dart';
import '../../domain/cart.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/order.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../menu_cache.dart';
import 'demo_store.dart';

/// An in-memory backend for trying the app and for widget tests. It follows
/// the database's rules closely enough to exercise every screen.
Backend demoBackend(DemoStore store, MenuCache cache) => (
  auth: DemoAuthRepository(store),
  diner: DemoDinerRepository(store, cache),
  console: DemoConsoleRepository(store),
);

class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository(this._store);

  final DemoStore _store;
  final _users = StreamController<AppUser?>.broadcast();

  void _set(AppUser? user) {
    _store.user = user;
    _users.add(user);
  }

  @override
  AppUser? get currentUser => _store.user;

  @override
  Stream<AppUser?> get userChanges => _users.stream;

  @override
  Stream<void> get passwordRecoveries => const Stream.empty();

  @override
  Future<void> ensureSession() async {
    if (_store.user == null) _set(const AppUser(id: 'demo', isAnonymous: true));
  }

  @override
  Future<void> signIn(String email, String password) async =>
      _set(AppUser(id: 'demo', email: email.trim(), isAnonymous: false));

  @override
  Future<bool> signUp(String name, String email, String password) async {
    _store.profile = Profile(displayName: name.trim());
    await signIn(email, password);
    return false;
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> setPassword(String password) async {}

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<void> deleteAccount() async => _set(null);
}

class DemoDinerRepository implements DinerRepository {
  DemoDinerRepository(this._store, this._cache);

  final DemoStore _store;
  final MenuCache _cache;

  @override
  Future<TableSession> resolveTable(String token) async {
    for (final (:restaurantId, :table) in _store.tables.values) {
      if (table.qrToken == token && table.isActive) {
        return TableSession(
          token: token,
          tableLabel: table.label,
          restaurantId: restaurantId,
          restaurantSlug: _store.restaurant(restaurantId).slug,
        );
      }
    }
    throw const AppException('table_not_found');
  }

  @override
  Future<Menu> menu(String slug) async {
    final restaurant = _store.restaurants.values.firstWhere(
      (r) => r.slug == slug && r.isPublished,
      orElse: () => throw AppException.notFound,
    );
    final menu = Menu(
      restaurant: restaurant,
      categories: [
        for (final category in _store.menuOf(restaurant.id))
          if (category.isActive) category,
      ],
    );
    await _cache.save(menu);
    return menu;
  }

  @override
  Future<List<Review>> dishReviews(String dishId) async => [
    for (final entry in _store.reviews)
      if (entry.review.dishId == dishId) entry.review,
  ];

  @override
  Future<String> placeOrder({
    required String tableToken,
    required List<CartLine> lines,
    required PaymentMethod paymentMethod,
    required int tipMinor,
    required int redeemPoints,
    required String note,
    required String clientRef,
  }) async {
    final existing = _store.orderIdsByClientRef[clientRef];
    if (existing != null) return existing;
    final table = await resolveTable(tableToken);
    final restaurant = _store.restaurant(table.restaurantId);
    if (!restaurant.acceptsOrders) throw const AppException('orders_paused');
    if (lines.isEmpty) throw const AppException('invalid_cart');
    if (lines.any((line) => !line.isValid)) {
      throw const AppException('invalid_options');
    }
    if (lines.any(
      (line) => !(_store.dishes[line.dish.id]?.isAvailable ?? false),
    )) {
      throw const AppException('dish_unavailable');
    }
    final balance = _store.points[restaurant.id] ?? 0;
    if (redeemPoints > balance) throw const AppException('insufficient_points');

    final totals = CartTotals.of(
      lines,
      restaurant,
      redeemPoints: redeemPoints,
      tip: tipMinor,
    );
    _store.points[restaurant.id] = balance - totals.discount;
    final id = _store.newId();
    final number = _store.orders.values
        .where((order) => order.restaurantId == restaurant.id)
        .length;
    _store.orders[id] = Order(
      id: id,
      restaurantId: restaurant.id,
      restaurantName: restaurant.name,
      number: number + 1,
      tableLabel: table.tableLabel,
      status: OrderStatus.pending,
      paymentStatus: PaymentStatus.pending,
      paymentMethod: paymentMethod,
      currency: restaurant.currency,
      subtotalMinor: totals.subtotal,
      discountMinor: totals.discount,
      taxMinor: totals.tax,
      tipMinor: totals.tip,
      totalMinor: totals.total,
      note: note,
      createdAt: DateTime.now(),
      items: [
        for (final line in lines)
          OrderItem(
            dishId: line.dish.id,
            name: line.dish.name,
            options: [for (final option in line.options) option.name],
            unitPriceMinor: line.unitPriceMinor,
            quantity: line.quantity,
            note: line.note,
          ),
      ],
    );
    _store.orderIdsByClientRef[clientRef] = id;
    _store.changed();
    return id;
  }

  @override
  Future<List<Order>> myOrders() async => [
    for (final id in _store.orderIdsByClientRef.values.toList().reversed)
      _store.orders[id]!,
  ];

  @override
  Stream<Order> watchOrder(String orderId) => _store.watch(
    () => _store.orders[orderId] ?? (throw AppException.notFound),
  );

  @override
  Future<void> cancelOrder(String orderId) async {
    if (_store.orders[orderId]?.status != OrderStatus.pending) {
      throw const AppException('forbidden');
    }
    _store.setStatus(orderId, OrderStatus.cancelled);
  }

  @override
  Future<void> submitReview({
    required String orderId,
    required String dishId,
    required int rating,
    required String comment,
  }) async {
    final order = _store.orders[orderId];
    if (order?.status != OrderStatus.served) {
      throw const AppException('review_not_allowed');
    }
    if (_store.reviews.any(
      (r) => r.orderId == orderId && r.review.dishId == dishId,
    )) {
      throw const AppException('already_reviewed');
    }
    final name = _store.profile.displayName;
    _store.reviews.insert(0, (
      restaurantId: order!.restaurantId,
      orderId: orderId,
      review: Review(
        id: _store.newId(),
        dishId: dishId,
        authorName: name.isEmpty ? 'Guest' : name,
        rating: rating,
        comment: comment,
        createdAt: DateTime.now(),
      ),
    ));
    if (_store.dishes[dishId] case final dish?) {
      _store.dishes[dishId] = dish.copyWith(
        ratingSum: dish.ratingSum + rating,
        ratingCount: dish.ratingCount + 1,
      );
    }
  }

  @override
  Future<int> pointsAt(String restaurantId) async =>
      _store.points[restaurantId] ?? 0;

  @override
  Future<List<PointsBalance>> pointsBalances() async => [
    for (final MapEntry(:key, :value) in _store.points.entries)
      PointsBalance(restaurant: _store.restaurant(key), points: value),
  ];

  @override
  Future<List<AppNotification>> notifications() async => [
    ..._store.notifications,
  ];

  @override
  Future<void> markNotificationsRead() async {
    _store.notifications.setAll(0, [
      for (final n in _store.notifications)
        AppNotification(
          id: n.id,
          type: n.type,
          title: n.title,
          message: n.message,
          orderId: n.orderId,
          createdAt: n.createdAt,
          isRead: true,
        ),
    ]);
  }

  @override
  Future<Profile> profile() async => _store.profile;

  @override
  Future<void> saveProfile(Profile profile) async => _store.profile = profile;
}

class DemoConsoleRepository implements ConsoleRepository {
  DemoConsoleRepository(this._store);

  final DemoStore _store;

  @override
  Future<List<Organization>> organizations() async =>
      _store.currentOrganizations();

  @override
  Future<String> createOrganization(String name) async {
    final id = _store.newId();
    _store.organizations.add(
      Organization(
        id: id,
        name: name,
        plan: const Plan(
          code: 'free',
          name: 'Free',
          maxRestaurants: 1,
          maxDishes: 40,
          maxMembers: 3,
          hasAnalytics: false,
          hasPromotions: false,
        ),
        role: MemberRole.owner,
        restaurants: const [],
      ),
    );
    return id;
  }

  @override
  Future<Restaurant> createRestaurant(Restaurant draft) async {
    final organization = _store.currentOrganizations().firstWhere(
      (o) => o.id == draft.organizationId,
    );
    if (organization.restaurants.length >= organization.plan.maxRestaurants) {
      throw const AppException('plan_limit_restaurants');
    }
    if (_store.restaurants.values.any((r) => r.slug == draft.slug)) {
      throw const AppException('already_exists');
    }
    final created = Restaurant.fromJson({
      ...draft.toJson(),
      'id': _store.newId(),
    });
    return _store.restaurants[created.id] = created;
  }

  @override
  Future<void> saveRestaurant(Restaurant restaurant) async =>
      _store.restaurants[restaurant.id] = restaurant;

  @override
  Future<List<MenuCategory>> menu(String restaurantId) async =>
      _store.menuOf(restaurantId);

  @override
  Future<void> saveCategory(MenuCategory category) async {
    final id = category.id.isEmpty ? _store.newId() : category.id;
    _store.categories[id] = MenuCategory.fromJson({
      ...category.toJson(),
      'id': id,
      'dishes': null,
    });
  }

  @override
  Future<void> deleteCategory(String id) async {
    _store.categories.remove(id);
    _store.dishes.removeWhere((_, dish) => dish.categoryId == id);
  }

  @override
  Future<void> saveDish(Dish dish) async {
    if (dish.id.isEmpty) {
      final count = _store.dishes.values
          .where((d) => d.restaurantId == dish.restaurantId)
          .length;
      if (count >= _store.planOf(dish.restaurantId).maxDishes) {
        throw const AppException('plan_limit_dishes');
      }
    }
    final id = dish.id.isEmpty ? _store.newId() : dish.id;
    _store.dishes[id] = Dish.fromJson({...dish.toJson(), 'id': id});
  }

  @override
  Future<void> deleteDish(String id) async => _store.dishes.remove(id);

  @override
  Future<void> setDishAvailability(String dishId, bool available) async =>
      _store.dishes.update(
        dishId,
        (dish) => dish.copyWith(isAvailable: available),
      );

  @override
  Future<String> uploadImage(
    String restaurantId,
    Uint8List bytes,
    String mimeType,
  ) async => 'data:$mimeType;base64,${base64Encode(bytes)}';

  @override
  Future<List<DiningTable>> tables(String restaurantId) async => [
    for (final entry in _store.tables.values)
      if (entry.restaurantId == restaurantId) entry.table,
  ];

  @override
  Future<void> addTable(String restaurantId, String label) async {
    if ((await tables(restaurantId)).any((t) => t.label == label)) {
      throw const AppException('already_exists');
    }
    final id = _store.newId();
    _store.tables[id] = (
      restaurantId: restaurantId,
      table: DiningTable(id: id, label: label, qrToken: const Uuid().v4()),
    );
  }

  void _changeTable(String id, {bool? isActive, String? qrToken}) =>
      _store.tables.update(
        id,
        (entry) => (
          restaurantId: entry.restaurantId,
          table: DiningTable(
            id: id,
            label: entry.table.label,
            qrToken: qrToken ?? entry.table.qrToken,
            isActive: isActive ?? entry.table.isActive,
          ),
        ),
      );

  @override
  Future<void> setTableActive(String id, bool active) async =>
      _changeTable(id, isActive: active);

  @override
  Future<void> rotateTable(String id) async =>
      _changeTable(id, qrToken: const Uuid().v4());

  @override
  Future<void> deleteTable(String id) async => _store.tables.remove(id);

  @override
  Stream<List<Order>> watchOrders(String restaurantId) => _store.watch(() {
    final since = DateTime.now().subtract(const Duration(days: 1));
    return [
      for (final order in _store.orders.values)
        if (order.restaurantId == restaurantId &&
            order.createdAt.isAfter(since))
          order,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  });

  @override
  Future<void> setOrderStatus(String orderId, OrderStatus status) async =>
      _store.setStatus(orderId, status);

  @override
  Future<void> recordPayment(String orderId, PaymentMethod method) async {
    final order = _store.orders[orderId]!;
    if (!order.isPayable) throw const AppException('payment_not_allowed');
    _store.orders[orderId] = order.copyWith(
      paymentStatus: PaymentStatus.completed,
      paymentMethod: method,
    );
    _store
      ..awardPoints(orderId)
      ..changed();
  }

  @override
  Future<List<Review>> reviews(String restaurantId) async => [
    for (final entry in _store.reviews)
      if (entry.restaurantId == restaurantId) entry.review,
  ];

  @override
  Future<void> replyToReview(String reviewId, String reply) async {
    final index = _store.reviews.indexWhere((r) => r.review.id == reviewId);
    final entry = _store.reviews[index];
    final old = entry.review;
    _store.reviews[index] = (
      restaurantId: entry.restaurantId,
      orderId: entry.orderId,
      review: Review(
        id: old.id,
        dishId: old.dishId,
        authorName: old.authorName,
        rating: old.rating,
        comment: old.comment,
        createdAt: old.createdAt,
        reply: reply,
      ),
    );
  }

  @override
  Future<Analytics> analytics(String restaurantId, int days) async {
    if (!_store.planOf(restaurantId).hasAnalytics) {
      throw const AppException('plan_feature_analytics');
    }
    final now = DateTime.now();
    final sales = [
      for (final order in _store.orders.values)
        if (order.restaurantId == restaurantId &&
            order.status != OrderStatus.cancelled &&
            order.status != OrderStatus.refunded &&
            !order.createdAt.isBefore(
              DateTime(now.year, now.month, now.day - days + 1),
            ))
          order,
    ];
    int revenue(Iterable<Order> orders) =>
        orders.fold(0, (sum, order) => sum + order.totalMinor);
    final dishes = <String, DishSales>{};
    for (final item in sales.expand((order) => order.items)) {
      final old = dishes[item.name];
      dishes[item.name] = DishSales(
        item.name,
        (old?.quantity ?? 0) + item.quantity,
        (old?.revenueMinor ?? 0) + item.unitPriceMinor * item.quantity,
      );
    }
    return Analytics(
      revenueMinor: revenue(sales),
      orderCount: sales.length,
      dinerCount: sales.map((order) => order.tableLabel).toSet().length,
      byDay: [
        for (var ago = days - 1; ago >= 0; ago--)
          () {
            final day = DateTime(now.year, now.month, now.day - ago);
            final orders = sales.where(
              (order) =>
                  order.createdAt.year == day.year &&
                  order.createdAt.month == day.month &&
                  order.createdAt.day == day.day,
            );
            return DaySales(day, revenue(orders), orders.length);
          }(),
      ],
      topDishes: dishes.values.toList()
        ..sort((a, b) => b.quantity.compareTo(a.quantity)),
    );
  }

  @override
  Future<int> sendPromotion(
    String restaurantId,
    String title,
    String message,
  ) async {
    if (!_store.planOf(restaurantId).hasPromotions) {
      throw const AppException('plan_feature_promotions');
    }
    final now = DateTime.now();
    final last = _store.lastPromotion[restaurantId];
    if (last != null && now.difference(last) < const Duration(days: 1)) {
      throw const AppException('promotion_rate_limited');
    }
    _store.lastPromotion[restaurantId] = now;
    if (!_store.profile.marketingOptIn) return 0;
    _store.notifications.insert(
      0,
      AppNotification(
        id: _store.newId(),
        type: NotificationType.promotion,
        title: title,
        message: message,
        createdAt: now,
      ),
    );
    return 1;
  }

  @override
  Future<List<Member>> members(String organizationId) async => [
    ..._store.members,
  ];

  @override
  Future<void> setRole(
    String organizationId,
    String userId,
    MemberRole role,
  ) async {
    final index = _store.members.indexWhere((m) => m.userId == userId);
    final old = _store.members[index];
    _requireOtherOwner(old, role);
    _store.members[index] = Member(
      userId: old.userId,
      displayName: old.displayName,
      email: old.email,
      role: role,
    );
  }

  void _requireOtherOwner(Member member, MemberRole? newRole) {
    final owners = _store.members.where((m) => m.role == MemberRole.owner);
    if (member.role == MemberRole.owner &&
        newRole != MemberRole.owner &&
        owners.length == 1) {
      throw const AppException('last_owner');
    }
  }

  @override
  Future<void> removeMember(String organizationId, String userId) async {
    final member = _store.members.firstWhere((m) => m.userId == userId);
    _requireOtherOwner(member, null);
    _store.members.remove(member);
  }

  @override
  Future<List<Invitation>> sentInvitations(String organizationId) async => [
    ..._store.invitations,
  ];

  @override
  Future<void> invite(
    String organizationId,
    String email,
    MemberRole role,
  ) async => _store.invitations.add(
    Invitation(id: _store.newId(), email: email, role: role),
  );

  @override
  Future<void> revokeInvitation(String id) async =>
      _store.invitations.removeWhere((i) => i.id == id);

  @override
  Future<List<Invitation>> myInvitations() async => const [];

  @override
  Future<void> answerInvitation(String id, {required bool accept}) async {}
}
