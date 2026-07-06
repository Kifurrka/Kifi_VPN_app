/// How servers are ordered within each subscription group on the Nodes screen.
enum ServerSortMode {
  subscriptionOrder,
  nodePing,
  targetPing;

  static ServerSortMode fromName(String? name) => switch (name) {
        'nodePing' => ServerSortMode.nodePing,
        'targetPing' => ServerSortMode.targetPing,
        _ => ServerSortMode.subscriptionOrder,
      };
}
