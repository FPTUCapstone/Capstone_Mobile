import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

class GroupCardEditor extends StatefulWidget {
  const GroupCardEditor({
    super.key,
    required this.message,
    required this.onSave,
    this.busy = false,
    this.error,
  });
  final ChatMessage message;
  final Future<bool> Function(String content, ChatMetadata metadata) onSave;
  final bool busy;
  final String? error;
  @override
  State<GroupCardEditor> createState() => _GroupCardEditorState();
}

class _GroupCardEditorState extends State<GroupCardEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.message.metadata?.title ?? widget.message.content,
  );
  late final _content = TextEditingController(
    text: widget.message.metadata?.content ?? '',
  );
  late final _amount = TextEditingController(
    text: widget.message.metadata?.totalAmountVnd?.toString() ?? '',
  );
  late final _bank = TextEditingController(
    text: widget.message.metadata?.bankCode ?? '',
  );
  late final _account = TextEditingController(
    text: widget.message.metadata?.accountNumber ?? '',
  );
  late final _name = TextEditingController(
    text: widget.message.metadata?.accountName ?? '',
  );
  late final _options =
      widget.message.metadata?.pollOptions
          .map((s) => TextEditingController(text: s))
          .toList() ??
      [];
  bool _saving = false;
  bool get _poll => widget.message.type == ChatMessageType.poll;
  bool get _bill => widget.message.type == ChatMessageType.splitBill;
  bool get _voted =>
      widget.message.groupState?.pollVoteCounts.values.any((n) => n > 0) ??
      false;
  int get _oldOptions => widget.message.metadata?.pollOptions.length ?? 0;
  @override
  void dispose() {
    for (final c in [
      _title,
      _content,
      _amount,
      _bank,
      _account,
      _name,
      ..._options,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, int max) => v == null || v.trim().isEmpty
      ? 'Vui lòng nhập thông tin này.'
      : v.trim().length > max
      ? 'Tối đa $max ký tự.'
      : null;
  Future<void> _submit() async {
    if (_saving || widget.busy || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final old = widget.message.metadata;
    if (old == null) return;
    ChatMetadata metadata;
    if (_poll) {
      final options = _options.map((c) => c.text.trim()).toList();
      if (options.toSet().length != options.length) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Các lựa chọn không được trùng nhau.')),
        );
        return;
      }
      metadata = ChatMetadata(title: _title.text.trim(), pollOptions: options);
    } else if (_bill) {
      final amount = int.tryParse(_amount.text);
      if (amount == null ||
          amount <= 0 ||
          amount > 9007199254740991 ||
          old.shares.isEmpty) {
        return;
      }
      metadata = ChatMetadata(
        title: _title.text.trim(),
        totalAmountVnd: amount,
        bankCode: _bank.text.trim(),
        accountNumber: _account.text.trim(),
        accountName: _name.text.trim(),
        shares: [
          for (var i = 0; i < old.shares.length; i++)
            ChatExpenseShare(
              userId: old.shares[i].userId,
              displayName: old.shares[i].displayName,
              amountVnd:
                  amount ~/ old.shares.length +
                  (i < amount % old.shares.length ? 1 : 0),
            ),
        ],
      );
    } else {
      metadata = ChatMetadata(
        title: _title.text.trim(),
        content: _content.text.trim(),
      );
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave(_title.text.trim(), metadata);
      if (mounted && saved) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || widget.busy;
    Widget field(
      TextEditingController c,
      String label,
      int max, {
      bool locked = false,
      bool digits = false,
      String? Function(String?)? validator,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        enabled: !busy && !locked,
        maxLength: max,
        minLines: 1,
        maxLines: digits ? 1 : 3,
        keyboardType: digits ? TextInputType.number : TextInputType.multiline,
        inputFormatters: digits
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        decoration: InputDecoration(labelText: label, counterText: ''),
        validator: validator ?? (v) => _required(v, max),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _poll
                            ? 'Chỉnh sửa bình chọn'
                            : _bill
                            ? 'Chỉnh sửa chia tiền'
                            : 'Chỉnh sửa thông báo',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng chỉnh sửa',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (_poll && _voted)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Đã có phiếu: giữ nguyên câu hỏi và lựa chọn cũ; bạn có thể thêm lựa chọn mới.',
                    ),
                  ),
                field(
                  _title,
                  _poll ? 'Câu hỏi' : 'Tiêu đề',
                  200,
                  locked: _poll && _voted,
                ),
                if (_poll) ...[
                  for (var i = 0; i < _options.length; i++)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: field(
                            _options[i],
                            'Lựa chọn ${i + 1}',
                            200,
                            locked: _voted && i < _oldOptions,
                          ),
                        ),
                        if (_options.length > 2)
                          IconButton(
                            tooltip: 'Xóa lựa chọn ${i + 1}',
                            onPressed: busy || (_voted && i < _oldOptions)
                                ? null
                                : () => setState(() {
                                    _options.removeAt(i).dispose();
                                  }),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                      ],
                    ),
                  if (_options.length < 6)
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => setState(
                              () => _options.add(TextEditingController()),
                            ),
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm lựa chọn'),
                    ),
                ] else if (_bill) ...[
                  field(
                    _amount,
                    'Tổng tiền (VND)',
                    16,
                    digits: true,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n <= 0 || n > 9007199254740991
                          ? 'Nhập số tiền nguyên dương hợp lệ.'
                          : null;
                    },
                  ),
                  field(_bank, 'Ngân hàng nhận', 60),
                  field(
                    _account,
                    'Số tài khoản',
                    30,
                    digits: true,
                    validator: (v) => RegExp(r'^\d{6,30}$').hasMatch(v ?? '')
                        ? null
                        : 'Số tài khoản cần 6–30 chữ số.',
                  ),
                  field(_name, 'Người nhận tiền', 120),
                  const Text(
                    'Khoản chi đã có xác nhận chuyển tiền không thể sửa. Số tiền được chia lại cho danh sách người tham gia ban đầu.',
                  ),
                ] else
                  field(_content, 'Nội dung thông báo', 4000),
                if (widget.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      widget.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: Text(busy ? 'Đang lưu…' : 'Lưu thay đổi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
