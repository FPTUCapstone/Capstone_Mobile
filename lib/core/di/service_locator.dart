import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/core/network/session_coordinator.dart';
import 'package:trip_mate_mobile/core/platform/device_window.dart';
import 'package:trip_mate_mobile/core/push/dio_push_device_repository.dart';
import 'package:trip_mate_mobile/core/push/push_device_coordinator.dart';
import 'package:trip_mate_mobile/core/push/push_device_repository.dart';
import 'package:trip_mate_mobile/core/push/trip_push_messaging.dart';
import 'package:trip_mate_mobile/core/storage/preferences_service.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/change_password/data/datasources/change_password_remote_data_source.dart';
import 'package:trip_mate_mobile/features/auth/change_password/data/repositories/change_password_repository_impl.dart';
import 'package:trip_mate_mobile/features/auth/change_password/domain/repositories/change_password_repository.dart';
import 'package:trip_mate_mobile/features/auth/change_password/presentation/cubit/change_password_cubit.dart';
import 'package:trip_mate_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:trip_mate_mobile/features/auth/data/datasources/offline_trip_identity_source.dart';
import 'package:trip_mate_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:trip_mate_mobile/features/auth/data/repositories/operator_application_repository_impl.dart';
import 'package:trip_mate_mobile/features/auth/data/repositories/tour_operator_registration_repository_impl.dart';
import 'package:trip_mate_mobile/features/auth/data/services/firebase_auth_service.dart';
import 'package:trip_mate_mobile/features/auth/data/services/firebase_operator_registration_identity_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/operator_application_repository.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/tour_operator_registration_repository.dart';
import 'package:trip_mate_mobile/features/auth/domain/services/auth_identity_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/services/offline_access_identity.dart';
import 'package:trip_mate_mobile/features/auth/domain/services/operator_registration_identity_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/usecases/fetch_operator_application.dart';
import 'package:trip_mate_mobile/features/auth/domain/usecases/register_tour_operator.dart';
import 'package:trip_mate_mobile/features/auth/domain/usecases/resubmit_operator_application.dart';
import 'package:trip_mate_mobile/features/auth/password_recovery/data/datasources/password_recovery_remote_data_source.dart';
import 'package:trip_mate_mobile/features/auth/password_recovery/data/repositories/password_recovery_repository_impl.dart';
import 'package:trip_mate_mobile/features/auth/password_recovery/domain/repositories/password_recovery_repository.dart';
import 'package:trip_mate_mobile/features/auth/password_recovery/presentation/cubit/password_recovery_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/operator_application_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/operator_email_recovery_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/register_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/register_operator_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/services/operator_document_picker.dart';
import 'package:trip_mate_mobile/features/booking/data/datasources/booking_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/repositories/booking_repository.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/create_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contact_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contract_pdf_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/quote_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/presentation/cubit/book_tour_cubit.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/data/datasources/booking_cancellation_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/data/repositories/booking_cancellation_repository_impl.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/repositories/booking_cancellation_repository.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/cancel_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/get_booking_cancellation_preview_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/presentation/cubit/booking_cancellation_cubit.dart';
import 'package:trip_mate_mobile/features/booking_invoice/data/datasources/booking_invoice_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_invoice/data/repositories/booking_invoice_repository_impl.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/repositories/booking_invoice_repository.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/usecases/booking_invoice_use_cases.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_cubit.dart';
import 'package:trip_mate_mobile/features/booking_participants/data/datasources/booking_participants_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/repositories/booking_participants_repository.dart';
import 'package:trip_mate_mobile/features/booking_participants/presentation/cubit/booking_participants_cubit.dart';
import 'package:trip_mate_mobile/features/booking_refund/data/datasources/booking_refund_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_refund/data/repositories/booking_refund_repository_impl.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/repositories/booking_refund_repository.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/usecases/get_booking_refund_progress_use_case.dart';
import 'package:trip_mate_mobile/features/booking_refund/presentation/cubit/booking_refund_progress_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/commercial_booking_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_changes_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_followup_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_operations_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/data/datasources/coupon_remote_data_source.dart';
import 'package:trip_mate_mobile/features/coupon/data/repositories/coupon_repository_impl.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/create_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/e_ticket/data/repositories/e_ticket_repository_impl.dart';
import 'package:trip_mate_mobile/features/e_ticket/domain/repositories/e_ticket_repository.dart';
import 'package:trip_mate_mobile/features/e_ticket/domain/usecases/get_e_ticket_use_case.dart';
import 'package:trip_mate_mobile/features/e_ticket/domain/usecases/refresh_e_ticket_qr_use_case.dart';
import 'package:trip_mate_mobile/features/e_ticket/presentation/cubit/e_ticket_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/realtime/signalr_chat_realtime.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/friendship_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/group_friend_invite_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/itinerary_share_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/location_share_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/messaging_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/group_friend_invite_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/usecases/friendship_use_cases.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/conversation_location_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/notifications/data/realtime/signalr_in_app_notification_realtime.dart';
import 'package:trip_mate_mobile/features/notifications/data/repositories/in_app_notification_repository_impl.dart';
import 'package:trip_mate_mobile/features/notifications/domain/repositories/in_app_notification_realtime.dart';
import 'package:trip_mate_mobile/features/notifications/domain/repositories/in_app_notification_repository.dart';
import 'package:trip_mate_mobile/features/notifications/presentation/cubit/in_app_inbox_cubit.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/datasources/offline_sync_directory_source.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/datasources/offline_sync_local_data_source.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/repositories/offline_sync_queue_repository_impl.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/repositories/offline_sync_remote_repository_impl.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/operator_bookings/data/repositories/demo_operator_bookings_repository.dart';
import 'package:trip_mate_mobile/features/operator_bookings/data/repositories/operator_bookings_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_bookings/domain/repositories/operator_bookings_repository.dart';
import 'package:trip_mate_mobile/features/operator_bookings/domain/usecases/operator_bookings_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_bookings/presentation/cubit/operator_booking_detail_cubit.dart';
import 'package:trip_mate_mobile/features/operator_bookings/presentation/cubit/operator_bookings_cubit.dart';
import 'package:trip_mate_mobile/features/operator_check_in/data/repositories/demo_operator_check_in_repository.dart';
import 'package:trip_mate_mobile/features/operator_check_in/data/repositories/operator_check_in_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/repositories/operator_check_in_repository.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/usecases/operator_check_in_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_check_in/presentation/cubit/operator_check_in_cubit.dart';
import 'package:trip_mate_mobile/features/operator_contracts/data/datasources/operator_contract_remote_data_source.dart';
import 'package:trip_mate_mobile/features/operator_contracts/data/repositories/operator_contract_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_contracts/domain/repositories/operator_contract_repository.dart';
import 'package:trip_mate_mobile/features/operator_contracts/presentation/cubit/operator_contract_cubit.dart';
import 'package:trip_mate_mobile/features/operator_finance/data/datasources/operator_finance_remote_data_source.dart';
import 'package:trip_mate_mobile/features/operator_finance/data/repositories/demo_operator_finance_repository.dart';
import 'package:trip_mate_mobile/features/operator_finance/data/repositories/operator_finance_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/repositories/operator_finance_repository.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/cubit/operator_revenue_cubit.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/cubit/operator_settlement_history_cubit.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/data/datasources/operator_payment_channel_remote_data_source.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/data/repositories/operator_payment_channel_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/repositories/operator_payment_channel_repository.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/usecases/operator_payment_channel_usecases.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/presentation/cubit/operator_payment_channel_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/data/datasources/operator_tour_remote_data_source.dart';
import 'package:trip_mate_mobile/features/operator_tours/data/repositories/operator_tour_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/repositories/operator_tour_repository.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/create_tour_package_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/load_tour_package_options_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/operator_tours_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/services/tour_image_picker.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/data/datasources/operator_weather_safety_remote_data_source.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/data/realtime/signalr_operator_weather_safety_realtime.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/data/repositories/operator_weather_safety_repository_impl.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/repositories/operator_weather_safety_realtime.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/repositories/operator_weather_safety_repository.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/usecases/operator_weather_safety_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/emergency_decision_cubit.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/emergency_evidence_cubit.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/operator_safety_review_detail_cubit.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/operator_safety_reviews_cubit.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/data/datasources/partial_refund_proposal_remote_data_source.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/data/repositories/partial_refund_proposal_repository_impl.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/repositories/partial_refund_proposal_repository.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/usecases/partial_refund_proposal_use_cases.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/cubit/partial_refund_proposal_cubit.dart';
import 'package:trip_mate_mobile/features/payment/data/datasources/payment_remote_data_source.dart';
import 'package:trip_mate_mobile/features/payment/data/repositories/payment_repository_impl.dart';
import 'package:trip_mate_mobile/features/payment/domain/repositories/payment_repository.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/cancel_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/complete_mock_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/create_or_reuse_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/get_booking_payment_status_use_case.dart';
import 'package:trip_mate_mobile/features/payment/presentation/cubit/payment_cubit.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_discovery_remote_data_source.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_favorite_remote_data_source.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_remote_data_source.dart';
import 'package:trip_mate_mobile/features/poi/data/repositories/poi_discovery_repository_impl.dart';
import 'package:trip_mate_mobile/features/poi/data/repositories/poi_favorite_repository_impl.dart';
import 'package:trip_mate_mobile/features/poi/data/repositories/poi_repository_impl.dart';
import 'package:trip_mate_mobile/features/poi/data/services/geolocator_poi_location_service.dart';
import 'package:trip_mate_mobile/features/poi/data/services/geolocator_poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_discovery_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_favorite_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_location_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_detail_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_location_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/list_favorite_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/poi_discovery_use_cases.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_favorite_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/data/datasources/post_trip_complaint_remote_data_source.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/data/repositories/post_trip_complaint_repository_impl.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/repositories/post_trip_complaint_repository.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/usecases/post_trip_complaint_use_cases.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/my_post_trip_complaints_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/post_trip_complaint_cubit.dart';
import 'package:trip_mate_mobile/features/stays/data/stay_api.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/support_chat/data/datasources/support_chat_remote_data_source.dart';
import 'package:trip_mate_mobile/features/support_chat/data/repositories/support_chat_repository_impl.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/repositories/support_chat_repository.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/usecases/send_support_message.dart';
import 'package:trip_mate_mobile/features/tour_detail/data/datasources/dio_tour_detail_remote_data_source.dart';
import 'package:trip_mate_mobile/features/tour_detail/data/datasources/tour_detail_data_source.dart';
import 'package:trip_mate_mobile/features/tour_detail/data/repositories/tour_detail_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_detail/domain/repositories/tour_detail_repository.dart';
import 'package:trip_mate_mobile/features/tour_detail/domain/usecases/get_tour_detail.dart';
import 'package:trip_mate_mobile/features/tour_detail/presentation/cubit/tour_detail_cubit.dart';
import 'package:trip_mate_mobile/features/tour_operator/data/datasources/operator_profile_remote_data_source.dart';
import 'package:trip_mate_mobile/features/tour_operator/data/repositories/demo_operator_profile_repository.dart';
import 'package:trip_mate_mobile/features/tour_operator/data/repositories/operator_dashboard_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_operator/data/repositories/operator_profile_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/repositories/operator_dashboard_repository.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/repositories/operator_profile_repository.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/usecases/operator_profile_use_cases.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/cubit/operator_dashboard_cubit.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/cubit/operator_profile_cubit.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/data/datasources/tour_recommendations_data_source.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/data/repositories/tour_recommendations_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/domain/repositories/tour_recommendations_repository.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/domain/usecases/get_tour_recommendations.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/presentation/cubit/tour_recommendations_cubit.dart';
import 'package:trip_mate_mobile/features/tour_search/data/datasources/tour_search_remote_data_source.dart';
import 'package:trip_mate_mobile/features/tour_search/data/repositories/tour_search_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_search/domain/repositories/tour_category_repository.dart';
import 'package:trip_mate_mobile/features/tour_search/domain/repositories/tour_search_repository.dart';
import 'package:trip_mate_mobile/features/tour_search/domain/usecases/load_tour_categories_use_case.dart';
import 'package:trip_mate_mobile/features/tour_search/domain/usecases/search_tours_use_case.dart';
import 'package:trip_mate_mobile/features/tour_search/presentation/cubit/tour_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/offline_map_data_source.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/offline_trip_local_data_source.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/offline_trip_remote_data_source.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/travel_preferences_remote_data_source.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/external_review_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/group_location_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/itinerary_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/mapbox_directions_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/mapbox_search_box_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/navigation_session_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/offline_trip_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/point_of_interest_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/travel_group_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/travel_preferences_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/traveler_profile_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/data/services/foreground_group_location_publisher.dart';
import 'package:trip_mate_mobile/features/traveler/data/services/geolocator_navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/address_search_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/external_review_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/group_location_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_weather_tips_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/leave_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/offline_trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/recommendation_feedback_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rename_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rerouting_proposal_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/scheduling_input_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_preferences_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/traveler_profile_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_alert_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/weather_advisory_session_store.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/rename_travel_group_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/address_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/location_sharing_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/my_trips_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_prompt_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/traveler_profile_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/data/datasources/traveler_emergency_remote_data_source.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/data/repositories/traveler_emergency_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/domain/repositories/traveler_emergency_repository.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/domain/usecases/traveler_emergency_use_cases.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/presentation/cubit/traveler_emergency_cubit.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/presentation/cubit/traveler_emergency_notices_cubit.dart';
import 'package:trip_mate_mobile/features/trip_history/data/datasources/demo_trip_history_store.dart';
import 'package:trip_mate_mobile/features/trip_history/data/repositories/canonical_trip_review_repository_impl.dart';
import 'package:trip_mate_mobile/features/trip_history/data/repositories/demo_trip_records_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/data/repositories/trip_history_repository_impl.dart';
import 'package:trip_mate_mobile/features/trip_history/data/repositories/trip_records_repository_impl.dart';
import 'package:trip_mate_mobile/features/trip_history/data/repositories/trip_review_repository_impl.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/entities/reviewable_record_ref.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/entities/trip_record.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/repositories/canonical_trip_review_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/repositories/trip_history_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/repositories/trip_records_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/repositories/trip_review_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/usecases/canonical_trip_review_use_case.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/usecases/trip_records_use_case.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/cubit/canonical_trip_review_cubit.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/cubit/trip_history_cubit.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/cubit/trip_record_detail_cubit.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/cubit/trip_records_cubit.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/cubit/trip_review_cubit.dart';

final GetIt serviceLocator = GetIt.instance;

/// The registered [T], or null when it is not registered (e.g. in widget
/// tests or before configuration).
T? locateOptional<T extends Object>() =>
    serviceLocator.isRegistered<T>() ? serviceLocator<T>() : null;

Future<void> configureDependencies({AppConfig? config}) async {
  if (serviceLocator.isRegistered<AppConfig>()) {
    return;
  }

  final preferences = await SharedPreferences.getInstance();
  serviceLocator
    ..registerSingleton<AppConfig>(config ?? AppConfig.fromEnvironment())
    ..registerSingleton<PreferencesService>(
      SharedPreferencesService(preferences),
    )
    ..registerLazySingleton<SecureStorageService>(
      () => const FlutterSecureStorageService(FlutterSecureStorage()),
    )
    ..registerLazySingleton<OfflineTripIdentitySource>(
      () => OfflineTripIdentitySource(serviceLocator()),
    )
    ..registerLazySingleton<OfflineAccessIdentity>(
      () => serviceLocator<OfflineTripIdentitySource>(),
    )
    ..registerLazySingleton<OfflineMapDataSource>(OfflineMapDataSource.new)
    ..registerLazySingleton<OfflineTripRepository>(() {
      final maps = serviceLocator<OfflineMapDataSource>();
      final identity = serviceLocator<OfflineAccessIdentity>();
      return OfflineTripRepositoryImpl(
        local: () async {
          final storage = await maps.storage();
          final path = storage['path'];
          if (path is! String || path.isEmpty) {
            throw const FormatException('Offline storage path is unavailable.');
          }
          return OfflineTripLocalDataSource(Directory(path));
        },
        maps: maps,
        remote: OfflineTripRemoteDataSource(
          serviceLocator(),
          serviceLocator(),
          serviceLocator(),
          client: serviceLocator<DioClient>(),
          mapboxAccessToken: serviceLocator<AppConfig>().mapboxAccessToken,
        ),
        ownerId: identity.currentOwnerId,
        onlineOwnerId: identity.currentOnlineOwnerId,
        sessionKey: identity.currentSessionKey,
        isMapConfigured: () =>
            !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android &&
            serviceLocator<AppConfig>().mapboxAccessToken != null,
      );
    })
    ..registerLazySingleton<Connectivity>(Connectivity.new)
    ..registerLazySingleton<GoogleSignIn>(() => GoogleSignIn.instance)
    ..registerLazySingleton<AuthIdentityService>(
      () => Firebase.apps.isEmpty
          ? const UnavailableFirebaseAuthService()
          : FirebaseAuthServiceImpl(FirebaseAuth.instance, serviceLocator()),
    )
    ..registerLazySingleton<OperatorRegistrationIdentityService>(
      () => Firebase.apps.isEmpty
          ? const UnavailableOperatorRegistrationIdentityService()
          : FirebaseOperatorRegistrationIdentityService(FirebaseAuth.instance),
    )
    ..registerLazySingleton<NetworkInfo>(
      () => ConnectivityNetworkInfo(serviceLocator()),
    )
    ..registerLazySingleton<SessionCoordinator>(SessionCoordinator.new)
    ..registerSingleton<CreateItineraryDraftStore>(
      await CreateItineraryDraftStore.open(
        serviceLocator<SecureStorageService>(),
        serviceLocator<OfflineAccessIdentity>().currentSessionKey,
      ),
    )
    ..registerLazySingleton<DeviceLocationService>(
      GeolocatorDeviceLocationService.new,
    )
    ..registerLazySingleton<DioClient>(
      () => DioClient(
        config: serviceLocator(),
        secureStorage: serviceLocator(),
        coordinator: serviceLocator(),
      ),
    )
    ..registerLazySingleton<PushDeviceRepository>(
      () => DioPushDeviceRepository(serviceLocator()),
    )
    ..registerLazySingleton<TravelerProfileRepository>(
      () => TravelerProfileRepositoryImpl(serviceLocator<DioClient>().dio),
    )
    ..registerFactory<TravelerProfileCubit>(
      () => TravelerProfileCubit(serviceLocator()),
    )
    ..registerLazySingleton<PoiRemoteDataSource>(
      () => DioPoiRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PoiRepository>(
      () => PoiRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<PoiLocationService>(
      GeolocatorPoiLocationService.new,
    )
    ..registerFactory<GetPoisUseCase>(() => GetPoisUseCase(serviceLocator()))
    ..registerFactory<GetPoiDetailUseCase>(
      () => GetPoiDetailUseCase(serviceLocator()),
    )
    ..registerFactory<GetPoiLocationUseCase>(
      () => GetPoiLocationUseCase(serviceLocator()),
    )
    ..registerLazySingleton<PoiDiscoveryRemoteDataSource>(
      () => DioPoiDiscoveryRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PoiDiscoveryRepository>(
      () => PoiDiscoveryRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<DiscoverPoisUseCase>(
      () => DiscoverPoisUseCase(serviceLocator()),
    )
    ..registerFactory<GetPoiCitiesUseCase>(
      () => GetPoiCitiesUseCase(serviceLocator()),
    )
    ..registerFactory<GetNearbyPoiCityUseCase>(
      () => GetNearbyPoiCityUseCase(serviceLocator()),
    )
    ..registerFactory<GetPoiCategoriesUseCase>(
      () => GetPoiCategoriesUseCase(serviceLocator()),
    )
    ..registerFactory<GetPoiFavoriteStatusesUseCase>(
      () => GetPoiFavoriteStatusesUseCase(serviceLocator()),
    )
    ..registerFactory<SendPoiNotInterestedUseCase>(
      () => SendPoiNotInterestedUseCase(serviceLocator()),
    )
    ..registerFactory<PoiListCubit>(
      () => PoiListCubit(
        getPois: serviceLocator(),
        getLocation: serviceLocator(),
        discoverPois: serviceLocator(),
        getCities: serviceLocator(),
        getNearbyCity: serviceLocator(),
        getCategories: serviceLocator(),
        getFavoriteStatuses: serviceLocator(),
        setFavorite: serviceLocator(),
        sendNotInterested: serviceLocator(),
      ),
    )
    ..registerFactory<PoiDetailCubit>(() => PoiDetailCubit(serviceLocator()))
    // Directions to one POI, outside any itinerary (Mapbox Directions over
    // HTTP like UC-13, as agreed by the team on 21/12/2026).
    ..registerLazySingleton<PoiRouteOriginService>(
      GeolocatorPoiRouteOriginService.new,
    )
    ..registerFactoryParam<PoiRoutePreviewCubit, NavigationCoordinate, void>(
      (destination, _) => PoiRoutePreviewCubit(
        destination: destination,
        directions: serviceLocator(),
        originService: serviceLocator(),
      ),
    )
    ..registerFactoryParam<
      PoiNavigationCubit,
      NavigationCoordinate,
      TransportMode
    >(
      (destination, mode) => PoiNavigationCubit(
        destination: destination,
        tracker: serviceLocator(),
        directions: serviceLocator(),
        initialMode: mode,
      ),
    )
    ..registerLazySingleton<PoiFavoriteRemoteDataSource>(
      () => DioPoiFavoriteRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PoiFavoriteRepository>(
      () => PoiFavoriteRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetPoiFavoriteUseCase>(
      () => GetPoiFavoriteUseCase(serviceLocator()),
    )
    ..registerFactory<SetPoiFavoriteUseCase>(
      () => SetPoiFavoriteUseCase(serviceLocator()),
    )
    ..registerFactory<PoiFavoriteCubit>(
      () => PoiFavoriteCubit(
        getFavorite: serviceLocator(),
        setFavorite: serviceLocator(),
      ),
    )
    ..registerFactory<ListFavoritePoisUseCase>(
      () => ListFavoritePoisUseCase(serviceLocator()),
    )
    ..registerFactory<FavoritePoisCubit>(
      () => FavoritePoisCubit(
        listFavorites: serviceLocator(),
        setFavorite: serviceLocator(),
      ),
    )
    // ── Tour Search ────────────────────────────────────────────────────
    // Cancellation belongs to one consumer (Guest or Search), not the app.
    ..registerFactory<DioTourSearchRemoteDataSource>(
      () => DioTourSearchRemoteDataSource(
        serviceLocator(),
        config: serviceLocator(),
      ),
    )
    ..registerFactory<TourSearchRemoteDataSource>(
      () => serviceLocator<DioTourSearchRemoteDataSource>(),
    )
    ..registerLazySingleton<TourCategoryRepository>(
      () => TourCategoryRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<LoadTourCategoriesUseCase>(
      () => LoadTourCategoriesUseCase(serviceLocator()),
    )
    ..registerFactory<TourSearchRepository>(
      () => TourSearchRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<SearchToursUseCase>(
      () => SearchToursUseCase(serviceLocator()),
    )
    ..registerFactory<TourSearchCubit>(
      () => TourSearchCubit(
        searchTours: serviceLocator(),
        devSearchEnabled: serviceLocator<AppConfig>().devSearchEnabled,
        loadCategories: serviceLocator(),
      ),
    )
    // ── Tour Recommendations ───────────────────────────────────────────
    ..registerLazySingleton<TourRecommendationsDataSource>(
      () => DioTourRecommendationsDataSource(serviceLocator()),
    )
    ..registerLazySingleton<TourRecommendationsRepository>(
      () => TourRecommendationsRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetTourRecommendations>(
      () => GetTourRecommendations(serviceLocator()),
    )
    ..registerFactory<TourRecommendationsCubit>(
      () => TourRecommendationsCubit(getTourRecommendations: serviceLocator()),
    )
    // ── Tour Detail ────────────────────────────────────────────────────
    ..registerLazySingleton<TourDetailDataSource>(
      () => DioTourDetailRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<TourDetailRepository>(
      () => TourDetailRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetTourDetail>(() => GetTourDetail(serviceLocator()))
    ..registerFactory<TourDetailCubit>(
      () => TourDetailCubit(getTourDetail: serviceLocator()),
    )
    ..registerLazySingleton<OperatorTourRemoteDataSource>(
      () => DioOperatorTourRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<OperatorTourRepository>(
      () => OperatorTourRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<OperatorDashboardRepository>(
      () => OperatorDashboardRepositoryImpl(serviceLocator<DioClient>().dio),
    )
    ..registerFactory<OperatorDashboardCubit>(
      () => OperatorDashboardCubit(serviceLocator()),
    )
    ..registerLazySingleton<OperatorProfileRemoteDataSource>(
      () => DioOperatorProfileRemoteDataSource(serviceLocator<DioClient>().dio),
    )
    ..registerLazySingleton<OperatorProfileRepository>(
      () => OperatorProfileRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<DemoOperatorProfileRepository>(
      DemoOperatorProfileRepository.new,
    )
    ..registerFactoryParam<OperatorProfileCubit, bool, void>((demo, _) {
      final repo = demo
          ? serviceLocator<DemoOperatorProfileRepository>()
          : serviceLocator<OperatorProfileRepository>();
      return OperatorProfileCubit(
        getProfile: GetOperatorProfileUseCase(repo),
        updateProfile: UpdateOperatorProfileUseCase(repo),
      );
    })
    ..registerLazySingleton<OperatorFinanceRemoteDataSource>(
      () => DioOperatorFinanceRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<OperatorFinanceRepository>(
      () => OperatorFinanceRepositoryImpl(serviceLocator()),
    )
    ..registerFactoryParam<OperatorRevenueCubit, bool, void>(
      (demo, _) => OperatorRevenueCubit(
        demo
            ? const DemoOperatorFinanceRepository()
            : serviceLocator<OperatorFinanceRepository>(),
        includeTourOptions: false,
      ),
    )
    ..registerFactoryParam<OperatorSettlementHistoryCubit, bool, void>(
      (demo, _) => OperatorSettlementHistoryCubit(
        demo
            ? const DemoOperatorFinanceRepository()
            : serviceLocator<OperatorFinanceRepository>(),
      ),
    )
    ..registerFactory<CreateTourPackageUseCase>(
      () => CreateTourPackageUseCase(serviceLocator()),
    )
    ..registerFactory<LoadTourPackageOptionsUseCase>(
      () => LoadTourPackageOptionsUseCase(serviceLocator()),
    )
    ..registerFactory<ListTourPackagesUseCase>(
      () => ListTourPackagesUseCase(serviceLocator()),
    )
    ..registerFactory<GetTourPackageUseCase>(
      () => GetTourPackageUseCase(serviceLocator()),
    )
    ..registerFactory<UpdateTourPackageUseCase>(
      () => UpdateTourPackageUseCase(serviceLocator()),
    )
    ..registerFactory<DeleteTourPackageUseCase>(
      () => DeleteTourPackageUseCase(serviceLocator()),
    )
    ..registerFactory<AddTourDepartureUseCase>(
      () => AddTourDepartureUseCase(serviceLocator()),
    )
    ..registerFactory<SubmitTourForReviewUseCase>(
      () => SubmitTourForReviewUseCase(serviceLocator()),
    )
    ..registerFactory<ManageTourMediaUseCase>(
      () => ManageTourMediaUseCase(serviceLocator()),
    )
    ..registerFactory<EvaluateTourItineraryWarningsUseCase>(
      () => EvaluateTourItineraryWarningsUseCase(serviceLocator()),
    )
    ..registerLazySingleton<TourImagePicker>(FilePickerTourImagePicker.new)
    ..registerFactory<OperatorToursCubit>(
      () => OperatorToursCubit(listTours: serviceLocator()),
    )
    // UC-40: the live repository is the default; the demo one is served only for an explicit demo flag.
    ..registerFactoryParam<OperatorBookingsRepository, bool, void>(
      (isDemoMode, _) => isDemoMode
          ? const DemoOperatorBookingsRepository()
          : OperatorBookingsRepositoryImpl(serviceLocator()),
    )
    ..registerFactoryParam<ListOperatorBookingsUseCase, bool, void>(
      (isDemoMode, _) => ListOperatorBookingsUseCase(
        serviceLocator<OperatorBookingsRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<GetOperatorBookingUseCase, bool, void>(
      (isDemoMode, _) => GetOperatorBookingUseCase(
        serviceLocator<OperatorBookingsRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<LoadOperatorBookingTourOptionsUseCase, bool, void>(
      (isDemoMode, _) => LoadOperatorBookingTourOptionsUseCase(
        serviceLocator<OperatorBookingsRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<OperatorBookingsCubit, bool, void>(
      (isDemoMode, _) => OperatorBookingsCubit(
        listBookings: serviceLocator(param1: isDemoMode),
        loadTourOptions: serviceLocator(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<OperatorBookingDetailCubit, String, bool>(
      (bookingId, isDemoMode) => OperatorBookingDetailCubit(
        getBooking: serviceLocator(param1: isDemoMode),
        bookingId: bookingId,
      ),
    )
    // TM-89 / UC-43: Operator Check-In
    ..registerFactoryParam<OperatorCheckInRepository, bool, void>(
      (isDemoMode, _) => isDemoMode
          ? DemoOperatorCheckInRepository()
          : OperatorCheckInRepositoryImpl(serviceLocator()),
    )
    ..registerFactoryParam<GetOperatorTodayDeparturesUseCase, bool, void>(
      (isDemoMode, _) => GetOperatorTodayDeparturesUseCase(
        serviceLocator<OperatorCheckInRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<GetDepartureProgressUseCase, bool, void>(
      (isDemoMode, _) => GetDepartureProgressUseCase(
        serviceLocator<OperatorCheckInRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<ScanCheckInUseCase, bool, void>(
      (isDemoMode, _) => ScanCheckInUseCase(
        serviceLocator<OperatorCheckInRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<MarkParticipantPresenceUseCase, bool, void>(
      (isDemoMode, _) => MarkParticipantPresenceUseCase(
        serviceLocator<OperatorCheckInRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<GetParticipantChecklistUseCase, bool, void>(
      (isDemoMode, _) => GetParticipantChecklistUseCase(
        serviceLocator<OperatorCheckInRepository>(param1: isDemoMode),
      ),
    )
    ..registerFactoryParam<OperatorCheckInCubit, bool, void>(
      (isDemoMode, _) => OperatorCheckInCubit(
        getTodayDepartures: serviceLocator(param1: isDemoMode),
        getDepartureProgress: serviceLocator(param1: isDemoMode),
        scanCheckIn: serviceLocator(param1: isDemoMode),
        markParticipantPresence: serviceLocator(param1: isDemoMode),
        getParticipantChecklist: serviceLocator(param1: isDemoMode),
      ),
    )
    ..registerFactory<CreateTourPackageCubit>(
      () => CreateTourPackageCubit(
        createTour: serviceLocator(),
        loadOptions: serviceLocator(),
        getTour: serviceLocator(),
        updateTour: serviceLocator(),
        pendingChanges: ManagePendingTourChangeUseCase(serviceLocator()),
        deleteTour: serviceLocator(),
        addDeparture: serviceLocator(),
        submitForReview: serviceLocator(),
        media: serviceLocator(),
        getPoiDetail: serviceLocator(),
        imagePicker: serviceLocator(),
        evaluateWarnings: serviceLocator(),
      ),
    )
    ..registerLazySingleton<BookingRemoteDataSource>(
      () => DioBookingRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<BookingRepository>(
      () => BookingRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<QuoteBookingUseCase>(
      () => QuoteBookingUseCase(serviceLocator()),
    )
    ..registerFactory<CreateBookingUseCase>(
      () => CreateBookingUseCase(serviceLocator()),
    )
    ..registerFactory<GetBookingContactUseCase>(
      () => GetBookingContactUseCase(serviceLocator()),
    )
    ..registerFactoryParam<BookTourCubit, String, ParticipantCounts?>(
      (tourScheduleId, counts) => BookTourCubit(
        tourScheduleId: tourScheduleId,
        initialParticipantCounts: counts,
        quoteBooking: serviceLocator(),
        createBooking: serviceLocator(),
        getBookingContact: serviceLocator(),
        getBookingContractPdf: GetBookingContractPdfUseCase(serviceLocator()),
      ),
    )
    ..registerLazySingleton<PaymentRemoteDataSource>(
      () => DioPaymentRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PaymentRepository>(
      () => PaymentRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<CreateOrReusePaymentUseCase>(
      () => CreateOrReusePaymentUseCase(serviceLocator()),
    )
    ..registerFactory<GetBookingPaymentStatusUseCase>(
      () => GetBookingPaymentStatusUseCase(serviceLocator()),
    )
    ..registerFactory<CompleteMockPaymentUseCase>(
      () => CompleteMockPaymentUseCase(serviceLocator()),
    )
    ..registerFactory<CancelPaymentUseCase>(
      () => CancelPaymentUseCase(serviceLocator()),
    )
    ..registerFactory<PaymentCubit>(
      () => PaymentCubit(
        createOrReusePayment: serviceLocator(),
        getBookingPaymentStatus: serviceLocator(),
        completeMockPayment: serviceLocator(),
        cancelPayment: serviceLocator(),
      ),
    )
    ..registerLazySingleton<BookingInvoiceRemoteDataSource>(
      () => DioBookingInvoiceRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<BookingInvoiceRepository>(
      () => BookingInvoiceRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetBookingInvoiceUseCase>(
      () => GetBookingInvoiceUseCase(serviceLocator()),
    )
    ..registerFactory<DownloadBookingInvoicePdfUseCase>(
      () => DownloadBookingInvoicePdfUseCase(serviceLocator()),
    )
    ..registerFactory<ResendBookingInvoiceEmailUseCase>(
      () => ResendBookingInvoiceEmailUseCase(serviceLocator()),
    )
    ..registerFactory<BookingInvoiceCubit>(
      () => BookingInvoiceCubit(
        getBookingInvoice: serviceLocator(),
        downloadBookingInvoicePdf: serviceLocator(),
        resendBookingInvoiceEmail: serviceLocator(),
      ),
    )
    ..registerLazySingleton<BookingRefundRemoteDataSource>(
      () => DioBookingRefundRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<BookingRefundRepository>(
      () => BookingRefundRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetBookingRefundProgressUseCase>(
      () => GetBookingRefundProgressUseCase(serviceLocator()),
    )
    ..registerFactory<BookingRefundProgressCubit>(
      () => BookingRefundProgressCubit(getProgress: serviceLocator()),
    )
    ..registerLazySingleton<PartialRefundProposalRemoteDataSource>(
      () => DioPartialRefundProposalRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PartialRefundProposalRepository>(
      () => PartialRefundProposalRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetPartialRefundProposalUseCase>(
      () => GetPartialRefundProposalUseCase(serviceLocator()),
    )
    ..registerFactory<RespondToPartialRefundProposalUseCase>(
      () => RespondToPartialRefundProposalUseCase(serviceLocator()),
    )
    ..registerFactoryParam<PartialRefundProposalCubit, int, void>(
      (complaintId, _) => PartialRefundProposalCubit(
        complaintId: complaintId,
        getProposal: serviceLocator(),
        respond: serviceLocator(),
      ),
    )
    ..registerLazySingleton<PostTripComplaintRemoteDataSource>(
      () => DioPostTripComplaintRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<PostTripComplaintRepository>(
      () => PostTripComplaintRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetPostTripComplaintContext>(
      () => GetPostTripComplaintContext(serviceLocator()),
    )
    ..registerFactory<SubmitPostTripComplaint>(
      () => SubmitPostTripComplaint(serviceLocator()),
    )
    ..registerFactory<AmendPostTripComplaintEvidence>(
      () => AmendPostTripComplaintEvidence(serviceLocator()),
    )
    ..registerFactory<DownloadPostTripComplaintEvidence>(
      () => DownloadPostTripComplaintEvidence(serviceLocator()),
    )
    ..registerFactory<ListMyPostTripComplaints>(
      () => ListMyPostTripComplaints(serviceLocator()),
    )
    ..registerFactoryParam<PostTripComplaintCubit, int, void>(
      (bookingId, _) => PostTripComplaintCubit(
        bookingId: bookingId,
        getContext: serviceLocator(),
        submit: serviceLocator(),
        amend: serviceLocator(),
        download: serviceLocator(),
      ),
    )
    ..registerFactory<MyPostTripComplaintsCubit>(
      () => MyPostTripComplaintsCubit(serviceLocator()),
    )
    ..registerLazySingleton<AuthRemoteDataSource>(
      () => AuthRemoteDataSourceImpl(serviceLocator()),
    )
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<OperatorApplicationRepository>(
      () => OperatorApplicationRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<FetchOperatorApplication>(
      () => FetchOperatorApplication(serviceLocator()),
    )
    ..registerFactory<ResubmitOperatorApplicationUseCase>(
      () => ResubmitOperatorApplicationUseCase(serviceLocator()),
    )
    ..registerFactory<OperatorApplicationCubit>(
      () => OperatorApplicationCubit(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<TourOperatorRegistrationRepository>(
      () => TourOperatorRegistrationRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<RegisterTourOperator>(
      () => RegisterTourOperator(
        repository: serviceLocator(),
        identityService: serviceLocator(),
        verificationContinueUrl:
            serviceLocator<AppConfig>().requireOperatorVerificationContinueUrl,
      ),
    )
    ..registerLazySingleton<OperatorDocumentPicker>(
      FilePickerOperatorDocumentPicker.new,
    )
    ..registerFactory<RegisterOperatorCubit>(
      () => RegisterOperatorCubit(serviceLocator()),
    )
    ..registerFactory<OperatorEmailRecoveryCubit>(
      () => OperatorEmailRecoveryCubit(serviceLocator()),
    )
    ..registerLazySingleton<PasswordRecoveryRemoteDataSource>(
      () => PasswordRecoveryRemoteDataSourceImpl(serviceLocator()),
    )
    ..registerLazySingleton<PasswordRecoveryRepository>(
      () => PasswordRecoveryRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<ChangePasswordRemoteDataSource>(
      () => ChangePasswordRemoteDataSourceImpl(serviceLocator()),
    )
    ..registerLazySingleton<SupportChatRemoteDataSource>(
      () => SupportChatRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<SupportChatRepository>(
      () => SupportChatRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<SendSupportMessage>(
      () => SendSupportMessage(serviceLocator()),
    )
    ..registerLazySingleton<ChangePasswordRepository>(
      () => ChangePasswordRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<ChangePasswordCubit>(
      () => ChangePasswordCubit(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<TravelPreferencesRemoteDataSource>(
      () => TravelPreferencesRemoteDataSourceImpl(serviceLocator()),
    )
    ..registerLazySingleton<TravelPreferencesRepository>(
      () => TravelPreferencesRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<TravelPreferencesCubit>(
      () => TravelPreferencesCubit(serviceLocator()),
    )
    ..registerFactory<TravelPreferencesPromptCubit>(
      () => TravelPreferencesPromptCubit(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<TravelGroupRepositoryImpl>(
      () => TravelGroupRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<GroupLocationRepository>(
      () => GroupLocationRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<GroupLocationDevice>(
      GeolocatorGroupLocationDevice.new,
    )
    ..registerLazySingleton<GroupLocationPublisher>(
      () => ForegroundGroupLocationPublisher(
        repository: serviceLocator(),
        device: serviceLocator(),
        conversationRepository: serviceLocator(),
      ),
    )
    ..registerFactory<LocationSharingCubit>(
      () => LocationSharingCubit(
        repository: serviceLocator(),
        publisher: serviceLocator(),
        membersRepository: serviceLocator(),
      ),
    )
    ..registerLazySingleton<TravelGroupRepository>(
      () => serviceLocator<TravelGroupRepositoryImpl>(),
    )
    ..registerLazySingleton<LeaveTravelGroupRepository>(
      () => serviceLocator<TravelGroupRepositoryImpl>(),
    )
    ..registerLazySingleton<RenameTravelGroupRepository>(
      () => serviceLocator<TravelGroupRepositoryImpl>(),
    )
    ..registerLazySingleton<RenameTravelGroupUseCase>(
      () => RenameTravelGroupUseCase(serviceLocator()),
    )
    ..registerLazySingleton<InAppNotificationRepository>(
      () => InAppNotificationRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerFactory<InAppNotificationRealtime>(
      () => SignalRInAppNotificationRealtime(
        apiBaseUrl: serviceLocator<AppConfig>().apiBaseUrl,
        storage: serviceLocator(),
      ),
    )
    ..registerFactory<InAppInboxCubit>(
      () => InAppInboxCubit(
        serviceLocator(),
        realtime: locateOptional<InAppNotificationRealtime>(),
      ),
    )
    ..registerLazySingleton<ServiceChangesRepository>(
      () => ServiceChangesApi(serviceLocator<DioClient>().dio),
    )
    ..registerLazySingleton<ServiceChanges>(
      () => ServiceChanges(serviceLocator()),
    )
    ..registerLazySingleton<ServiceFollowupRepository>(
      () => ServiceFollowupApi(serviceLocator<DioClient>().dio),
    )
    ..registerLazySingleton<ServiceFollowup>(
      () => ServiceFollowup(serviceLocator()),
    )
    ..registerLazySingleton<ServiceOperationsRepository>(
      () => ServiceOperationsApi(serviceLocator<DioClient>().dio),
    )
    ..registerLazySingleton<ServiceOperations>(
      () => ServiceOperations(serviceLocator()),
    )
    ..registerLazySingleton<CommercialBookingRepository>(
      () => CommercialBookingApi(serviceLocator(), serviceLocator()),
    )
    ..registerFactory<CommercialBookingCubit>(
      () => CommercialBookingCubit(serviceLocator()),
    )
    ..registerLazySingleton<StayRepository>(
      () => StayApi(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<CouponRemoteDataSource>(
      () => DioCouponRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<CouponRepository>(
      () => CouponRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<CreateCouponCubit>(
      () => CreateCouponCubit(repository: serviceLocator()),
    )
    ..registerFactory<OperatorCouponsCubit>(
      () => OperatorCouponsCubit(repository: serviceLocator()),
    )
    ..registerFactory<UpdateCouponCubit>(
      () => UpdateCouponCubit(repository: serviceLocator()),
    )
    ..registerLazySingleton<ItineraryRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<TripRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<SchedulingInputRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<ItineraryListRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerFactory<AddPoiToItineraryUseCase>(
      () => AddPoiToItineraryUseCase(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<ItineraryWeatherTipsRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<ItineraryPreTripCheckRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<ItinerarySuggestionRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<RecommendationFeedbackRepository>(
      () => ItineraryRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<ExternalReviewRepository>(
      () => ExternalReviewRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerFactory<MyTripsCubit>(
      () => MyTripsCubit(repository: serviceLocator()),
    )
    ..registerLazySingleton<PointOfInterestRepository>(
      () => PointOfInterestRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<NavigationSessionRepository>(
      () => NavigationSessionRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<TripAlertRepository>(
      () => NavigationSessionRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<ReroutingProposalRepository>(
      () => NavigationSessionRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<RouteDirectionsRepository>(() {
      final token = serviceLocator<AppConfig>().mapboxAccessToken;
      return token == null
          ? const UnavailableRouteDirectionsRepository()
          : MapboxDirectionsRepositoryImpl(accessToken: token);
    })
    ..registerLazySingleton<AddressSearchRepository>(() {
      final token = serviceLocator<AppConfig>().mapboxAccessToken;
      return token == null
          ? const UnavailableAddressSearchRepository()
          : MapboxSearchBoxRepositoryImpl(accessToken: token);
    })
    ..registerFactory<AddressSearchCubit>(
      () => AddressSearchCubit(repository: serviceLocator()),
    )
    ..registerLazySingleton<NavigationLocationTracker>(
      GeolocatorNavigationLocationTracker.new,
    )
    ..registerLazySingleton<WeatherAdvisorySessionStore>(
      WeatherAdvisorySessionStore.new,
    )
    // UC-70 Synchronize Offline Trip Data (mobile-only)
    ..registerLazySingleton<OfflineSyncDirectorySource>(
      OfflineSyncDirectorySource.new,
    )
    ..registerLazySingleton<OfflineSyncRemoteRepository>(
      () => OfflineSyncRemoteRepositoryImpl(dioClient: serviceLocator()),
    )
    ..registerLazySingleton<OfflineSyncQueueRepository>(() {
      final dirSource = serviceLocator<OfflineSyncDirectorySource>();
      final identity = serviceLocator<OfflineAccessIdentity>();
      final offlineTrips = serviceLocator<OfflineTripRepository>();
      return OfflineSyncQueueRepositoryImpl(
        local: () async {
          final root = await dirSource.resolveRoot();
          return OfflineSyncLocalDataSource(
            root,
            externalOfflineBytes: () async {
              try {
                final packages = await offlineTrips.list();
                var sum = 0;
                for (final pkg in packages) {
                  sum += pkg.totalBytes;
                }
                return sum;
              } catch (_) {
                return 0;
              }
            },
          );
        },
        ownerId: identity.currentOwnerId,
        preferences: serviceLocator(),
      );
    })
    ..registerLazySingleton<OfflineSyncCubit>(
      () => OfflineSyncCubit(
        queueRepository: serviceLocator(),
        remoteRepository: serviceLocator(),
        networkInfo: serviceLocator(),
        renewSession: serviceLocator<DioClient>().renewCurrentSession,
      ),
    )
    ..registerFactory<TravelGroupMembersCubit>(
      () => TravelGroupMembersCubit(
        repository: serviceLocator(),
        renameUseCase: serviceLocator(),
      ),
    )
    ..registerLazySingleton<MessagingRemoteDataSource>(
      () => MessagingRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<MessagingRepository>(
      () => MessagingRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<ItineraryShareRepository>(
      () => ItineraryShareRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<LocationShareRepository>(
      () => LocationShareRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<ConversationLocationCubit>(
      () => ConversationLocationCubit(
        repository: serviceLocator(),
        publisher: serviceLocator(),
      ),
    )
    ..registerLazySingleton<ItineraryShareRetryStore>(
      ItineraryShareRetryStore.new,
    )
    ..registerLazySingleton<MessagingUseCases>(
      () => MessagingUseCases(serviceLocator()),
    )
    ..registerLazySingleton<FriendshipRepository>(
      () => FriendshipRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<GroupFriendInviteRepository>(
      () => GroupFriendInviteRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<FriendshipUseCases>(
      () => FriendshipUseCases(serviceLocator()),
    )
    ..registerFactoryParam<FriendsCubit, int, void>(
      (userId, _) => FriendsCubit(serviceLocator(), serviceLocator(), userId),
    )
    ..registerFactory<ChatRealtime>(
      () => SignalRChatRealtime(
        apiBaseUrl: serviceLocator<AppConfig>().apiBaseUrl,
        storage: serviceLocator(),
      ),
    )
    ..registerFactoryParam<MessengerCubit, int, void>(
      (userId, _) => MessengerCubit(serviceLocator(), serviceLocator(), userId),
    )
    ..registerFactory<AuthSessionCubit>(
      () => AuthSessionCubit(
        serviceLocator(),
        serviceLocator(),
        serviceLocator(),
        serviceLocator.isRegistered<PushDeviceLifecycle>()
            ? serviceLocator<PushDeviceLifecycle>()
            : null,
        serviceLocator<OfflineAccessIdentity>(),
        serviceLocator<NetworkInfo>(),
      ),
    )
    ..registerLazySingleton<OperatorContractRemoteDataSource>(
      () => OperatorContractRemoteDataSource(serviceLocator<DioClient>()),
    )
    ..registerLazySingleton<OperatorContractRepository>(
      () => OperatorContractRepositoryImpl(
        serviceLocator<OperatorContractRemoteDataSource>(),
      ),
    )
    ..registerFactory<OperatorContractCubit>(
      () => OperatorContractCubit(serviceLocator<OperatorContractRepository>()),
    )
    ..registerLazySingleton<OperatorPaymentChannelRemoteDataSource>(
      () => DioOperatorPaymentChannelRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<OperatorPaymentChannelRepository>(
      () => OperatorPaymentChannelRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetPaymentChannelUseCase>(
      () => GetPaymentChannelUseCase(serviceLocator()),
    )
    ..registerFactory<SubmitPaymentChannelCredentialsUseCase>(
      () => SubmitPaymentChannelCredentialsUseCase(serviceLocator()),
    )
    ..registerFactory<VerifyPaymentChannelUseCase>(
      () => VerifyPaymentChannelUseCase(serviceLocator()),
    )
    ..registerFactory<OperatorPaymentChannelCubit>(
      () => OperatorPaymentChannelCubit(
        getChannel: serviceLocator(),
        submitCredentials: serviceLocator(),
        verify: serviceLocator(),
      ),
    )
    ..registerFactory<RegisterCubit>(
      () => RegisterCubit(serviceLocator(), serviceLocator()),
    )
    ..registerLazySingleton<PasswordRecoveryCooldownTracker>(
      PasswordRecoveryCooldownTracker.new,
    )
    ..registerFactory<PasswordRecoveryCubit>(
      () => PasswordRecoveryCubit(
        serviceLocator(),
        cooldownTracker: serviceLocator(),
      ),
    )
    ..registerLazySingleton<DemoTripHistoryStore>(DemoTripHistoryStore.new)
    // UC-70 Operator
    ..registerLazySingleton<DeviceWindow>(ChannelDeviceWindow.new)
    ..registerLazySingleton<OperatorWeatherSafetyRepository>(
      () => OperatorWeatherSafetyRepositoryImpl(
        DioOperatorWeatherSafetyRemoteDataSource(serviceLocator()),
      ),
    )
    ..registerLazySingleton<OperatorWeatherSafetyRealtime>(
      () => SignalROperatorWeatherSafetyRealtime(
        apiBaseUrl: serviceLocator<AppConfig>().apiBaseUrl,
        storage: serviceLocator(),
      ),
    )
    // Shared by the workspace badge and the inbox; the shell resets it when the
    // session ends.
    ..registerLazySingleton<OperatorSafetyReviewsCubit>(
      () => OperatorSafetyReviewsCubit(
        getReviews: GetWeatherSafetyReviewsUseCase(serviceLocator()),
        networkInfo: serviceLocator(),
        realtime: serviceLocator(),
      ),
    )
    ..registerFactoryParam<OperatorSafetyReviewDetailCubit, int, void>(
      (reviewId, _) => OperatorSafetyReviewDetailCubit(
        reviewId: reviewId,
        getReview: GetWeatherSafetyReviewUseCase(serviceLocator()),
        acknowledge: AcknowledgeWeatherSafetyReviewUseCase(serviceLocator()),
        networkInfo: serviceLocator(),
        hints: serviceLocator<OperatorWeatherSafetyRealtime>().hints,
      ),
    )
    ..registerFactoryParam<
      EmergencyDecisionCubit,
      ({int tourId, int scheduleId}),
      void
    >(
      (departure, _) => EmergencyDecisionCubit(
        tourId: departure.tourId,
        scheduleId: departure.scheduleId,
        getImpact: GetEmergencyImpactUseCase(serviceLocator()),
        cancelBeforeDeparture: CancelBeforeDepartureUseCase(serviceLocator()),
        emergencyStop: EmergencyStopTourUseCase(serviceLocator()),
        networkInfo: serviceLocator(),
      ),
    )
    ..registerFactoryParam<
      EmergencyEvidenceCubit,
      ({int tourId, int scheduleId}),
      void
    >(
      (departure, _) => EmergencyEvidenceCubit(
        tourId: departure.tourId,
        scheduleId: departure.scheduleId,
        save: SaveEmergencyEvidenceUseCase(serviceLocator()),
        withdraw: WithdrawEmergencyEvidenceUseCase(serviceLocator()),
        read: GetEmergencyEvidenceUseCase(serviceLocator()),
        networkInfo: serviceLocator(),
      ),
    )
    // UC-70 Traveler
    ..registerLazySingleton<TravelerEmergencyRepository>(
      () => TravelerEmergencyRepositoryImpl(
        DioTravelerEmergencyRemoteDataSource(serviceLocator()),
      ),
    )
    // Shared by the banner and Trip History; the shell resets it when the session
    // ends.
    ..registerLazySingleton<TravelerEmergencyNoticesCubit>(
      () => TravelerEmergencyNoticesCubit(
        getNotices: GetTravelerEmergencyNoticesUseCase(serviceLocator()),
        networkInfo: serviceLocator(),
      ),
    )
    ..registerFactoryParam<TravelerEmergencyCubit, int, void>(
      (bookingId, _) => TravelerEmergencyCubit(
        bookingId: bookingId,
        getStatus: GetTravelerEmergencyStatusUseCase(serviceLocator()),
        acknowledge: AcknowledgeTravelerEmergencyStatusUseCase(
          serviceLocator(),
        ),
        networkInfo: serviceLocator(),
      ),
    )
    ..registerLazySingleton<CanonicalTripReviewRepository>(
      () => CanonicalTripReviewRepositoryImpl(serviceLocator()),
    )
    ..registerLazySingleton<CanonicalTripReviewUseCase>(
      () => CanonicalTripReviewUseCase(serviceLocator()),
    )
    ..registerFactoryParam<CanonicalTripReviewCubit, ReviewableRecordRef, void>(
      (reference, _) => CanonicalTripReviewCubit(
        reference: reference,
        useCase: serviceLocator(),
      ),
    )
    ..registerFactoryParam<TripHistoryRepository, bool, void>(
      (isDemoMode, _) => TripHistoryRepositoryImpl(
        demoStore: isDemoMode ? serviceLocator<DemoTripHistoryStore>() : null,
        isDemoMode: isDemoMode,
      ),
    )
    // UC-29 e-ticket
    ..registerLazySingleton<ETicketRepository>(
      () => ETicketRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetETicketUseCase>(
      () => GetETicketUseCase(serviceLocator()),
    )
    ..registerFactory<RefreshETicketQrUseCase>(
      () => RefreshETicketQrUseCase(serviceLocator()),
    )
    ..registerFactoryParam<ETicketCubit, ETicketKey, void>(
      (key, _) => ETicketCubit(
        key: key,
        getTicket: serviceLocator(),
        refreshQr: serviceLocator(),
        networkInfo: serviceLocator(),
      ),
    )
    // UC-41 cancel tour booking
    ..registerLazySingleton<BookingCancellationRemoteDataSource>(
      () => DioBookingCancellationRemoteDataSource(serviceLocator()),
    )
    ..registerLazySingleton<BookingCancellationRepository>(
      () => BookingCancellationRepositoryImpl(serviceLocator()),
    )
    ..registerFactory<GetBookingCancellationPreviewUseCase>(
      () => GetBookingCancellationPreviewUseCase(serviceLocator()),
    )
    ..registerFactory<CancelBookingUseCase>(
      () => CancelBookingUseCase(serviceLocator()),
    )
    ..registerLazySingleton<BookingParticipantsRepository>(
      () => DioBookingParticipantsRepository(serviceLocator()),
    )
    ..registerFactoryParam<BookingParticipantsCubit, int, void>(
      (bookingId, _) => BookingParticipantsCubit(
        bookingId: bookingId,
        repository: serviceLocator(),
      ),
    )
    ..registerFactoryParam<BookingCancellationCubit, int, void>(
      (bookingId, _) => BookingCancellationCubit(
        bookingId: bookingId,
        getPreview: serviceLocator(),
        cancel: serviceLocator(),
      ),
    )
    ..registerFactoryParam<TripRecordsRepository, bool, void>(
      (isDemoMode, _) => isDemoMode
          ? const DemoTripRecordsRepository()
          : TripRecordsRepositoryImpl(serviceLocator()),
    )
    ..registerFactoryParam<TripRecordsUseCase, bool, void>(
      (isDemoMode, _) => TripRecordsUseCase(serviceLocator(param1: isDemoMode)),
    )
    ..registerFactoryParam<TripRecordsCubit, bool, void>(
      (isDemoMode, _) =>
          TripRecordsCubit(useCase: serviceLocator(param1: isDemoMode)),
    )
    ..registerFactoryParam<TripRecordDetailCubit, TripRecordRef, bool>(
      (reference, isDemoMode) => TripRecordDetailCubit(
        useCase: serviceLocator(param1: isDemoMode),
        reference: reference,
      ),
    )
    ..registerFactoryParam<TripReviewRepository, bool, void>(
      (isDemoMode, _) => TripReviewRepositoryImpl(
        demoStore: isDemoMode ? serviceLocator<DemoTripHistoryStore>() : null,
        isDemoMode: isDemoMode,
      ),
    )
    ..registerFactoryParam<TripHistoryCubit, bool, void>(
      (isDemoMode, _) => TripHistoryCubit(
        repository: serviceLocator(param1: isDemoMode),
        isDemoMode: isDemoMode,
        demoTravelerId: isDemoMode ? DemoTripHistoryStore.demoTravelerId : null,
      ),
    )
    ..registerFactoryParam<TripReviewCubit, bool, void>(
      (isDemoMode, _) => TripReviewCubit(
        repository: serviceLocator(param1: isDemoMode),
        historyRepository: serviceLocator(param1: isDemoMode),
        isDemoMode: isDemoMode,
      ),
    );

  if (Firebase.apps.isNotEmpty) {
    serviceLocator
      ..registerLazySingleton<TripPushMessaging>(
        () => FirebaseTripPushMessaging(FirebaseMessaging.instance),
      )
      ..registerLazySingleton<PushDeviceCoordinator>(
        () => PushDeviceCoordinator(
          repository: serviceLocator(),
          storage: serviceLocator(),
          messaging: serviceLocator(),
          emergencyMessaging:
              serviceLocator<TripPushMessaging>() as EmergencyPushMessaging,
          chatMessaging:
              serviceLocator<TripPushMessaging>() as ChatPushMessaging,
          clearDisplayed: () =>
              serviceLocator<DeviceWindow>().clearNotifications(),
        ),
      )
      ..registerLazySingleton<PushDeviceLifecycle>(
        () => serviceLocator<PushDeviceCoordinator>(),
      );
  }
}
