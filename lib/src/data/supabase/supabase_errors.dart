import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_exception.dart';

/// Runs [action], turning every backend failure into an [AppException].
Future<T> guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (error) {
    throw toAppException(error);
  }
}

AppException toAppException(Object error) => switch (error) {
  AppException() => error,
  AuthRetryableFetchException() ||
  ClientException() ||
  TimeoutException() => AppException.network,
  AuthException(:final code) => AppException(code ?? 'unknown'),
  // Raised on purpose by our database functions: the message is the code.
  PostgrestException(code: 'P0001', :final message) => AppException(message),
  PostgrestException(code: 'PGRST116') => AppException.notFound,
  PostgrestException(code: '42501') => const AppException('forbidden'),
  PostgrestException(code: '23505') => const AppException('already_exists'),
  PostgrestException(code: '23514' || '22P02') => const AppException(
    'invalid_input',
  ),
  StorageException() => const AppException('upload_failed'),
  // dart:io's SocketException cannot be named here without breaking the web.
  _ when error.runtimeType.toString().contains('SocketException') =>
    AppException.network,
  _ => AppException.unknown,
};
