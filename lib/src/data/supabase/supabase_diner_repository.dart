import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_exception.dart';
import '../../domain/account.dart';
import '../../domain/cart.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/order.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../menu_cache.dart';
import 'live_query.dart';
import 'supabase_errors.dart';

const orderColumns = '*, order_items(*), restaurants(name)';
const reviewColumns =
    'id, dish_id, author_name, rating, comment, reply, created_at';

class SupabaseDinerRepository implements DinerRepository {
  SupabaseDinerRepository(this._client, this._cache);

  final SupabaseClient _client;
  final MenuCache _cache;

  String get _userId =>
      _client.auth.currentUser?.id ??
      (throw const AppException('not_authenticated'));

  @override
  Future<TableSession> resolveTable(String token) => guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'resolve_table',
      params: {'token': token},
    );
    if (rows.isEmpty) throw const AppException('table_not_found');
    final row = rows.first as Json;
    return TableSession(
      token: token,
      tableLabel: row['table_label'] as String,
      restaurantId: row['restaurant_id'] as String,
      restaurantSlug: row['restaurant_slug'] as String,
    );
  });

  @override
  Future<Menu> menu(String slug) async {
    try {
      final menu = await guard(() async {
        final json = await _client
            .from('restaurants')
            .select('*, categories(*, dishes(*))')
            .eq('slug', slug)
            .eq('categories.is_active', true)
            .order('sort_order', referencedTable: 'categories')
            .single();
        return Menu.fromJson({
          'restaurant': json,
          'categories': json['categories'],
        });
      });
      await _cache.save(menu);
      return menu;
    } on AppException catch (error) {
      if (error.code != AppException.network.code) rethrow;
      return _cache.read(slug) ?? (throw error);
    }
  }

  @override
  Future<List<Review>> dishReviews(String dishId) => guard(() async {
    final rows = await _client
        .from('reviews')
        .select(reviewColumns)
        .eq('dish_id', dishId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(Review.fromJson).toList();
  });

  @override
  Future<String> placeOrder({
    required String tableToken,
    required List<CartLine> lines,
    required PaymentMethod paymentMethod,
    required int tipMinor,
    required int redeemPoints,
    required String note,
    required String clientRef,
  }) => guard(
    () => _client.rpc<String>(
      'place_order',
      params: {
        'table_token': tableToken,
        'items': [for (final line in lines) line.toOrderJson()],
        'payment_method': paymentMethod.wire,
        'tip_minor': tipMinor,
        'redeem_points': redeemPoints,
        'note': note,
        'client_ref': clientRef,
      },
    ),
  );

  @override
  Future<List<Order>> myOrders() => guard(() async {
    // Staff may also read their restaurant's orders, hence the explicit filter.
    final rows = await _client
        .from('orders')
        .select(orderColumns)
        .eq('user_id', _userId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(Order.fromJson).toList();
  });

  @override
  Stream<Order> watchOrder(String orderId) => liveQuery(
    _client,
    table: 'orders',
    column: 'id',
    value: orderId,
    fetch: () async => Order.fromJson(
      await _client
          .from('orders')
          .select(orderColumns)
          .eq('id', orderId)
          .single(),
    ),
  );

  @override
  Future<void> cancelOrder(String orderId) => guard(
    () => _client.rpc<void>(
      'set_order_status',
      params: {'order_id': orderId, 'status': OrderStatus.cancelled.wire},
    ),
  );

  @override
  Future<void> submitReview({
    required String orderId,
    required String dishId,
    required int rating,
    required String comment,
  }) => guard(
    () => _client.rpc<void>(
      'submit_review',
      params: {
        'order_id': orderId,
        'dish_id': dishId,
        'rating': rating,
        'comment': comment,
      },
    ),
  );

  Future<Map<String, int>> _points() async {
    if (_client.auth.currentUser == null) return const {};
    final rows = await _client.rpc<List<dynamic>>('my_points');
    return {
      for (final row in rows.cast<Json>())
        row['restaurant_id'] as String: row['points'] as int,
    };
  }

  @override
  Future<int> pointsAt(String restaurantId) =>
      guard(() async => (await _points())[restaurantId] ?? 0);

  @override
  Future<List<PointsBalance>> pointsBalances() => guard(() async {
    final points = await _points();
    if (points.isEmpty) return const [];
    final rows = await _client
        .from('restaurants')
        .select()
        .inFilter('id', points.keys.toList())
        .order('name');
    return [
      for (final restaurant in rows.map(Restaurant.fromJson))
        PointsBalance(restaurant: restaurant, points: points[restaurant.id]!),
    ];
  });

  @override
  Future<List<AppNotification>> notifications() => guard(() async {
    if (_client.auth.currentUser == null) return const [];
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(AppNotification.fromJson).toList();
  });

  @override
  Future<void> markNotificationsRead() => guard(
    () => _client
        .from('notifications')
        .update({'is_read': true})
        .eq('is_read', false),
  );

  @override
  Future<Profile> profile() => guard(() async {
    if (_client.auth.currentUser == null) return const Profile();
    return Profile.fromJson(
      await _client.from('profiles').select().eq('id', _userId).single(),
    );
  });

  @override
  Future<void> saveProfile(Profile profile) => guard(
    () => _client.from('profiles').update(profile.toJson()).eq('id', _userId),
  );
}
