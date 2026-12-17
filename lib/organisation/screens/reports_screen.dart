import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import 'report_tree_screen.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

export 'analysis_screen.dart' show openAnalysis;

/// Secretaries' reports from everything below, as a tree.
void openReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => ReportTreeScreen(unitId: unitId)));

// ------------------------------------------------------------ periods

enum ReportPeriod {
  month('This month'),
  days30('Last 30 days'),
  months3('Last 3 months');

  const ReportPeriod(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      ReportPeriod.month => (DateTime(today.year, today.month, 1), today),
      ReportPeriod.days30 => (today.subtract(const Duration(days: 29)), today),
      ReportPeriod.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

class PeriodChips extends StatelessWidget {
  const PeriodChips({super.key, required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final p in ReportPeriod.values)
          ChoiceChip(
            label: Text(p.label),
            selected: value == p,
            onSelected: (_) => onChanged(p),
            selectedColor: OrgColors.deepRed,
            labelStyle: TextStyle(
              color: value == p ? Colors.white : OrgColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
            backgroundColor: Colors.white,
            side: const BorderSide(color: OrgColors.line),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }
}

Color pctColor(int? pct) => pct == null
    ? OrgColors.muted
    : pct >= 75
        ? OrgColors.success
        : pct >= 55
            ? OrgColors.warning
            : OrgColors.brandRed;
