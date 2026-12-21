# Plan: Bỏ dẫn đường tới POI, bản đồ chỉ để biết khoảng cách (Mobile)

Spec: `specs/poi-distance-info-spec.md`.

| # | Việc | File | Kiểm tra |
|---|------|------|----------|
| 1 | Cubit tính song song tuyến đi bộ và tuyến xe, chọn tuyến để vẽ, lưu lúc tính để ra giờ đến | `cubit/poi_route_preview_cubit.dart`, `cubit/poi_route_preview_state.dart` | `poi_route_preview_cubit_test.dart` |
| 2 | Khung "Khoảng cách đến đây": 2 dòng có giờ đến, bỏ nút dẫn đường, bỏ cảnh báo | `widgets/poi_directions_section.dart`, `widgets/poi_directions_texts.dart` | `poi_detail_page_distance_test.dart` |
| 3 | Trang chi tiết, router, DI: bỏ quyền dẫn đường, `?navigate=1`, route dẫn đường, cảnh báo dưới địa chỉ; đổi nút tắt | `poi_detail_page.dart`, `app_router.dart`, `app_routes.dart`, `service_locator.dart` | `poi_detail_page_distance_test.dart` |
| 4 | Xóa mã chỉ dùng cho dẫn đường và phố cổ | `poi_navigation_*`, `poi_guidance_rules.dart`, `pedestrian_zones.dart`, `PoiPedestrianZoneNotice` và test | `flutter analyze` |
| 5 | Kiểm tra cục bộ | — | `flutter analyze`, `flutter test` |
