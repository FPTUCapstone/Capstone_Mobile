# Plan: Nội dung chi tiết POI trên Mobile — Phần A (POI-DETAIL-MOBILE)

Spec: `specs/poi-detail-content-mobile-spec.md` (v0.2, duyệt 21/12/2026). Branch `feature/poi-detail-content` từ develop `fb16c2d`.
Chủ đồ án yêu cầu làm liền mạch; mỗi bước vẫn có test trước/kèm theo. Phần B (mọi thứ gọi Mapbox Directions) chưa làm.

| # | Việc | File | Kiểm chứng |
|---|---|---|---|
| 1 | Vùng phố đi bộ + khung giờ (giống web) | `domain/services/pedestrian_zones.dart` | `pedestrian_zones_test.dart` |
| 2 | Entity guide + đọc `visitTips`, `phoneNumber`, `websiteUrl`, `guide` theo quy tắc web (nguồn https còn hạn, giá VND chưa hết hạn) | `domain/entities/poi_guide.dart`, `data/models/poi_guide_model.dart`, `poi_detail.dart`, `poi_detail_model.dart` | `poi_guide_model_test.dart` (fixture production POI 1, 356) |
| 3 | Thẻ Mẹo tham quan, Thông tin tham quan (nguồn + ngày kiểm tra), Liên hệ (gọi, web), cảnh báo phố đi bộ | `presentation/widgets/poi_detail_content_cards.dart` | `poi_detail_page_content_test.dart` |
| 4 | Thẻ Vị trí: bản đồ nhỏ có ghim (Maps SDK), "Xem trên bản đồ" toàn màn hình, "Sao chép địa chỉ" | `presentation/widgets/poi_location_card.dart` | `poi_detail_page_content_test.dart` |
| 5 | Gắn vào trang; tách `PoiSectionCard`; đổi "Điểm nổi bật" (tag) → "Từ khoá" | `presentation/pages/poi_detail_page.dart`, `widgets/poi_section_card.dart` | test trang chi tiết cũ + mới |
| 6 | Kiểm tra cuối | — | `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` |

Ghi chú môi trường: analysis server của Dart lỗi khi đường dẫn có ký tự tiếng Việt; chạy `flutter analyze`/`flutter test` từ ổ `subst` có đường dẫn ASCII.
