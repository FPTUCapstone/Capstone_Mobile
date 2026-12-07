import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/entities/operator_check_in_models.dart';

class CheckInParticipantChecklist extends StatelessWidget {
  const CheckInParticipantChecklist({
    required this.participants,
    required this.onToggle,
    this.busy = false,
    super.key,
  });

  final List<BookingParticipantPresence> participants;
  final void Function(int bookingParticipantId, bool present) onToggle;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) return const SizedBox.shrink();

    final presentCount = participants.where((p) => p.isPresent).length;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDDE1E6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Xác nhận hành khách có mặt',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            '$presentCount / ${participants.length} hành khách có mặt',
            style: const TextStyle(fontSize: 12, color: Color(0xFF596573)),
          ),
          const SizedBox(height: 6),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final participant in participants)
                  CheckboxListTile(
                    key: ValueKey(
                      'participant_checkbox_${participant.bookingParticipantId}',
                    ),
                    value: participant.isPresent,
                    onChanged: busy
                        ? null
                        : (value) => onToggle(
                            participant.bookingParticipantId,
                            value ?? false,
                          ),
                    title: Text(
                      participant.fullName,
                      style: const TextStyle(fontSize: 13),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
