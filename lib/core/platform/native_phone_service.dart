import 'package:flutter/services.dart';

class DialSim {
  const DialSim({required this.id, required this.slot, required this.carrier});

  factory DialSim.fromMap(Map<Object?, Object?> map) => DialSim(
    id: map['id'] as String,
    slot: map['slot'] as int,
    carrier: map['carrier'] as String? ?? '',
  );

  final String id;
  final int slot;
  final String carrier;

  String get label => 'SIM ${slot + 1}';
}

class DialStatus {
  const DialStatus({
    this.hasPhoneLine = true,
    this.canCall = false,
    this.sims = const [],
  });

  /// False on a tablet or phone without a usable SIM.
  final bool hasPhoneLine;
  final bool canCall;

  /// Empty when Android will not list them.
  final List<DialSim> sims;
}

/// Why a code was not dialled. Nothing was sent in any of these cases.
enum DialFailure { permissionDenied, noPhoneLine, chooseSim, failed }

class DialException implements Exception {
  const DialException(this.failure, {this.message, this.sims = const []});

  final DialFailure failure;
  final String? message;
  final List<DialSim> sims;
}

class NativePhoneService {
  static const _channel = MethodChannel('shortcode.fintraqr.com/phone');

  const NativePhoneService();

  static List<DialSim> _sims(Object? value) => [
    for (final sim in value as List<Object?>? ?? const [])
      DialSim.fromMap(sim! as Map<Object?, Object?>),
  ];

  Future<DialStatus> dialStatus() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('dialStatus');
      return DialStatus(
        hasPhoneLine: map?['hasPhoneLine'] as bool? ?? true,
        canCall: map?['canCall'] as bool? ?? false,
        sims: _sims(map?['sims']),
      );
    } on MissingPluginException {
      return const DialStatus();
    }
  }

  /// Runs the USSD code straight away, asking for phone permission the first
  /// time. Success means Android accepted the call, not that anyone was paid.
  Future<void> placeCall(String code, {String? simId}) async {
    try {
      await _channel.invokeMethod<void>('placeCall', {
        'code': code,
        'simId': simId,
      });
    } on PlatformException catch (error) {
      throw switch (error.code) {
        'PERMISSION_DENIED' => const DialException(
          DialFailure.permissionDenied,
        ),
        'NO_PHONE_LINE' => const DialException(DialFailure.noPhoneLine),
        'CHOOSE_SIM' => DialException(
          DialFailure.chooseSim,
          sims: _sims(error.details),
        ),
        _ => DialException(DialFailure.failed, message: error.message),
      };
    } on MissingPluginException {
      throw const DialException(DialFailure.failed);
    }
  }

  /// Opens the phone app with the code filled in. The person presses call.
  Future<void> openDialer(String code) async {
    await _channel.invokeMethod<void>('dial', {'code': code});
  }

  Future<void> openAppSettings() =>
      _channel.invokeMethod<void>('openAppSettings');

  Future<String?> pickContactPhone() {
    return _channel.invokeMethod<String>('pickContactPhone');
  }

  Future<void> shareText(String text) async {
    await _channel.invokeMethod<void>('shareText', {'text': text});
  }

  Future<void> shareImage(
    Uint8List png, {
    required String name,
    required String title,
  }) => _channel.invokeMethod<void>('shareImage', {
    'bytes': png,
    'name': name,
    'title': title,
  });

  /// Returns false when the person backed out of choosing a place.
  Future<bool> saveImage(Uint8List png, {required String name}) async =>
      await _channel.invokeMethod<bool>('saveImage', {
        'bytes': png,
        'name': name,
      }) ??
      false;

  /// Text shared to Shortcode from another app, once.
  Future<String?> takeSharedText() async {
    try {
      return await _channel.invokeMethod<String>('takeSharedText');
    } on MissingPluginException {
      return null;
    }
  }

  void onSharedText(void Function()? listener) {
    _channel.setMethodCallHandler(
      listener == null
          ? null
          : (call) async {
              if (call.method == 'sharedTextReady') listener();
            },
    );
  }

  /// Asks for the phone's own lock.
  Future<bool> unlock() async =>
      await _channel.invokeMethod<bool>('unlock') ?? false;

  Future<void> openUrl(String url) async {
    await _channel.invokeMethod<void>('openUrl', {'url': url});
  }
}
