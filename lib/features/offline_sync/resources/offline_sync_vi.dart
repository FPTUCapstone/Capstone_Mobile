import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';

/// Vietnamese presentation strings for UC-70 Synchronize Offline Trip Data
/// (SRS §3.10.3: MSG154, MSG155, MSG156, MSG128, MSG106, MSG32, MSG127, MSG125).
abstract final class OfflineSyncVi {
  static const screenTitle = 'Đồng bộ dữ liệu ngoại tuyến';
  static const syncNow = 'Đồng bộ ngay';
  static const later = 'Để sau';
  static const retryFailed = 'Thử lại bản ghi lỗi';
  static const viewTrip = 'Xem chuyến đi';
  static const dismiss = 'Đóng';
  static const acknowledge = 'Xác nhận';
  static const acknowledgeAll = 'Xác nhận tất cả';
  static const clearRejected = 'Xóa khỏi danh sách';
  static const clearAllRejected = 'Xóa tất cả đã xem';
  static const signInAgain = 'Đăng nhập lại';

  static const onlineLabel = 'Đã kết nối mạng';
  static const offlineLabel = 'Đang ngoại tuyến';
  static const syncingLabel = 'Đang đồng bộ dữ liệu chuyến đi…';
  static const postponedHint =
      'Đã tạm hoãn đồng bộ. Dữ liệu vẫn được giữ an toàn trên thiết bị.';

  // SRS §5.3 Messages (localized consistently with TripMate Mobile)
  /// MSG154
  static String msg154Synced(int syncedCount) =>
      'Đã đồng bộ thành công $syncedCount bản ghi.';

  /// MSG155
  static String msg155Conflicts(int conflictCount) =>
      'Đã xử lý $conflictCount xung đột theo dữ liệu máy chủ. '
      'Mở danh sách xung đột để xem giá trị cục bộ và giá trị đã áp dụng.';

  /// MSG156
  static String msg156Rejected(int rejectedCount) =>
      '$rejectedCount bản ghi ngoại tuyến không thể đồng bộ và đang được lưu '
      'trong mục Bản ghi bị từ chối.';

  /// MSG128
  static const msg128Empty =
      'Không có bản ghi ngoại tuyến nào đang chờ đồng bộ.';

  /// MSG106
  static const msg106ConnectionLost =
      'Mất kết nối mạng trong quá trình đồng bộ. Các bản ghi chưa gửi xong '
      'vẫn được giữ lại để tiếp tục khi có mạng.';

  /// MSG32
  static const msg32TripUnavailable =
      'Lịch trình hoặc chuyến đi này không còn tồn tại hoặc không còn hoạt động.';

  /// MSG127
  static const msg127SystemFailure =
      'TripMate tạm thời không thể đồng bộ dữ liệu. Vui lòng kiểm tra kết nối '
      'và thử lại.';

  /// MSG125 / SRS 2.a1
  static const msg125SessionExpired =
      'Phiên đăng nhập đã hết hạn. Dữ liệu ngoại tuyến vẫn được giữ an toàn; '
      'vui lòng đăng nhập lại để tiếp tục đồng bộ.';

  static const storageLimitExceeded =
      'Đã đạt giới hạn 150 MB cho dữ liệu ngoại tuyến. Vui lòng đồng bộ hoặc '
      'xóa bớt dữ liệu cũ trước khi lưu thêm.';

  static const batchTooLarge =
      'Số lượng bản ghi trong một lô vượt quá giới hạn cho phép.';

  static const batchIdConflict =
      'Mã lô đồng bộ bị xung đột. Vui lòng thử đồng bộ lại.';

  static const conflictNotFound =
      'Không tìm thấy mục xung đột này trên máy chủ.';

  static String bannerPendingOnline(int count) =>
      'Có $count bản ghi ngoại tuyến đang chờ đồng bộ.';

  static String bannerPendingOffline(int count) =>
      'Đang ngoại tuyến · Đã lưu tạm $count bản ghi chuyến đi.';

  static String bannerConflictsOnly(int count) =>
      'Có $count xung đột đồng bộ cần bạn xem và xác nhận.';

  static String bannerRejectedOnly(int count) =>
      'Có $count bản ghi ngoại tuyến bị từ chối cần kiểm tra.';

  static String recordTypeLabel(OfflineSyncRecordType? type, [String? raw]) {
    return switch (type) {
      OfflineSyncRecordType.gpsPoint => 'Tọa độ GPS',
      OfflineSyncRecordType.itemReached => 'Đánh dấu đã đến điểm dừng',
      OfflineSyncRecordType.itemSkipped => 'Bỏ qua điểm dừng',
      OfflineSyncRecordType.departed => 'Rời điểm dừng',
      OfflineSyncRecordType.finished => 'Kết thúc chuyến đi',
      OfflineSyncRecordType.note => 'Ghi chú chuyến đi',
      OfflineSyncRecordType.photo => 'Ảnh chụp chuyến đi',
      null => raw?.isNotEmpty == true ? raw! : 'Bản ghi chuyến đi',
    };
  }

  static String itemStatusValueLabel(String raw) => switch (raw) {
    'Reached' => 'Đã đến',
    'Skipped' => 'Đã bỏ qua',
    'Pending' => 'Chưa đến',
    'Navigating' => 'Đang di chuyển',
    'Exploring' => 'Đang tham quan',
    'Completed' => 'Đã kết thúc',
    'Interrupted' => 'Đã tạm dừng khẩn cấp',
    _ => raw,
  };

  static String fieldLabel(String field) => switch (field) {
    'ItemStatus' => 'Trạng thái điểm dừng',
    _ => field,
  };

  static String reasonCodeMessage(String reasonCode) => switch (reasonCode) {
    OfflineSyncReasonCodes.unsupportedRecordType =>
      'Loại bản ghi này chưa được hỗ trợ đồng bộ ngoại tuyến.',
    OfflineSyncReasonCodes.incompleteRecord =>
      'Bản ghi thiếu thông tin bắt buộc hoặc không hợp lệ.',
    OfflineSyncReasonCodes.invalidCoordinates =>
      'Tọa độ GPS nằm ngoài phạm vi hợp lệ.',
    OfflineSyncReasonCodes.capturedInFuture =>
      'Thời gian ghi nhận vượt quá đồng hồ máy chủ. Vui lòng kiểm tra lại giờ thiết bị.',
    OfflineSyncReasonCodes.capturedBeforeSessionStart =>
      'Bản ghi có thời điểm trước khi phiên dẫn đường bắt đầu.',
    OfflineSyncReasonCodes.capturedAfterSessionEnd =>
      'Bản ghi được tạo sau khi phiên dẫn đường đã kết thúc hoặc hết hạn.',
    OfflineSyncReasonCodes.sessionInterrupted =>
      'Chuyến đi đã bị tạm dừng khẩn cấp nên không thể ghi bổ sung.',
    OfflineSyncReasonCodes.sessionCompleted =>
      'Phiên dẫn đường đã kết thúc trên máy chủ nên thay đổi trạng thái mới bị từ chối.',
    OfflineSyncReasonCodes.itemNotInSnapshot =>
      'Điểm dừng hoặc hoạt động này không còn tồn tại trong lịch trình hiện tại.',
    OfflineSyncReasonCodes.clientRecordIdReused =>
      'Mã định danh bản ghi đã được sử dụng cho một phiên chuyến đi khác.',
    OfflineSyncReasonCodes.sessionUnavailable => msg32TripUnavailable,
    _ => 'Bản ghi không thể áp dụng trên máy chủ.',
  };

  static String formatHoChiMinh(DateTime utc) {
    final local = utc.toUtc().add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
