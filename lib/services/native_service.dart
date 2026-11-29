import 'dart:io';

import 'package:flutter/services.dart';

class NativeService {
  static const _channel = MethodChannel('dev.hilva/native');
  static void Function(String)? _capture;
  static void Function(String)? _action;
  static void Function(List<String>)? _images;
  static void Function()? _inboxUpdated;

  static void _listen() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'capture':
          final text = call.arguments as String? ?? '';
          if (text.isNotEmpty) {
            _capture?.call(text);
          } else {
            _action?.call('quickCapture');
          }
          break;
        case 'quickCapture':
        case 'voiceCapture':
        case 'pasteCapture':
          _action?.call(call.method);
          break;
        case 'inboxUpdated':
          _inboxUpdated?.call();
          break;
        case 'images':
          _images?.call(List<String>.from(call.arguments as List));
          break;
      }
    });
  }

  static void onCapture(void Function(String) callback) {
    _capture = callback;
    _listen();
  }

  static void onAction(void Function(String) callback) {
    _action = callback;
    _listen();
  }

  static void onImages(void Function(List<String>) callback) {
    _images = callback;
    _listen();
  }

  static void onInboxUpdated(void Function() callback) {
    _inboxUpdated = callback;
    _listen();
  }

  static Future<String?> initialText() async {
    if (!Platform.isAndroid && !Platform.isWindows) return null;
    return _channel.invokeMethod<String>('initialText');
  }

  static Future<String?> initialAction() async {
    if (!Platform.isAndroid && !Platform.isWindows) return null;
    try {
      return await _channel.invokeMethod<String>('initialAction');
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> initialImages() async {
    if (!Platform.isAndroid) return [];
    return await _channel.invokeListMethod<String>('initialImages') ?? [];
  }

  static Future<void> installApk(String path) =>
      _channel.invokeMethod('installApk', path);

  static Future<void> openFile(String path) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('openFile', path);
  }

  static Future<void> updateWidgetCount(int activeCount) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updateWidgetCount', activeCount);
    } catch (_) {}
  }

  static Future<void> setAutoStart(bool enabled) =>
      _channel.invokeMethod('setAutoStart', enabled);

  static Future<void> setCloseToTray(bool enabled) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('setCloseToTray', enabled);
    } catch (_) {}
  }

  static Future<void> hideToTray() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('hideToTray');
    } catch (_) {}
  }
}
