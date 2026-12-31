import 'enums.dart';
import 'restaurant.dart';

/// Text overrides per language: `{fr: {name: ..., description: ...}}`.
typedef Translations = Map<String, Map<String, String>>;

Translations _translations(Object? json) => {
  for (final MapEntry(:key, :value) in ((json as Map?) ?? const {}).entries)
    key as String: Map<String, String>.from(value as Map),
};

String _translated(Translations all, String language, String field, String or) {
  final text = all[language]?[field]?.trim() ?? '';
  return text.isEmpty ? or : text;
}

class DishOption {
  const DishOption({required this.id, required this.name, this.priceMinor = 0});

  factory DishOption.fromJson(Json json) => DishOption(
    id: json['id'] as String,
    name: json['name'] as String,
    priceMinor: (json['price_minor'] as num).toInt(),
  );

  final String id;
  final String name;
  final int priceMinor;

  Json toJson() => {'id': id, 'name': name, 'price_minor': priceMinor};
}

/// A choice on a dish, such as size (pick exactly one) or extras (up to three).
class OptionGroup {
  const OptionGroup({
    required this.id,
    required this.name,
    required this.min,
    required this.max,
    required this.options,
  });

  factory OptionGroup.fromJson(Json json) => OptionGroup(
    id: json['id'] as String,
    name: json['name'] as String,
    min: (json['min'] as num).toInt(),
    max: (json['max'] as num).toInt(),
    options: [
      for (final option in json['options'] as List)
        DishOption.fromJson(option as Json),
    ],
  );

  final String id;
  final String name;
  final int min;
  final int max;
  final List<DishOption> options;

  bool get isSingleChoice => max == 1;
  bool get isRequired => min > 0;

  Json toJson() => {
    'id': id,
    'name': name,
    'min': min,
    'max': max,
    'options': [for (final option in options) option.toJson()],
  };
}

class Dish {
  const Dish({
    required this.id,
    required this.restaurantId,
    required this.categoryId,
    required this.name,
    required this.priceMinor,
    this.description = '',
    this.translations = const {},
    this.imageUrl,
    this.videoUrl,
    this.dietary = const [],
    this.allergens = const [],
    this.calories,
    this.optionGroups = const [],
    this.isAvailable = true,
    this.isPopular = false,
    this.sortOrder = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
  });

  factory Dish.fromJson(Json json) => Dish(
    id: json['id'] as String,
    restaurantId: json['restaurant_id'] as String,
    categoryId: json['category_id'] as String,
    name: json['name'] as String,
    description: json['description'] as String,
    translations: _translations(json['translations']),
    priceMinor: json['price_minor'] as int,
    imageUrl: json['image_url'] as String?,
    videoUrl: json['video_url'] as String?,
    dietary: Diet.fromNames(json['dietary']),
    allergens: Allergen.fromNames(json['allergens']),
    calories: json['calories'] as int?,
    optionGroups: [
      for (final group in json['option_groups'] as List)
        OptionGroup.fromJson(group as Json),
    ],
    isAvailable: json['is_available'] as bool,
    isPopular: json['is_popular'] as bool,
    sortOrder: json['sort_order'] as int,
    ratingSum: json['rating_sum'] as int,
    ratingCount: json['rating_count'] as int,
  );

  final String id;
  final String restaurantId;
  final String categoryId;
  final String name;
  final String description;
  final Translations translations;
  final int priceMinor;
  final String? imageUrl;
  final String? videoUrl;
  final List<Diet> dietary;
  final List<Allergen> allergens;
  final int? calories;
  final List<OptionGroup> optionGroups;
  final bool isAvailable;
  final bool isPopular;
  final int sortOrder;
  final int ratingSum;
  final int ratingCount;

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;

  String nameIn(String language) =>
      _translated(translations, language, 'name', name);
  String descriptionIn(String language) =>
      _translated(translations, language, 'description', description);

  /// The columns a manager may write; ratings are maintained by the database.
  Json editableToJson() => {
    'category_id': categoryId,
    'name': name,
    'description': description,
    'translations': translations,
    'price_minor': priceMinor,
    'image_url': imageUrl,
    'video_url': videoUrl,
    'dietary': [for (final diet in dietary) diet.name],
    'allergens': [for (final allergen in allergens) allergen.name],
    'calories': calories,
    'option_groups': [for (final group in optionGroups) group.toJson()],
    'is_available': isAvailable,
    'is_popular': isPopular,
    'sort_order': sortOrder,
  };

  Json toJson() => {
    'id': id,
    'restaurant_id': restaurantId,
    ...editableToJson(),
    'rating_sum': ratingSum,
    'rating_count': ratingCount,
  };

  Dish copyWith({bool? isAvailable, int? ratingSum, int? ratingCount}) =>
      Dish.fromJson({
        ...toJson(),
        'is_available': ?isAvailable,
        'rating_sum': ?ratingSum,
        'rating_count': ?ratingCount,
      });
}

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.restaurantId,
    required this.name,
    this.translations = const {},
    this.sortOrder = 0,
    this.isActive = true,
    this.dishes = const [],
  });

  factory MenuCategory.fromJson(Json json) => MenuCategory(
    id: json['id'] as String,
    restaurantId: json['restaurant_id'] as String,
    name: json['name'] as String,
    translations: _translations(json['translations']),
    sortOrder: json['sort_order'] as int,
    isActive: json['is_active'] as bool,
    dishes: [
      for (final dish in (json['dishes'] as List?) ?? const [])
        Dish.fromJson(dish as Json),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
  );

  final String id;
  final String restaurantId;
  final String name;
  final Translations translations;
  final int sortOrder;
  final bool isActive;
  final List<Dish> dishes;

  String nameIn(String language) =>
      _translated(translations, language, 'name', name);

  Json editableToJson() => {
    'name': name,
    'translations': translations,
    'sort_order': sortOrder,
    'is_active': isActive,
  };

  Json toJson() => {
    'id': id,
    'restaurant_id': restaurantId,
    ...editableToJson(),
    'dishes': [for (final dish in dishes) dish.toJson()],
  };

  MenuCategory withDishes(List<Dish> dishes) => MenuCategory(
    id: id,
    restaurantId: restaurantId,
    name: name,
    translations: translations,
    sortOrder: sortOrder,
    isActive: isActive,
    dishes: dishes,
  );
}

/// A restaurant with its whole menu. Serialisable so it can be kept offline.
class Menu {
  const Menu({
    required this.restaurant,
    required this.categories,
    this.isOffline = false,
  });

  factory Menu.fromJson(Json json, {bool isOffline = false}) => Menu(
    restaurant: Restaurant.fromJson(json['restaurant'] as Json),
    categories: [
      for (final category in json['categories'] as List)
        MenuCategory.fromJson(category as Json),
    ],
    isOffline: isOffline,
  );

  final Restaurant restaurant;
  final List<MenuCategory> categories;

  /// True when this copy came from the device because the network failed.
  final bool isOffline;

  Json toJson() => {
    'restaurant': restaurant.toJson(),
    'categories': [for (final category in categories) category.toJson()],
  };

  /// Keeps dishes that match every diet, contain none of [without] and mention
  /// [query]; categories left empty are dropped.
  List<MenuCategory> filtered({
    String query = '',
    Set<Diet> diets = const {},
    Set<Allergen> without = const {},
    String language = 'en',
  }) {
    final needle = query.trim().toLowerCase();
    bool matches(Dish dish) =>
        diets.every(dish.dietary.contains) &&
        !without.any(dish.allergens.contains) &&
        (needle.isEmpty ||
            '${dish.name} ${dish.nameIn(language)} '
                    '${dish.descriptionIn(language)}'
                .toLowerCase()
                .contains(needle));
    return [
      for (final category in categories)
        if (category.dishes.where(matches).toList() case final dishes
            when dishes.isNotEmpty)
          category.withDishes(dishes),
    ];
  }
}
