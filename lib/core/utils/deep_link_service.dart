import 'dart:async';

/// Broadcasts incoming vless:// links to any active subscriber.
/// The app's ServerListCubit subscribes to this stream on creation.
class DeepLinkService {
  final _controller = StreamController<String>.broadcast();

  Stream<String> get linkStream => _controller.stream;

  void push(String vlessLink) {
    if (!_controller.isClosed) _controller.add(vlessLink);
  }

  void dispose() => _controller.close();
}
