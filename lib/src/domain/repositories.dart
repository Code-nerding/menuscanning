import 'dart:typed_data';

import 'account.dart';
import 'cart.dart';
import 'enums.dart';
import 'menu.dart';
import 'order.dart';
import 'organization.dart';
import 'restaurant.dart';

// Everything the UI needs from a backend. Implementations throw AppException.

abstract interface class AuthRepository {
  AppUser? get currentUser;
  Stream<AppUser?> get userChanges;

  /// Fires when the user returns from a password-reset email.
  Stream<void> get passwordRecoveries;

  /// Signs in anonymously unless there is already a session.
  Future<void> ensureSession();

  Future<void> signIn(String email, String password);

  /// Creates an account, or upgrades the current anonymous session in place.
  /// Returns true when the address must be confirmed by email first.
  Future<bool> signUp(String name, String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> setPassword(String password);
  Future<void> signOut();
  Future<void> deleteAccount();
}

/// Everything a diner does.
abstract interface class DinerRepository {
  Future<TableSession> resolveTable(String token);
  Future<Menu> menu(String slug);
  Future<List<Review>> dishReviews(String dishId);

  /// [clientRef] identifies the attempt, so retrying never orders twice.
  /// Returns the order id.
  Future<String> placeOrder({
    required String tableToken,
    required List<CartLine> lines,
    required PaymentMethod paymentMethod,
    required int tipMinor,
    required int redeemPoints,
    required String note,
    required String clientRef,
  });
  Future<List<Order>> myOrders();
  Stream<Order> watchOrder(String orderId);
  Future<void> cancelOrder(String orderId);
  Future<void> submitReview({
    required String orderId,
    required String dishId,
    required int rating,
    required String comment,
  });

  Future<int> pointsAt(String restaurantId);
  Future<List<PointsBalance>> pointsBalances();
  Future<List<AppNotification>> notifications();
  Future<void> markNotificationsRead();
  Future<Profile> profile();
  Future<void> saveProfile(Profile profile);
}

/// Everything a restaurant's team does.
abstract interface class ConsoleRepository {
  Future<List<Organization>> organizations();
  Future<String> createOrganization(String name);

  Future<Restaurant> createRestaurant(Restaurant draft);
  Future<void> saveRestaurant(Restaurant restaurant);

  /// The menu including hidden categories and sold-out dishes.
  Future<List<MenuCategory>> menu(String restaurantId);
  Future<void> saveCategory(MenuCategory category);
  Future<void> deleteCategory(String id);
  Future<void> saveDish(Dish dish);
  Future<void> deleteDish(String id);
  Future<void> setDishAvailability(String dishId, bool available);
  Future<String> uploadImage(
    String restaurantId,
    Uint8List bytes,
    String mimeType,
  );

  Future<List<DiningTable>> tables(String restaurantId);
  Future<void> addTable(String restaurantId, String label);
  Future<void> setTableActive(String id, bool active);

  /// Issues a new QR token; previously printed codes stop working.
  Future<void> rotateTable(String id);
  Future<void> deleteTable(String id);

  /// Orders from the last day, newest first, updated live.
  Stream<List<Order>> watchOrders(String restaurantId);
  Future<void> setOrderStatus(String orderId, OrderStatus status);
  Future<void> recordPayment(String orderId, PaymentMethod method);

  Future<List<Review>> reviews(String restaurantId);
  Future<void> replyToReview(String reviewId, String reply);
  Future<Analytics> analytics(String restaurantId, int days);

  /// Returns how many diners were reached.
  Future<int> sendPromotion(String restaurantId, String title, String message);

  Future<List<Member>> members(String organizationId);
  Future<void> setRole(String organizationId, String userId, MemberRole role);
  Future<void> removeMember(String organizationId, String userId);
  Future<List<Invitation>> sentInvitations(String organizationId);
  Future<void> invite(String organizationId, String email, MemberRole role);
  Future<void> revokeInvitation(String id);
  Future<List<Invitation>> myInvitations();
  Future<void> answerInvitation(String id, {required bool accept});
}

/// The three repositories of one backend.
typedef Backend = ({
  AuthRepository auth,
  DinerRepository diner,
  ConsoleRepository console,
});
