import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_prompt_cubit.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';

/// TM-244: Home invitation to set travel preferences (UC-09) so tour
/// recommendations (UC-25) have something to match. Renders nothing unless
/// [TravelPreferencesPromptCubit] says the prompt should show.
class TravelPreferencesPromptCard extends StatelessWidget {
  const TravelPreferencesPromptCard({required this.cubit, super.key});

  final TravelPreferencesPromptCubit cubit;

  Future<void> _openPreferences(BuildContext context) async {
    await context.push(AppRoutes.travelerPreferences);
    await cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TravelPreferencesPromptCubit, bool>(
      bloc: cubit,
      builder: (context, visible) {
        if (!visible) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final c = context.tmColors;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: AppCard(
            backgroundColor: c.tealSoftContainer,
            borderColor: c.borderSubtle,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tune, color: c.brandTealDark),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chọn sở thích du lịch',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'TripMate dùng sở thích của bạn để gợi ý tour và lịch '
                        'trình phù hợp. Bạn có thể đổi lại bất cứ lúc nào.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: () => _openPreferences(context),
                            child: const Text('Chọn sở thích'),
                          ),
                          TextButton(
                            onPressed: cubit.dismiss,
                            child: const Text('Để sau'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
