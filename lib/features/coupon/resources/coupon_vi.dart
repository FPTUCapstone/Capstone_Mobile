/// Tài nguyên ngôn ngữ Tiếng Việt tập trung cho tính năng Quản lý mã giảm giá
/// (UC-38, UC-39). Không hardcode chuỗi hiển thị trực tiếp trong widget.
abstract final class CouponVi {
  // Màn hình danh sách (OperatorCouponsView)
  static const listTitle = 'Mã khuyến mãi';
  static const createCouponButton = 'Tạo mã giảm giá';
  static const emptyTitle = 'Chưa có mã khuyến mãi';
  static const emptyMessage =
      'Hiện chưa có mã khuyến mãi nào. Bạn có thể tạo mã ưu đãi mới cho các gói tour của mình.';
  static const emptyFilteredTitle = 'Không có mã phù hợp';
  static const emptyFilteredMessage =
      'Không có mã giảm giá nào thuộc trạng thái đang chọn.';
  static const loadListError = 'Không thể tải danh sách mã khuyến mãi.';
  static const retry = 'Thử lại';
  static String countSummary(int count) => '$count mã giảm giá';

  // Chip lọc trạng thái
  static const filterAll = 'Tất cả';
  static const filterActive = 'Đang áp dụng';
  static const filterInactive = 'Tạm ngưng';
  static const filterScheduled = 'Sắp diễn ra';
  static const filterExpired = 'Hết hạn';

  // Badge trạng thái
  static const statusActive = 'ĐANG ÁP DỤNG';
  static const statusInactive = 'TẠM NGƯNG';
  static const statusScheduled = 'SẮP DIỄN RA';
  static const statusExpired = 'HẾT HẠN';

  // Nhãn thẻ danh sách
  static const editButton = 'Chỉnh sửa';
  static const deactivateButton = 'Tạm ngưng';
  static const activateButton = 'Kích hoạt';
  static String expiredPrefix(String date) => 'Đã hết hạn: $date';
  static String validUntilPrefix(String date) => 'Hạn dùng: $date';
  static String usageProgress(int used, int? limit) =>
      limit != null ? 'Đã dùng $used / $limit lượt' : 'Đã dùng $used lượt';

  // Màn hình cập nhật (UpdateCouponPage)
  static const updateTitle = 'Cập nhật mã giảm giá';
  static const loadDetailError = 'Không thể tải thông tin mã giảm giá.';
  static const immutableNote = 'Mã & loại giảm cố định sau khi tạo';
  static const usageProgressLabel = 'Tiến độ lượt dùng';
  static String usageProgressCompact(int used, int? limit) =>
      limit != null ? '$used / $limit lượt' : '$used lượt (Không giới hạn)';
  static const deactivateCouponAction = 'Tạm ngưng mã';
  static const reactivateCouponAction = 'Kích hoạt lại';
  static const extendQuickAction = 'Gia hạn';
  static String expiredGuidance(String date) =>
      'Mã đã hết hạn ($date) — gia hạn ngày kết thúc rồi lưu để kích hoạt lại.';
  static String bookingPreservationBanner(int usedCount) =>
      '$usedCount đơn đã áp dụng không bị ảnh hưởng. Mọi thay đổi chỉ áp dụng cho đơn đặt mới.';

  // Các mục form
  static const sectionOfferInfo = 'Thông tin ưu đãi';
  static const fieldCampaignName = 'Tên chương trình';
  static const fieldDiscountTypePrefix = 'Loại giảm giá: ';
  static const discountTypePercentage = 'Theo phần trăm (%)';
  static const discountTypeFlat = 'Số tiền cố định (VND)';
  static const fieldDiscountPercent = 'Mức giảm (%)';
  static const fieldDiscountFlat = 'Mức giảm (VND)';
  static const fieldMaxDiscount = 'Mức giảm tối đa (VND)';
  static const fieldMinOrder = 'Đơn hàng tối thiểu (VND)';

  static const sectionScheduleLimits = 'Thời gian & giới hạn';
  static const startLabelLocked = 'Bắt đầu (đã khóa)';
  static const startLabel = 'Bắt đầu';
  static const endLabel = 'Kết thúc';
  static const fieldUsageLimit = 'Tổng số lượt dùng';
  static const fieldPerUserLimit = 'Giới hạn mỗi khách';
  static const unlimitedHint = 'Không giới hạn';

  static String sectionTours(int selectedCount) =>
      'Tour áp dụng ($selectedCount)';
  static const selectAllTours = 'Chọn tất cả';
  static const clearAllTours = 'Bỏ chọn';
  static const noEligibleTours = 'Không có tour đã duyệt khả dụng.';
  static const searchToursLabel = 'Tìm tour đã duyệt';
  static String tourBasePriceOnly(String formattedPrice) =>
      'Giá cơ bản: $formattedPrice';

  // Thanh hành động cố định ở đáy
  static const cancelButton = 'Hủy';
  static const saveButton = 'Lưu thay đổi';
  static const savingButton = 'Đang lưu thay đổi…';

  // Bottom Sheet xác nhận trạng thái (Coastal Heritage)
  static const deactivateSheetTitle = 'Tạm ngưng mã giảm giá?';
  static const activateSheetTitle = 'Kích hoạt lại mã giảm giá?';
  static String deactivateSheetBody(String code) =>
      'Mã $code sẽ ngừng áp dụng cho các đơn đặt tour mới ngay lập tức.';
  static String deactivateSheetPreservation(int usedCount) =>
      '$usedCount đơn đặt tour đã áp dụng mã trước đó vẫn giữ nguyên mức giảm giá.';
  static String activateSheetBody(String code) =>
      'Mã $code sẽ được mở lại (Đang áp dụng hoặc Sắp diễn ra tùy lịch hiệu lực) để du khách sử dụng khi thanh toán.';
  static const confirmDeactivateButton = 'Tạm ngưng';
  static const confirmActivateButton = 'Kích hoạt lại';

  // Thông báo kiểm tra hợp lệ (Validation)
  static const errorNameRequired = 'Vui lòng nhập tên chương trình.';
  static String errorNameMaxLength(int max) => 'Tên tối đa $max ký tự.';
  static const errorPositiveIntegerOptional =
      'Nhập số nguyên lớn hơn 0, hoặc để trống.';
  static String errorUsageLimitBelowUsed(int usedCount) =>
      'Giới hạn lượt dùng không thể nhỏ hơn số lượt đã dùng ($usedCount).';
  static String errorPositiveRequired(String label) => '$label phải lớn hơn 0.';
  static String errorPositiveRange(String label, num max) =>
      '$label phải nằm trong khoảng từ 1 đến $max.';
  static const errorNonNegativeMoney =
      'Nhập số tiền không âm với tối đa 2 chữ số thập phân.';
  static const errorInvalidDateRange =
      'Thời gian kết thúc phải sau thời gian bắt đầu và ở trong tương lai.';
  static const errorFlatExceedsMinOrder =
      'Mức giảm cố định không thể vượt quá đơn hàng tối thiểu.';
  static const errorSelectAtLeastOneTour =
      'Vui lòng chọn ít nhất một tour đã duyệt.';
  static const labelDiscount = 'Mức giảm';
  static const labelMaxDiscount = 'Mức giảm tối đa';
  static const pickStartDateHelp = 'Chọn ngày bắt đầu';
  static const pickEndDateHelp = 'Chọn ngày kết thúc';
  static const pickTimeHelp = 'Chọn giờ áp dụng';
  static const pickerConfirm = 'Xác nhận';
}
