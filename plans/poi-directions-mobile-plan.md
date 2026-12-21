# Plan: Xem tuyến và dẫn đường riêng tới POI — Mobile Phần B (POI-DIRECTIONS-MOBILE)

Spec: `specs/poi-directions-mobile-spec.md` (v1.0, duyệt 21/12/2026). Branch `feature/poi-directions-navigation` từ `21367eb`.
Chủ đồ án yêu cầu làm liền mạch; mỗi bước viết test trước.

| # | Việc | File (`lib/features/poi/…`) | Kiểm chứng |
|---|---|---|---|
| 1 | Quy tắc đến nơi, lệch tuyến, ngưỡng 50 km, định dạng quãng/thời gian | `domain/services/poi_guidance_rules.dart` | `poi_guidance_rules_test.dart` |
| 2 | Đọc vị trí không hỏi quyền / xin quyền rồi đọc | `domain/repositories/poi_route_origin_service.dart`, `data/services/geolocator_poi_route_origin_service.dart` | dùng fake trong test cubit |
| 3 | `PoiRoutePreviewCubit`: tự xem tuyến khi có quyền, xem khi bấm, đổi phương tiện, xa > 50 km, lỗi quyền/mạng | `presentation/cubit/poi_route_preview_cubit.dart` (+ state) | `poi_route_preview_cubit_test.dart` |
| 4 | `PoiNavigationCubit`: quyền, tuyến đầu, tiến độ, lệch tuyến, đến nơi, mất GPS, lỗi mạng, đổi phương tiện, dừng | `presentation/cubit/poi_navigation_cubit.dart` (+ state) | `poi_navigation_cubit_test.dart` |
| 5 | Khung "Chỉ đường đến đây" trong thẻ Vị trí; bản đồ nhỏ vẽ tuyến; nút theo vai trò | `presentation/widgets/poi_directions_section.dart`, `poi_location_card.dart` | `poi_directions_section_test.dart` |
| 6 | Màn dẫn đường + route `/traveler/pois/:id/navigate` + DI | `presentation/pages/poi_navigation_page.dart`, `app/router/*`, `core/di/service_locator.dart` | `poi_navigation_page_test.dart` |
| 7 | Trang chi tiết: nút tắt "Chỉ đường", `navigate=1` sau đăng nhập | `presentation/pages/poi_detail_page.dart`, router | `poi_detail_page_directions_test.dart` |
| 8 | Kiểm tra cuối | — | `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` |

Ghi chú môi trường: chạy `flutter analyze`/`flutter test` từ ổ `subst` có đường dẫn ASCII.
