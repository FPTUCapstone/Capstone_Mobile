import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/entities/booking_participants.dart';
import 'package:trip_mate_mobile/features/booking_participants/presentation/cubit/booking_participants_cubit.dart';

abstract final class BookingParticipantsStrings {
  static const title = 'Danh sách hành khách';
  static const loading = 'Đang tải danh sách hành khách…';
  static const edit = 'Sửa';
  static const save = 'Lưu thay đổi';
  static const cancel = 'Hủy';
  static const saved =
      'Đã cập nhật thông tin hành khách. Nhà điều hành đã được thông báo.';
  static const cancelled = 'Đã hủy khỏi đơn';
  static const fullName = 'Họ tên (như trên giấy tờ)';
  static const phone = 'Số điện thoại';
  static const email = 'Email';
  static const documentType = 'Loại giấy tờ';
  static const documentNumber = 'Số giấy tờ mới (để trống nếu không đổi)';
  static const nationality = 'Quốc tịch (mã 3 ký tự, ví dụ VNM)';
  static const none = 'Không có';
  static const nameRequired = 'Vui lòng nhập họ tên.';
  static const emailInvalid = 'Email không hợp lệ.';
  static const nationalityInvalid = 'Quốc tịch gồm đúng 3 chữ cái.';
  static const adult = 'Người lớn';
  static const child = 'Trẻ em';
  static const infant = 'Em bé';

  static String deadline(String value) =>
      'Có thể sửa đến $value (24 giờ trước giờ khởi hành).';

  static String failure(BookingParticipantsFailureKind kind) => switch (kind) {
    BookingParticipantsFailureKind.signIn =>
      'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    BookingParticipantsFailureKind.notFound =>
      'Không tìm thấy hành khách trong đơn này.',
    BookingParticipantsFailureKind.editClosed =>
      'Không thể sửa nữa: đã quá 24 giờ trước giờ khởi hành, đơn đã check-in hoặc không còn hiệu lực. Vui lòng liên hệ nhà điều hành.',
    BookingParticipantsFailureKind.invalidInput =>
      'Thông tin chưa hợp lệ. Vui lòng kiểm tra lại.',
    BookingParticipantsFailureKind.system =>
      'TripMate tạm thời không thể xử lý yêu cầu. Vui lòng thử lại.',
  };
}

/// Bottom sheet listing the travellers of a tour booking, with inline correction.
class BookingParticipantsSheet extends StatelessWidget {
  const BookingParticipantsSheet({super.key});

  static Future<void> show(BuildContext context, {required int bookingId}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => BlocProvider(
        create: (_) =>
            serviceLocator<BookingParticipantsCubit>(param1: bookingId)..load(),
        child: const BookingParticipantsSheet(),
      ),
    );
  }

  static String typeLabel(String type) => switch (type) {
    'Child' => BookingParticipantsStrings.child,
    'Infant' => BookingParticipantsStrings.infant,
    _ => BookingParticipantsStrings.adult,
  };

  static String formatVietnam(DateTime utc) {
    final local = utc.toUtc().add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)} ${two(local.day)}/${two(local.month)}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: BlocBuilder<BookingParticipantsCubit, BookingParticipantsState>(
        builder: (context, state) {
          final data = state.data;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  BookingParticipantsStrings.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (state.phase == BookingParticipantsPhase.loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (data != null) ...[
                  Text(
                    data.canEdit
                        ? BookingParticipantsStrings.deadline(
                            formatVietnam(data.editDeadlineUtc),
                          )
                        : (data.editBlockedReason ?? ''),
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final participant in data.participants)
                    _ParticipantTile(
                      key: ValueKey('participant-${participant.participantId}'),
                      participant: participant,
                      canEdit: data.canEdit && !participant.isCancelled,
                      saving: state.phase == BookingParticipantsPhase.saving,
                    ),
                ],
                if (state.savedParticipantId != null)
                  Text(
                    BookingParticipantsStrings.saved,
                    style: TextStyle(color: AppColors.success, fontSize: 12),
                  ),
                if (state.failure != null)
                  Text(
                    BookingParticipantsStrings.failure(state.failure!),
                    style: TextStyle(color: AppColors.error, fontSize: 12),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ParticipantTile extends StatefulWidget {
  const _ParticipantTile({
    required this.participant,
    required this.canEdit,
    required this.saving,
    super.key,
  });

  final BookingParticipant participant;
  final bool canEdit;
  final bool saving;

  @override
  State<_ParticipantTile> createState() => _ParticipantTileState();
}

class _ParticipantTileState extends State<_ParticipantTile> {
  final _formKey = GlobalKey<FormState>();
  bool _editing = false;
  late TextEditingController _name;
  late TextEditingController _phone;
  late TextEditingController _email;
  late TextEditingController _document;
  late TextEditingController _nationality;
  String? _documentType;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    final participant = widget.participant;
    _name = TextEditingController(text: participant.fullName);
    _phone = TextEditingController(text: participant.phoneNumber ?? '');
    _email = TextEditingController(text: participant.email ?? '');
    _document = TextEditingController();
    _nationality = TextEditingController(text: participant.nationality ?? '');
    _documentType = participant.idDocumentType;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _document.dispose();
    _nationality.dispose();
    super.dispose();
  }

  String? _nullIfBlank(String value) =>
      value.trim().isEmpty ? null : value.trim();

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final saved = await context.read<BookingParticipantsCubit>().save(
      widget.participant.participantId,
      BookingParticipantUpdate(
        fullName: _name.text.trim(),
        phoneNumber: _nullIfBlank(_phone.text),
        email: _nullIfBlank(_email.text),
        idDocumentType: _documentType,
        idDocumentNumber: _nullIfBlank(_document.text),
        nationality: _nullIfBlank(_nationality.text)?.toUpperCase(),
      ),
    );
    if (saved && mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final participant = widget.participant;
    if (!_editing) {
      final details = [
        BookingParticipantsSheet.typeLabel(participant.participantType),
        if (participant.idDocumentType != null)
          '${participant.idDocumentType} ${participant.idDocumentNumberMasked ?? ''}'
              .trim(),
        if (participant.phoneNumber != null) participant.phoneNumber!,
      ].join(' · ');
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          participant.fullName,
          style: participant.isCancelled
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Text(
          participant.isCancelled
              ? BookingParticipantsStrings.cancelled
              : details,
        ),
        trailing: widget.canEdit
            ? TextButton(
                onPressed: widget.saving
                    ? null
                    : () => setState(() {
                        _reset();
                        _editing = true;
                      }),
                child: const Text(BookingParticipantsStrings.edit),
              )
            : null,
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _name,
            maxLength: 150,
            decoration: const InputDecoration(
              labelText: BookingParticipantsStrings.fullName,
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? BookingParticipantsStrings.nameRequired
                : null,
          ),
          TextFormField(
            controller: _phone,
            maxLength: 20,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: BookingParticipantsStrings.phone,
            ),
          ),
          TextFormField(
            controller: _email,
            maxLength: 256,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: BookingParticipantsStrings.email,
            ),
            validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty) return null;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                  ? null
                  : BookingParticipantsStrings.emailInvalid;
            },
          ),
          DropdownButtonFormField<String?>(
            initialValue: _documentType,
            decoration: const InputDecoration(
              labelText: BookingParticipantsStrings.documentType,
            ),
            items: const [
              DropdownMenuItem(
                value: null,
                child: Text(BookingParticipantsStrings.none),
              ),
              DropdownMenuItem(value: 'CCCD', child: Text('CCCD')),
              DropdownMenuItem(value: 'Passport', child: Text('Hộ chiếu')),
              DropdownMenuItem(value: 'Other', child: Text('Khác')),
            ],
            onChanged: (value) => setState(() => _documentType = value),
          ),
          TextFormField(
            controller: _document,
            maxLength: 50,
            decoration: InputDecoration(
              labelText: BookingParticipantsStrings.documentNumber,
              hintText: participant.idDocumentNumberMasked,
            ),
          ),
          TextFormField(
            controller: _nationality,
            maxLength: 3,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: BookingParticipantsStrings.nationality,
            ),
            validator: (value) {
              final text = (value ?? '').trim();
              return text.isEmpty || RegExp(r'^[A-Za-z]{3}$').hasMatch(text)
                  ? null
                  : BookingParticipantsStrings.nationalityInvalid;
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: widget.saving
                    ? null
                    : () => setState(() => _editing = false),
                child: const Text(BookingParticipantsStrings.cancel),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: widget.saving ? null : _save,
                child: const Text(BookingParticipantsStrings.save),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}
