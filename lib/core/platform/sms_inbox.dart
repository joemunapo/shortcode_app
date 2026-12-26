import 'package:flutter/services.dart';

/// Transient input only. Never serialise or log message text.
class InboxMessage {
  const InboxMessage(this.id, this.date, this.sender, this.body);

  final int id;
  final int date;
  final String sender;
  final String body;
}

class SmsInbox {
  const SmsInbox();
  static const _channel = MethodChannel('shortcode/preview-inbox');
  static const sender = '+263164USD';

  Future<bool> permission({bool ask = false}) async =>
      await _channel.invokeMethod<bool>('permission', ask) ?? false;

  Future<void> listen(void Function()? callback) async {
    _channel.setMethodCallHandler(
      callback == null
          ? null
          : (call) async {
              if (call.method == 'changed') callback();
            },
    );
    await _channel.invokeMethod<void>('listen', callback != null);
  }

  Future<List<InboxMessage>> read(int since, int after) async {
    final rows = await _channel.invokeListMethod<List<Object?>>('next', {
      'since': since,
      'after': after,
    });
    return [
      for (final row in rows!)
        InboxMessage(
          row[0] as int,
          row[1] as int,
          row[2] as String,
          row[3] as String,
        ),
    ];
  }
}
