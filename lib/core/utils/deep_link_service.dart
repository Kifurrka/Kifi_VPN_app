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

  final _yandexOAuthCodeController = StreamController<String>.broadcast();
  Stream<String> get yandexOAuthCodeStream => _yandexOAuthCodeController.stream;

  void pushYandexOAuthCode(String code) {
    if (!_yandexOAuthCodeController.isClosed) {
      _yandexOAuthCodeController.add(code);
    }
  }

  // Account lives behind the header's morph-expand panel, not a route — a
  // returning OAuth redirect can't "navigate to /account" to surface itself
  // like it used to. This tells the header's account button to open itself
  // (if it isn't already) so the already-mounted AccountPage inside can
  // pick up the pending code from storage.
  final _openAccountPanelController = StreamController<void>.broadcast();
  Stream<void> get openAccountPanelRequests =>
      _openAccountPanelController.stream;

  void requestOpenAccountPanel() {
    if (!_openAccountPanelController.isClosed) {
      _openAccountPanelController.add(null);
    }
  }

  void push(String vlessLink) {
    if (!_controller.isClosed) _controller.add(vlessLink);
  }

  void dispose() {
    _controller.close();
    _vkTurnAccessController.close();
    _yandexOAuthCodeController.close();
    _openAccountPanelController.close();
  }
}
