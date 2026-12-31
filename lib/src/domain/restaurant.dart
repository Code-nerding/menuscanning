typedef Json = Map<String, dynamic>;

class Restaurant {
  const Restaurant({
    required this.id,
    required this.organizationId,
    required this.name,
    required this.slug,
    this.description = '',
    this.address = '',
    this.phone = '',
    this.currency = 'USD',
    this.timezone = 'UTC',
    this.brandColor = '#FE6D00',
    this.logoUrl,
    this.taxRateBp = 0,
    this.pricesIncludeTax = true,
    this.loyaltyEarnBp = 0,
    this.acceptsOrders = true,
    this.isPublished = true,
  });

  factory Restaurant.fromJson(Json json) => Restaurant(
    id: json['id'] as String,
    organizationId: json['organization_id'] as String,
    name: json['name'] as String,
    slug: json['slug'] as String,
    description: json['description'] as String,
    address: json['address'] as String,
    phone: json['phone'] as String,
    currency: json['currency'] as String,
    timezone: json['timezone'] as String,
    brandColor: json['brand_color'] as String,
    logoUrl: json['logo_url'] as String?,
    taxRateBp: json['tax_rate_bp'] as int,
    pricesIncludeTax: json['prices_include_tax'] as bool,
    loyaltyEarnBp: json['loyalty_earn_bp'] as int,
    acceptsOrders: json['accepts_orders'] as bool,
    isPublished: json['is_published'] as bool,
  );

  final String id;
  final String organizationId;
  final String name;
  final String slug;
  final String description;
  final String address;
  final String phone;
  final String currency;
  final String timezone;
  final String brandColor;
  final String? logoUrl;

  /// Basis points: 1800 is 18%.
  final int taxRateBp;
  final bool pricesIncludeTax;

  /// Share of spend returned as points, in basis points.
  final int loyaltyEarnBp;
  final bool acceptsOrders;
  final bool isPublished;

  Json toJson() => {
    'id': id,
    'organization_id': organizationId,
    ...settingsToJson(),
  };

  /// The columns a manager may change.
  Json settingsToJson() => {
    'name': name,
    'slug': slug,
    'description': description,
    'address': address,
    'phone': phone,
    'currency': currency,
    'timezone': timezone,
    'brand_color': brandColor,
    'logo_url': logoUrl,
    'tax_rate_bp': taxRateBp,
    'prices_include_tax': pricesIncludeTax,
    'loyalty_earn_bp': loyaltyEarnBp,
    'accepts_orders': acceptsOrders,
    'is_published': isPublished,
  };

  static String slugify(String name) => name
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

class DiningTable {
  const DiningTable({
    required this.id,
    required this.label,
    required this.qrToken,
    this.isActive = true,
  });

  factory DiningTable.fromJson(Json json) => DiningTable(
    id: json['id'] as String,
    label: json['label'] as String,
    qrToken: json['qr_token'] as String,
    isActive: json['is_active'] as bool,
  );

  final String id;
  final String label;
  final String qrToken;
  final bool isActive;
}

/// The table a diner scanned; ordering is only possible from one.
class TableSession {
  const TableSession({
    required this.token,
    required this.tableLabel,
    required this.restaurantId,
    required this.restaurantSlug,
  });

  final String token;
  final String tableLabel;
  final String restaurantId;
  final String restaurantSlug;
}
