import 'package:flutter/services.dart';

/// Small named documents, encrypted on the phone with a key that never leaves
/// Android Keystore and kept out of cloud backups.
abstract class SecureStore {
  /// Present in [readAll] when a document could not be decrypted. The file is
  /// set aside on the phone, not deleted.
  static const damagedMarker = '!damaged';

  Future<Map<String, String>> readAll();

  /// Stores [value] under [name], or deletes it when [value] is null.
  Future<void> write(String name, String? value);

  Future<void> deleteAll();
}

class NativeSecureStore implements SecureStore {
  const NativeSecureStore();

  static const _channel = MethodChannel('shortcode.fintraqr.com/store');

  @override
  Future<Map<String, String>> readAll() async =>
      await _channel.invokeMapMethod<String, String>('readAll') ?? const {};

  @override
  Future<void> write(String name, String? value) =>
      _channel.invokeMethod<void>('write', {'name': name, 'value': value});

  @override
  Future<void> deleteAll() => _channel.invokeMethod<void>('deleteAll');
}

class MemorySecureStore implements SecureStore {
  MemorySecureStore([Map<String, String>? documents])
    : documents = documents ?? {};

  final Map<String, String> documents;

  @override
  Future<Map<String, String>> readAll() async => Map.of(documents);

  @override
  Future<void> write(String name, String? value) async =>
      value == null ? documents.remove(name) : documents[name] = value;

  @override
  Future<void> deleteAll() async => documents.clear();
}
