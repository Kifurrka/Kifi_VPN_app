import 'dart:async';

/// Broadcasts incoming vless:// links to any active subscriber.
/// The app's ServerListCubit subscribes to this stream on creation.
class DeepLinkService {
  final _controller = StreamController<String>.broadcast();

  Stream<String> get linkStream => _controller.stream;

  final _vkTurnAccessController = StreamController<void>.broadcast();
  Stream<void> get vkTurnAccessChanged => _vkTurnAccessController.stream;

  void notifyVkTurnAccessChanged() {
    if (!_vkTurnAccessController.isClosed) {
      _vkTurnAccessController.add(null);
    }
  }

  void push(String vlessLink) {
    if (!_controller.isClosed) _controller.add(vlessLink);
  }

  void dispose() {
    _controller.close();
    _vkTurnAccessController.close();
  }
}
