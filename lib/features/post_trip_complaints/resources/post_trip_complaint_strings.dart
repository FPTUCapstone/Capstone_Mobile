import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/post_trip_complaint.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/validation/post_trip_complaint_validation.dart';

abstract final class PostTripComplaintStrings {
  static String categoryLabel(PostTripComplaintReasonCategory category) =>
      switch (category) {
        PostTripComplaintReasonCategory.itineraryNotAsAdvertised =>
          'Lịch trình không đúng như mô tả',
        PostTripComplaintReasonCategory.serviceQuality => 'Chất lượng dịch vụ',
        PostTripComplaintReasonCategory.guideOrStaffConduct =>
          'Thái độ hướng dẫn viên hoặc nhân viên',
        PostTripComplaintReasonCategory.safetyIssue => 'Vấn đề an toàn',
        PostTripComplaintReasonCategory.scheduleChangeOrDelay =>
          'Thay đổi lịch trình hoặc chậm trễ',
        PostTripComplaintReasonCategory.other => 'Khác',
      };
  static String statusLabel(String status) => switch (status) {
    'AwaitingOperatorResponse' => 'Chờ đơn vị điều hành phản hồi',
    'AwaitingTravelerResponse' => 'Chờ phản hồi của bạn',
    'AwaitingOperatorReconsideration' => 'Chờ đơn vị tổ chức tour xem xét lại',
    'Approved' => 'Đã duyệt hoàn tiền',
    'Declined' => 'Đã từ chối',
    'Expired' => 'Đã hết hạn',
    'AwaitingStaffReview' => 'Chờ nhân viên xem xét',
    'AwaitingStaffEvidence' => 'Chờ bổ sung bằng chứng',
    'OperatorResponded' => 'Đơn vị điều hành đã phản hồi',
    'UnderReview' || 'UnderAdminReview' => 'Đang được xem xét',
    'Escalated' => 'Đã chuyển xử lý cấp cao',
    'Submitted' => 'Đã gửi',
    'InProgress' => 'Đang xử lý',
    'Resolved' => 'Đã giải quyết',
    'Rejected' => 'Bị từ chối',
    'Closed' => 'Đã đóng',
    _ => status.replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (m) => '${m[1]} ${m[2]}',
    ),
  };

  static const _proposalEntryStatuses = <String>{
    'AwaitingTravelerResponse',
    'AwaitingOperatorReconsideration',
    'Approved',
    'Declined',
    'Expired',
    'AwaitingStaffReview',
    'AwaitingStaffEvidence',
  };

  static bool hasPartialRefundProposalEntry(String status) =>
      _proposalEntryStatuses.contains(status);

  static bool needsTravelerProposalAction(String status) =>
      status == 'AwaitingTravelerResponse';

  static const reviewRefundProposal = 'Xem & phản hồi đề xuất hoàn tiền';
  static const viewRefundProposal = 'Xem đề xuất hoàn tiền';
  static const proposalCalloutTitle =
      'Đơn vị tổ chức tour đã gửi đề xuất hoàn tiền một phần';
  static const proposalCalloutDescription =
      'Xem số tiền đề xuất, thời hạn phản hồi và chọn Chấp nhận hoặc Đề xuất mức khác.';
  static const proposalReadOnlyTitle = 'Đề xuất hoàn tiền một phần';
  static const proposalReadOnlyDescription =
      'Xem lại chi tiết số tiền đề xuất và trạng thái thương lượng hiện tại.';
  static String validationMessage(PostTripComplaintValidationMessage issue) =>
      switch (issue) {
        PostTripComplaintValidationMessage.requiredDetail => detailRequired,
        PostTripComplaintValidationMessage.detailTooLong =>
          'Nội dung khiếu nại không được vượt quá 2.000 ký tự.',
        PostTripComplaintValidationMessage.unsupportedType =>
          'Chỉ hỗ trợ tệp JPG, PNG, WebP hoặc PDF.',
        PostTripComplaintValidationMessage.fileTooLarge =>
          'Mỗi tệp minh chứng phải có dung lượng lớn hơn 0 và không quá 10 MB.',
        PostTripComplaintValidationMessage.tooManyFiles =>
          'Bạn có thể đính kèm tối đa 5 tệp minh chứng.',
        PostTripComplaintValidationMessage.totalTooLarge =>
          'Tổng dung lượng các tệp minh chứng không được vượt quá 30 MB.',
        PostTripComplaintValidationMessage.missingFileData =>
          'Không thể đọc tệp này. Vui lòng xóa và chọn lại.',
      };
  static const title = 'Gửi khiếu nại sau chuyến đi';
  static const myComplaints = 'Khiếu nại của tôi';
  static const submit = 'Gửi khiếu nại';
  static const amend = 'Bổ sung minh chứng';
  static const download = 'Tải minh chứng';
  static const retry = 'Thử lại';
  static const windowClosed = 'Đã quá thời hạn gửi khiếu nại.';
  static const existing = 'Đơn đặt tour này đã có khiếu nại.';
  static const systemError =
      'TripMate không thể hoàn tất yêu cầu của bạn. Vui lòng thử lại.';
  static const invalidEvidence =
      'Vui lòng chọn tệp JPG, PNG, WebP hoặc PDF đúng giới hạn cho phép.';
  static const tooManyEvidence =
      'Bạn chỉ có thể đính kèm tối đa 5 tệp minh chứng.';
  static const evidenceTooLarge =
      'Mỗi tệp minh chứng tối đa 10 MB và tổng dung lượng không quá 30 MB.';
  static const evidenceTypeInvalid = 'Chỉ hỗ trợ tệp JPG, PNG, WebP và PDF.';
  static const evidenceDataUnavailable =
      'Không thể đọc tệp đã chọn. Vui lòng chọn lại.';
  static const downloadUnavailable =
      'Không thể mở minh chứng. Vui lòng thử tải lại.';
  static const detailRequired = 'Vui lòng nhập nội dung khiếu nại.';
  static const submitted = 'Khiếu nại của bạn đã được gửi.';
  static const evidenceAdded = 'Đã bổ sung minh chứng thành công.';
  static const escalatedToStaff =
      'Đã gửi yêu cầu phân xử tới nhân viên TripMate.';
  static const escalateTitle = 'Không đồng ý với quyết định từ chối?';
  static const escalateDescription =
      'Bạn có thể yêu cầu nhân viên TripMate xem xét lại chính hồ sơ khiếu nại này (không tạo khiếu nại mới).';
  static const escalateButton = 'Yêu cầu TripMate phân xử';
  static const escalateSubmitting = 'Đang gửi yêu cầu...';
  static const escalationReasonLabel = 'Lý do yêu cầu phân xử';
  static const escalationReasonHint =
      'Nêu rõ vì sao bạn không đồng ý với lý do từ chối và dẫn chứng liên quan…';
  static const escalationReasonRequired =
      'Vui lòng nhập lý do yêu cầu phân xử (tối đa 1.000 ký tự).';
}
