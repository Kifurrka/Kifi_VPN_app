import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

/// App bar rebuilds only when ping/restore busy state or target changes.
bool serversAppBarBuildWhen(ServerListState previous, ServerListState current) {
  if (previous.runtimeType != current.runtimeType) return true;
  if (previous is! ServerListLoaded || current is! ServerListLoaded) {
    return previous != current;
  }
  return previous.isPinging != current.isPinging ||
      previous.pingingSourceGroupId != current.pingingSourceGroupId ||
      previous.isRestoringVpn != current.isRestoringVpn ||
      previous.servers.isEmpty != current.servers.isEmpty ||
      previous.pingTarget != current.pingTarget;
}

/// Body rebuilds when structure changes — not on incremental ping map updates.
bool serversBodyBuildWhen(ServerListState previous, ServerListState current) {
  if (previous.runtimeType != current.runtimeType) return true;
  if (previous is! ServerListLoaded || current is! ServerListLoaded) {
    return previous != current;
  }
  return previous.servers != current.servers ||
      previous.selectedServerId != current.selectedServerId ||
      previous.collapsedGroupIds != current.collapsedGroupIds ||
      previous.subscriptionGroupOrder != current.subscriptionGroupOrder ||
      previous.isPinging != current.isPinging ||
      previous.pingingSourceGroupId != current.pingingSourceGroupId ||
      previous.pingTarget != current.pingTarget ||
      previous.pingThresholds != current.pingThresholds ||
      previous.serverSortMode != current.serverSortMode ||
      previous.vkTurnProxySectionVisible != current.vkTurnProxySectionVisible ||
      previous.vkTurnProxyUnlocked != current.vkTurnProxyUnlocked ||
      previous.xhttpHiddenGroupIds != current.xhttpHiddenGroupIds ||
      previous.accountOwnedGroupIds != current.accountOwnedGroupIds;
}
