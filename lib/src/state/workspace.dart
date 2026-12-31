import 'package:flutter/foundation.dart';

import '../domain/enums.dart';
import '../domain/organization.dart';
import '../domain/repositories.dart';
import '../domain/restaurant.dart';

/// The organizations the signed-in user works for, shared by console pages.
class Workspace extends ChangeNotifier {
  Workspace(this._console);

  final ConsoleRepository _console;

  List<Organization> _organizations = const [];

  List<Organization> get organizations => _organizations;

  Future<void> load() async {
    _organizations = await _console.organizations();
    notifyListeners();
  }

  /// The restaurant and the user's place in it, or null without access.
  ({Organization organization, Restaurant restaurant})? find(String id) {
    for (final organization in _organizations) {
      for (final restaurant in organization.restaurants) {
        if (restaurant.id == id) {
          return (organization: organization, restaurant: restaurant);
        }
      }
    }
    return null;
  }
}

extension OrganizationAccess on Organization {
  bool get canManage => role.atLeast(MemberRole.manager);
  bool get isOwner => role == MemberRole.owner;
}
