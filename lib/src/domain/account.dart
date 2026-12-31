import 'enums.dart';
import 'restaurant.dart';

class AppUser {
  const AppUser({required this.id, this.email, required this.isAnonymous});

  final String id;
  final String? email;

  /// Diners can order without signing up; the session can become a full
  /// account later and keeps its orders and points.
  final bool isAnonymous;
}

class Profile {
  const Profile({
    this.displayName = '',
    this.diets = const {},
    this.avoid = const {},
    this.marketingOptIn = false,
  });

  factory Profile.fromJson(Json json) {
    final preferences = json['preferences'] as Json;
    return Profile(
      displayName: json['display_name'] as String,
      diets: Diet.fromNames(preferences['diets']).toSet(),
      avoid: Allergen.fromNames(preferences['avoid']).toSet(),
      marketingOptIn: json['marketing_opt_in'] as bool,
    );
  }

  final String displayName;

  /// Pre-applied as menu filters.
  final Set<Diet> diets;
  final Set<Allergen> avoid;
  final bool marketingOptIn;

  Json toJson() => {
    'display_name': displayName,
    'preferences': {
      'diets': [for (final diet in diets) diet.name],
      'avoid': [for (final allergen in avoid) allergen.name],
    },
    'marketing_opt_in': marketingOptIn,
  };
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.createdAt,
    this.message = '',
    this.orderId,
    this.isRead = false,
  });

  factory AppNotification.fromJson(Json json) => AppNotification(
    id: json['id'] as String,
    type: enumByWire(NotificationType.values, json['type'] as String),
    title: json['title'] as String,
    message: json['message'] as String,
    orderId: json['order_id'] as String?,
    isRead: json['is_read'] as bool,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
  );

  final String id;
  final NotificationType type;
  final String title;
  final String message;
  final String? orderId;
  final bool isRead;
  final DateTime createdAt;
}

class Review {
  const Review({
    required this.id,
    required this.dishId,
    required this.authorName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.reply,
  });

  factory Review.fromJson(Json json) => Review(
    id: json['id'] as String,
    dishId: json['dish_id'] as String,
    authorName: json['author_name'] as String,
    rating: json['rating'] as int,
    comment: json['comment'] as String,
    reply: json['reply'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
  );

  final String id;
  final String dishId;
  final String authorName;
  final int rating;
  final String comment;
  final String? reply;
  final DateTime createdAt;
}

class PointsBalance {
  const PointsBalance({required this.restaurant, required this.points});

  final Restaurant restaurant;
  final int points;
}
