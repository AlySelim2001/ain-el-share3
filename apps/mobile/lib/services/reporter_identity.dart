import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Provides a stable, non-identifying reporter pseudonym.
/// Convention matches the PWA (apps/pwa/src/outbox.ts reporterHash):
/// - a random UUIDv7 device id is generated once and persisted in secure storage
/// - only SHA-256("ain-el-share3:<deviceId>") leaves the device
/// No raw PII or device identifier is included in report payloads.
class ReporterIdentity {
  static const storageKey = 'ain-el-share3-device-id';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Computes the reporter hash for a given stable device id.
  /// Format: lowercase hex SHA-256, 64 chars.
  static String hashForDeviceId(String deviceId) {
    final bytes = utf8.encode('ain-el-share3:$deviceId');
    return sha256.convert(bytes).toString();
  }

  /// Returns the persisted device id, creating and storing one if missing.
  static Future<String> getOrCreateDeviceId({
    FlutterSecureStorage? storage,
  }) async {
    final s = storage ?? _storage;
    final existing = await s.read(key: storageKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = const Uuid().v7();
    await s.write(key: storageKey, value: id);
    return id;
  }

  /// Returns the stable reporter hash for this install.
  static Future<String> getReporterHash({
    FlutterSecureStorage? storage,
  }) async {
    final deviceId = await getOrCreateDeviceId(storage: storage);
    return hashForDeviceId(deviceId);
  }
}
