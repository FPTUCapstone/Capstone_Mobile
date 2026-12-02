import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';

/// UC-05: every role confirms before its session is ended (Traveler and Tour Operator).
void confirmSignOut(BuildContext context, AuthSessionCubit session) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Xác nhận đăng xuất'),
      content: const Text(
        'Bạn có chắc chắn muốn đăng xuất khỏi tài khoản TripMate không?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () {
            Navigator.of(ctx).pop();
            session.signOut();
          },
          child: const Text('Đăng xuất'),
        ),
      ],
    ),
  );
}
