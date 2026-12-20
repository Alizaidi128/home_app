import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/export/pdf_delivery.dart';
import '../../data/reports/report_doc.dart';
import '../../data/reports/report_pdf.dart';
import 'report_blocks.dart';

/// A generated report on screen, with the same charts and tables the PDF has.
class ReportViewScreen extends ConsumerStatefulWidget {
  const ReportViewScreen({super.key, required this.doc});
  final ReportDoc? doc;

  @override
  ConsumerState<ReportViewScreen> createState() => _ReportViewScreenState();
}

class _ReportViewScreenState extends ConsumerState<ReportViewScreen> {
  bool _busy = false;

  Future<void> _save(ReportDoc doc) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      ByteData? font;
      try {
        font = await rootBundle.load('assets/fonts/Manrope.ttf');
      } catch (_) {
        font = null;
      }
      final bytes = await buildReportPdf(doc, fallbackFont: font);
      final said = await ref
          .read(pdfDeliveryProvider)
          .deliver(bytes, doc.fileName);
      showSnackOn(messenger, said);
    } catch (e) {
      showSnackOn(messenger, 'Could not make the PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    return PageBody(
      maxWidth: 760,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go('/more/reports'),
              icon: const Icon(LucideIcons.arrowLeft, size: 18),
              label: const Text('Back'),
            ),
          ),
        ),
        if (doc == null)
          const EmptyState(
            icon: LucideIcons.fileChartColumn,
            title: 'This report is gone',
            message: 'Reports are not kept. Open Reports and make it again.',
          )
        else ...[
          ScreenHeader(
            subtitle: doc.subtitle.isEmpty ? 'Report' : doc.subtitle,
            title: doc.title,
            trailing: CircleAction(
              icon: LucideIcons.fileDown,
              label: 'Save as PDF',
              solid: true,
              onTap: () => _save(doc),
            ),
          ).reveal(context, 0),
          for (var i = 0; i < doc.blocks.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.lg),
              child: ReportBlockView(doc.blocks[i]),
            ).reveal(context, 1 + i.clamp(0, 6)),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: _busy ? null : () => _save(doc),
            icon: const Icon(LucideIcons.fileDown, size: 18),
            label: Text(_busy ? 'Making the PDF...' : 'Save as PDF'),
          ),
        ],
      ],
    );
  }
}
