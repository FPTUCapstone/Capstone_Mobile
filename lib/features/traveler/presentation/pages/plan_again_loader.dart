import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/scheduling_input_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/scheduling_input_draft.dart';

/// Reads what was entered for one plan into the form draft, then shows the
/// planning page (F07). The page restores the draft when it opens.
class PlanAgainLoader extends StatefulWidget {
  const PlanAgainLoader({
    required this.schedulingRequestId,
    required this.repository,
    required this.draftStore,
    required this.formBuilder,
    super.key,
  });

  final int schedulingRequestId;
  final SchedulingInputRepository repository;
  final CreateItineraryDraftStore draftStore;
  final WidgetBuilder formBuilder;

  @override
  State<PlanAgainLoader> createState() => _PlanAgainLoaderState();
}

class _PlanAgainLoaderState extends State<PlanAgainLoader> {
  bool _loading = true;
  bool _showForm = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final input = await widget.repository.getSchedulingInput(
        widget.schedulingRequestId,
      );
      if (!mounted) return;
      widget.draftStore.draft = draftFromSchedulingInput(input);
      if (input.unavailablePlaceCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${input.unavailablePlaceCount} điểm của lịch trình cũ hiện '
              'không còn chọn được nên đã bỏ khỏi form.',
            ),
          ),
        );
      }
      setState(() => _showForm = true);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showForm) return widget.formBuilder(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Lập lịch trình')),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Chưa lấy được thông tin của lịch trình này, nên form '
                      'chưa được điền.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() => _loading = true);
                        _load();
                      },
                      child: const Text('Thử lại'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _showForm = true),
                      child: const Text('Tự điền form'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
