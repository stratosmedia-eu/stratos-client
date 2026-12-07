import 'package:flutter/widgets.dart';

// PoC (poc/no-firebase): Firebase removed, push is a no-op. The original
// implementation is in git history (parent commit).
class PushMessagingService extends ChangeNotifier {
  /// Always false: no push token is ever registered.
  bool get isRegistered => false;

  Future<void> registerWithCurrentToken() async {}

  Future<void> unregister({bool deleteToken = false}) async {}
}
