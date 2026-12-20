import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/widgets.dart';
import 'report_kinds.dart';

/// The list of reports. Each opens its own page of choices, then a preview
/// that can be saved as a PDF.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PageBody(
      maxWidth: 760,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/more'),
              icon: const Icon(LucideIcons.arrowLeft, size: 18),
              label: const Text('More'),
            ),
          ),
        ),
        const ScreenHeader(
          subtitle: 'Choose, preview, save as PDF',
          title: 'Reports',
        ).reveal(context, 0),
        for (var i = 0; i < ReportKind.values.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: AppCard(
              onTap: () =>
                  context.push('/more/reports/${ReportKind.values[i].name}'),
              child: Row(
                children: [
                  CategoryBadge(
                    icon: ReportKind.values[i].icon,
                    color: p.accent,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ReportKind.values[i].title,
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ReportKind.values[i].blurb,
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
                ],
              ),
            ).reveal(context, 1 + i),
          ),
      ],
    );
  }
}
