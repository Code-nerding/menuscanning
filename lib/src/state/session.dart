import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/account.dart';
import '../domain/repositories.dart';

/// Who is using the app, and in which language.
class Session extends ChangeNotifier {
  Session(this._auth, this._preferences) : _user = _auth.currentUser {
    _userSubscription = _auth.userChanges.listen((user) {
      _user = user;
      notifyListeners();
    });
    _recoverySubscription = _auth.passwordRecoveries.listen((_) {
      isRecoveringPassword = true;
      notifyListeners();
    });
  }

  static const _localeKey = 'locale';

  final AuthRepository _auth;
  final SharedPreferences _preferences;
  late final StreamSubscription<AppUser?> _userSubscription;
  late final StreamSubscription<void> _recoverySubscription;
  AppUser? _user;

  /// True after following a reset link, until a new password is set.
  var isRecoveringPassword = false;

  AppUser? get user => _user;
  bool get hasAccount => !(_user?.isAnonymous ?? true);

  /// Null follows the device.
  Locale? get locale => switch (_preferences.getString(_localeKey)) {
    final code? => Locale(code),
    null => null,
  };

  set locale(Locale? value) {
    if (value != null) {
      unawaited(_preferences.setString(_localeKey, value.languageCode));
      notifyListeners();
    }
  }

  Future<void> setPassword(String password) async {
    await _auth.setPassword(password);
    isRecoveringPassword = false;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_userSubscription.cancel());
    unawaited(_recoverySubscription.cancel());
    super.dispose();
  }
}
