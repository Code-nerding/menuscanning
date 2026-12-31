import 'enums.dart';
import 'restaurant.dart';

class Plan {
  const Plan({
    required this.code,
    required this.name,
    required this.maxRestaurants,
    required this.maxDishes,
    required this.maxMembers,
    required this.hasAnalytics,
    required this.hasPromotions,
  });

  factory Plan.fromJson(Json json) => Plan(
    code: json['code'] as String,
    name: json['name'] as String,
    maxRestaurants: json['max_restaurants'] as int,
    maxDishes: json['max_dishes'] as int,
    maxMembers: json['max_members'] as int,
    hasAnalytics: json['has_analytics'] as bool,
    hasPromotions: json['has_promotions'] as bool,
  );

  final String code;
  final String name;
  final int maxRestaurants;
  final int maxDishes;
  final int maxMembers;
  final bool hasAnalytics;
  final bool hasPromotions;
}

/// A tenant, as seen by one of its members.
class Organization {
  const Organization({
    required this.id,
    required this.name,
    required this.plan,
    required this.role,
    required this.restaurants,
    this.isSuspended = false,
  });

  final String id;
  final String name;
  final Plan plan;

  /// The signed-in member's role.
  final MemberRole role;
  final List<Restaurant> restaurants;
  final bool isSuspended;
}

class Member {
  const Member({
    required this.userId,
    required this.displayName,
    required this.email,
    required this.role,
  });

  factory Member.fromJson(Json json) => Member(
    userId: json['user_id'] as String,
    displayName: json['display_name'] as String,
    email: json['email'] as String? ?? '',
    role: enumByWire(MemberRole.values, json['role'] as String),
  );

  final String userId;
  final String displayName;
  final String email;
  final MemberRole role;
}

/// Seen by owners as an [email] still to answer, and by the invitee as an
/// [organizationName] to join.
class Invitation {
  const Invitation({
    required this.id,
    required this.role,
    this.email = '',
    this.organizationName = '',
  });

  factory Invitation.fromJson(Json json) => Invitation(
    id: json['id'] as String,
    role: enumByWire(MemberRole.values, json['role'] as String),
    email: json['email'] as String? ?? '',
    organizationName: json['organization_name'] as String? ?? '',
  );

  final String id;
  final MemberRole role;
  final String email;
  final String organizationName;
}

class DaySales {
  const DaySales(this.day, this.revenueMinor, this.orderCount);

  final DateTime day;
  final int revenueMinor;
  final int orderCount;
}

class DishSales {
  const DishSales(this.name, this.quantity, this.revenueMinor);

  final String name;
  final int quantity;
  final int revenueMinor;
}

class Analytics {
  const Analytics({
    required this.revenueMinor,
    required this.orderCount,
    required this.dinerCount,
    required this.byDay,
    required this.topDishes,
  });

  factory Analytics.fromJson(Json json) => Analytics(
    revenueMinor: json['revenue_minor'] as int,
    orderCount: json['order_count'] as int,
    dinerCount: json['diner_count'] as int,
    byDay: [
      for (final day in (json['by_day'] as List).cast<Json>())
        DaySales(
          DateTime.parse(day['day'] as String),
          day['revenue_minor'] as int,
          day['order_count'] as int,
        ),
    ],
    topDishes: [
      for (final dish in (json['top_dishes'] as List).cast<Json>())
        DishSales(
          dish['name'] as String,
          dish['quantity'] as int,
          dish['revenue_minor'] as int,
        ),
    ],
  );

  final int revenueMinor;
  final int orderCount;
  final int dinerCount;
  final List<DaySales> byDay;
  final List<DishSales> topDishes;

  int get averageOrderMinor =>
      orderCount == 0 ? 0 : (revenueMinor / orderCount).round();
}
