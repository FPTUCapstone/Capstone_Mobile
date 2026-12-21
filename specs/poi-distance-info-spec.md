# Spec: Bỏ dẫn đường tới POI, bản đồ chỉ để biết khoảng cách (Mobile)

- Ngày: 21/12/2026
- Thay phần "dẫn đường" trong `specs/poi-directions-mobile-spec.md` (Mobile#197). Phần xem tuyến được giữ và mở rộng.
- Quyết định của chủ đồ án (21/12/2026), giống Web (FE `specs/poi-distance-info-spec.md`):
  - Bỏ dẫn đường tới POI. Bản đồ chỉ để người dùng biết nơi đó xa bao nhiêu.
  - Giữ tuyến đường thật của Mapbox trên bản đồ.
  - Bổ sung: thời gian của mọi phương tiện cùng lúc và giờ đến dự kiến nếu đi ngay.
  - Không giữ cảnh báo giờ cấm xe phố cổ Hội An.

## Phạm vi

1. Xóa nút "Bắt đầu dẫn đường", màn `PoiNavigationPage`, `PoiNavigationCubit`, route
   `/traveler/pois/:id/navigate`, tham số `?navigate=1` và lời mời đăng nhập để dẫn đường.
2. Khung trong thẻ Vị trí đổi tên thành "Khoảng cách đến đây", nút "Xem khoảng cách từ vị trí của tôi".
   Nút tắt đầu trang "Chỉ đường" đổi thành "Xem khoảng cách".
3. Tính song song 2 tuyến Mapbox: đi bộ và xe (Mapbox không có hồ sơ xe máy nên xe máy dùng đường ô tô,
   gộp một dòng "Xe máy / Ô tô"). Mỗi dòng: quãng đường · thời gian · "Nếu đi ngay, đến khoảng HH:mm" (giờ Việt Nam).
4. Chạm một dòng thì bản đồ vẽ tuyến của phương tiện đó. Mặc định "Xe máy / Ô tô"; nếu tuyến này lỗi mà đi bộ được
   thì chọn đi bộ. Một phương tiện lỗi thì dòng đó ghi lý do. Cả hai lỗi thì hiện lỗi như cũ và nút "Thử lại".
5. Giữ nguyên: tự tính khi đã có quyền vị trí và trong 50 km (không tự hỏi quyền); xa hơn chỉ ghi khoảng cách
   đường chim bay; MSG46/MSG36 và nút mở cài đặt; tuyến chỉ nằm trong bộ nhớ (Mapbox §2.10.1).
6. Bỏ cảnh báo phố cổ Hội An (dưới địa chỉ và trong khung) và câu "Tuyến xe máy được ước tính theo đường ô tô".

## Ngoài phạm vi

- UC-13 (dẫn đường theo lịch trình Active) giữ nguyên, kể cả `MapboxDirectionsRepositoryImpl`.
- Không đổi Backend.

## Tiêu chí nghiệm thu

- Chi tiết POI không còn chữ "dẫn đường"; liên kết cũ `/explore/poi/{id}?navigate=1` mở trang chi tiết bình thường.
- Có quyền vị trí và ở gần: thấy 2 dòng có quãng đường, thời gian, giờ đến; tuyến vẽ trên bản đồ, không hỏi quyền.
- Chạm "Đi bộ" thì bản đồ đổi sang tuyến đi bộ, không gọi Mapbox thêm.
