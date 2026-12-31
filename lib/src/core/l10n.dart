import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../l10n/app_localizations.dart';
import '../domain/enums.dart';
import 'app_exception.dart';
import 'money.dart';

export '../../l10n/app_localizations.dart';

extension LocalizedContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
  String get language => Localizations.localeOf(this).languageCode;
  String money(int minor, String currency) =>
      Money.format(minor, currency, locale: language);
}

const localizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  // Flutter ships no Kinyarwanda strings for its own widgets (date pickers,
  // tooltips), so those fall back to English.
  _EnglishFallback<MaterialLocalizations>(GlobalMaterialLocalizations.delegate),
  _EnglishFallback<CupertinoLocalizations>(
    GlobalCupertinoLocalizations.delegate,
  ),
  GlobalWidgetsLocalizations.delegate,
];

const languageNames = {'en': 'English', 'fr': 'Français', 'rw': 'Ikinyarwanda'};

class _EnglishFallback<T> extends LocalizationsDelegate<T> {
  const _EnglishFallback(this._delegate);

  final LocalizationsDelegate<T> _delegate;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => _delegate.load(
    _delegate.isSupported(locale) ? locale : const Locale('en'),
  );

  @override
  bool shouldReload(_EnglishFallback<T> old) => false;
}

extension EnumLabels on AppLocalizations {
  String diet(Diet diet) => dietName(diet.name);
  String allergen(Allergen allergen) => allergenName(allergen.name);

  String orderStatus(OrderStatus status) => switch (status) {
    OrderStatus.pending => statusPending,
    OrderStatus.confirmed => statusConfirmed,
    OrderStatus.preparing => statusPreparing,
    OrderStatus.ready => statusReady,
    OrderStatus.served => statusServed,
    OrderStatus.cancelled => statusCancelled,
    OrderStatus.refunded => statusRefunded,
  };

  String paymentMethod(PaymentMethod method) => switch (method) {
    PaymentMethod.cash => cash,
    PaymentMethod.card => card,
    PaymentMethod.momo => momo,
  };

  String error(Object error) => switch (error) {
    AppException(:final code) => switch (code) {
      'network' => errorNetwork,
      'not_found' || 'order_not_found' => errorNotFound,
      'table_not_found' => errorTable,
      'dish_unavailable' => errorDishUnavailable,
      'invalid_options' => errorOptions,
      'insufficient_points' => errorPoints,
      'orders_paused' => ordersPaused,
      'too_many_open_orders' => errorTooManyOrders,
      'invalid_transition' => errorTooLate,
      'already_reviewed' => errorReviewed,
      'review_not_allowed' => errorReview,
      'invalid_credentials' => errorCredentials,
      'user_already_exists' || 'email_exists' => errorEmailTaken,
      'weak_password' => errorWeakPassword,
      'email_not_confirmed' => errorEmailUnconfirmed,
      _ => _consoleErrors[code] ?? errorUnknown,
    },
    _ => errorUnknown,
  };
}

/// The console is English-only for now.
const _consoleErrors = {
  'forbidden': 'Your role does not allow this. Ask an owner or manager.',
  'already_exists': 'That name is already taken. Choose another.',
  'invalid_input': 'Some values are not valid. Check the form and try again.',
  'invalid_timezone': 'Enter a timezone such as Africa/Kigali.',
  'account_required': 'Create an account first.',
  'last_owner':
      'An organization needs an owner. Make someone else an owner first.',
  'too_many_organizations': 'You already own the maximum of 5 organizations.',
  'plan_limit_restaurants':
      'Your plan has no room for another restaurant. Upgrade to add more.',
  'plan_limit_dishes':
      'Your plan has no room for another dish. Upgrade to add more.',
  'plan_limit_members':
      'This organization has reached its team limit. Ask the owner to upgrade.',
  'plan_feature_analytics': 'Insights are part of the Growth plan.',
  'plan_feature_promotions': 'Promotions are part of the Growth plan.',
  'promotion_rate_limited': 'You can send one promotion a day.',
  'invitation_not_found': 'This invitation is no longer valid.',
  'payment_not_allowed': 'This order is already settled.',
  'upload_failed':
      'The image was not uploaded. Use a JPG, PNG or WebP under 5 MB.',
};
