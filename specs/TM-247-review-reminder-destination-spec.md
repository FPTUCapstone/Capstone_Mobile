# TM-247: Nhắc đánh giá mở thẳng màn viết đánh giá (App)

Nguồn: Jira TM-247 ("FE/Mobile: kiểm tra hiển thị và điều hướng loại thông báo mới"), UC-33, BR-91, BR-92. Người dùng yêu cầu sửa trực tiếp ngày 11/12/2026 sau nghiệm thu.

## Hiện trạng
Thông báo `TripReviewReminder` ("Bạn thấy chuyến đi thế nào?") mở Lịch sử chuyến đi ở tab "Sắp tới", không có đơn vừa hoàn thành.

## Thay đổi
- `TripReviewReminder` có `relatedEntityType=Booking` và id hợp lệ → `/traveler/reviews/commerceBooking/{id}`.
- `TripDepartureReminder` và các loại thông báo khác giữ nguyên đích.
- Màn đánh giá vẫn tự kiểm tra quyền: đơn đã đánh giá thì hiện đánh giá cũ, đơn không đủ điều kiện thì không cho gửi.
- Không đổi API, không đổi nội dung thông báo.

## Tiêu chí nghiệm thu
- Test điều hướng: nhắc đánh giá, nhắc khởi hành, thiếu id (về Lịch sử chuyến đi).
- Nghiệm thu thật: mở nhắc đánh giá của đơn `Completed` chưa đánh giá → màn viết đánh giá của đúng đơn.
