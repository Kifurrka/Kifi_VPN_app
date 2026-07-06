import 'package:equatable/equatable.dart';

/// Result of importing a subscription URL (servers + skip stats).
class SubscriptionImportResult extends Equatable {
  final int importedCount;
  final int unknownSkipped;
  final int parseFailed;
  final bool vkTurnUnlocked;
  final SubscriptionImportErrorCode? errorCode;

  const SubscriptionImportResult({
    required this.importedCount,
    this.unknownSkipped = 0,
    this.parseFailed = 0,
    this.vkTurnUnlocked = false,
    this.errorCode,
  });

  bool get hasSkips => unknownSkipped > 0 || parseFailed > 0;

  int get totalSkipped => unknownSkipped + parseFailed;

  @override
  List<Object?> get props =>
      [importedCount, unknownSkipped, parseFailed, vkTurnUnlocked, errorCode];
}

enum SubscriptionImportErrorCode {
  invalidVkTurnLink,
}
