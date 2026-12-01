import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../router/app_router.dart';

part 'update_service.g.dart';

@JS('window.applyServiceWorkerUpdate')
external void _applyServiceWorkerUpdate();

@JS('window._swUpdatePending')
external JSBoolean? get _swUpdatePending;

@JS('window.onServiceWorkerUpdateCallback')
external set _onServiceWorkerUpdateCallback(JSFunction? callback);

@Riverpod(keepAlive: true)
void updateListener(Ref ref) {
  void showUpdateSnackBar() {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(
            'A new update for EWUMate is ready!',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          action: SnackBarAction(
            label: 'RELOAD',
            textColor: const Color(0xFFD4AF37),
            onPressed: () => _applyServiceWorkerUpdate(),
          ),
          duration: const Duration(days: 1),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1E293B),
        ),
      );
  }

  _onServiceWorkerUpdateCallback = showUpdateSnackBar.toJS;

  try {
    if (_swUpdatePending?.toDart == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showUpdateSnackBar());
    }
  } catch (_) {}
}
