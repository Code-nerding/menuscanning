import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/app_exception.dart';
import '../../domain/account.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/order.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import 'live_query.dart';
import 'supabase_diner_repository.dart' show orderColumns, reviewColumns;
import 'supabase_errors.dart';

class SupabaseConsoleRepository implements ConsoleRepository {
  SupabaseConsoleRepository(this._client);

  static const _bucket = 'menu-media';

  final SupabaseClient _client;

  /// Row-level security hides rows the user may not change, so an update that
  /// touches nothing means "not allowed" rather than success.
  Future<void> _update(String table, String id, Json values) => guard(() async {
    final rows = await _client
        .from(table)
        .update(values)
        .eq('id', id)
        .select('id');
    if (rows.isEmpty) throw const AppException('forbidden');
  });

  Future<void> _delete(String table, String id) => guard(() async {
    final rows = await _client.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw const AppException('forbidden');
  });

  @override
  Future<List<Organization>> organizations() => guard(() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    final rows = await _client
        .from('memberships')
        .select('role, organizations(*, plans(*), restaurants(*))')
        .eq('user_id', user.id)
        .order('created_at', ascending: true);
    return [
      for (final row in rows)
        if (row['organizations'] case final Json json)
          Organization(
            id: json['id'] as String,
            name: json['name'] as String,
            isSuspended: json['is_suspended'] as bool,
            plan: Plan.fromJson(json['plans'] as Json),
            role: enumByWire(MemberRole.values, row['role'] as String),
            restaurants: [
              for (final restaurant in json['restaurants'] as List)
                Restaurant.fromJson(restaurant as Json),
            ]..sort((a, b) => a.name.compareTo(b.name)),
          ),
    ];
  });

  @override
  Future<String> createOrganization(String name) => guard(
    () => _client.rpc<String>('create_organization', params: {'name': name}),
  );

  @override
  Future<Restaurant> createRestaurant(Restaurant draft) => guard(
    () async => Restaurant.fromJson(
      await _client
          .from('restaurants')
          .insert({
            'organization_id': draft.organizationId,
            ...draft.settingsToJson(),
          })
          .select()
          .single(),
    ),
  );

  @override
  Future<void> saveRestaurant(Restaurant restaurant) =>
      _update('restaurants', restaurant.id, restaurant.settingsToJson());

  @override
  Future<List<MenuCategory>> menu(String restaurantId) => guard(() async {
    final rows = await _client
        .from('categories')
        .select('*, dishes(*)')
        .eq('restaurant_id', restaurantId)
        .order('sort_order', ascending: true);
    return rows.map(MenuCategory.fromJson).toList();
  });

  @override
  Future<void> saveCategory(MenuCategory category) => category.id.isEmpty
      ? guard(
          () => _client.from('categories').insert({
            'restaurant_id': category.restaurantId,
            ...category.editableToJson(),
          }),
        )
      : _update('categories', category.id, category.editableToJson());

  @override
  Future<void> deleteCategory(String id) => _delete('categories', id);

  @override
  Future<void> saveDish(Dish dish) => dish.id.isEmpty
      ? guard(
          () => _client.from('dishes').insert({
            'restaurant_id': dish.restaurantId,
            ...dish.editableToJson(),
          }),
        )
      : _update('dishes', dish.id, dish.editableToJson());

  @override
  Future<void> deleteDish(String id) => _delete('dishes', id);

  @override
  Future<void> setDishAvailability(String dishId, bool available) => guard(
    () => _client.rpc<void>(
      'set_dish_availability',
      params: {'dish_id': dishId, 'available': available},
    ),
  );

  @override
  Future<String> uploadImage(
    String restaurantId,
    Uint8List bytes,
    String mimeType,
  ) => guard(() async {
    final extension = mimeType.split('/').last;
    final path = '$restaurantId/${const Uuid().v4()}.$extension';
    final bucket = _client.storage.from(_bucket);
    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mimeType, cacheControl: '31536000'),
    );
    return bucket.getPublicUrl(path);
  });

  @override
  Future<List<DiningTable>> tables(String restaurantId) => guard(() async {
    final rows = await _client
        .from('dining_tables')
        .select()
        .eq('restaurant_id', restaurantId)
        .order('created_at', ascending: true);
    return rows.map(DiningTable.fromJson).toList();
  });

  @override
  Future<void> addTable(String restaurantId, String label) => guard(
    () => _client.from('dining_tables').insert({
      'restaurant_id': restaurantId,
      'label': label,
    }),
  );

  @override
  Future<void> setTableActive(String id, bool active) =>
      _update('dining_tables', id, {'is_active': active});

  @override
  Future<void> rotateTable(String id) =>
      _update('dining_tables', id, {'qr_token': const Uuid().v4()});

  @override
  Future<void> deleteTable(String id) => _delete('dining_tables', id);

  @override
  Stream<List<Order>> watchOrders(String restaurantId) => liveQuery(
    _client,
    table: 'orders',
    column: 'restaurant_id',
    value: restaurantId,
    fetch: () async {
      final since = DateTime.now().toUtc().subtract(const Duration(days: 1));
      final rows = await _client
          .from('orders')
          .select(orderColumns)
          .eq('restaurant_id', restaurantId)
          .gte('created_at', since.toIso8601String())
          .order('created_at', ascending: false);
      return rows.map(Order.fromJson).toList();
    },
  );

  @override
  Future<void> setOrderStatus(String orderId, OrderStatus status) => guard(
    () => _client.rpc<void>(
      'set_order_status',
      params: {'order_id': orderId, 'status': status.wire},
    ),
  );

  @override
  Future<void> recordPayment(String orderId, PaymentMethod method) => guard(
    () => _client.rpc<void>(
      'record_payment',
      params: {'order_id': orderId, 'method': method.wire},
    ),
  );

  @override
  Future<List<Review>> reviews(String restaurantId) => guard(() async {
    final rows = await _client
        .from('reviews')
        .select(reviewColumns)
        .eq('restaurant_id', restaurantId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(Review.fromJson).toList();
  });

  @override
  Future<void> replyToReview(String reviewId, String reply) =>
      _update('reviews', reviewId, {'reply': reply});

  @override
  Future<Analytics> analytics(String restaurantId, int days) => guard(
    () async => Analytics.fromJson(
      await _client.rpc<Json>(
        'restaurant_analytics',
        params: {'restaurant_id': restaurantId, 'days': days},
      ),
    ),
  );

  @override
  Future<int> sendPromotion(
    String restaurantId,
    String title,
    String message,
  ) => guard(
    () => _client.rpc<int>(
      'send_promotion',
      params: {
        'restaurant_id': restaurantId,
        'title': title,
        'message': message,
      },
    ),
  );

  @override
  Future<List<Member>> members(String organizationId) => guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_members',
      params: {'organization_id': organizationId},
    );
    return rows.cast<Json>().map(Member.fromJson).toList();
  });

  @override
  Future<void> setRole(String organizationId, String userId, MemberRole role) =>
      guard(() async {
        final rows = await _client
            .from('memberships')
            .update({'role': role.wire})
            .eq('organization_id', organizationId)
            .eq('user_id', userId)
            .select('user_id');
        if (rows.isEmpty) throw const AppException('forbidden');
      });

  @override
  Future<void> removeMember(String organizationId, String userId) => guard(
    () => _client
        .from('memberships')
        .delete()
        .eq('organization_id', organizationId)
        .eq('user_id', userId),
  );

  @override
  Future<List<Invitation>> sentInvitations(String organizationId) =>
      guard(() async {
        final rows = await _client
            .from('invitations')
            .select()
            .eq('organization_id', organizationId)
            .order('created_at', ascending: true);
        return rows.map(Invitation.fromJson).toList();
      });

  @override
  Future<void> invite(String organizationId, String email, MemberRole role) =>
      guard(
        () => _client.from('invitations').insert({
          'organization_id': organizationId,
          'email': email.trim().toLowerCase(),
          'role': role.wire,
        }),
      );

  @override
  Future<void> revokeInvitation(String id) => _delete('invitations', id);

  @override
  Future<List<Invitation>> myInvitations() => guard(() async {
    final rows = await _client.rpc<List<dynamic>>('my_invitations');
    return rows.cast<Json>().map(Invitation.fromJson).toList();
  });

  @override
  Future<void> answerInvitation(String id, {required bool accept}) => guard(
    () => _client.rpc<void>(
      'answer_invitation',
      params: {'invitation_id': id, 'accept': accept},
    ),
  );
}
