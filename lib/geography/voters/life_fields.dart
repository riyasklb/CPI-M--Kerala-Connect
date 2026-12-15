import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// Dates and places of life events, shared by the voter's page and the page
// for a family member who is not on the roll.

/// "01-03-2026"
String lifeDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

/// A date that can be picked and cleared.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.start,
    this.future = false,
  });

  final String label;
  final IconData icon;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  /// Where the calendar opens when nothing is picked yet.
  final DateTime? start;

  /// Coming dates too (a wedding).
  final bool future;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? start ?? today,
      firstDate: DateTime(1900),
      lastDate: future ? DateTime(now.year + 3, 12, 31) : today,
      helpText: tr(label),
      initialDatePickerMode: value == null && start != null ? DatePickerMode.year : DatePickerMode.day,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: OrgColors.brandRed),
        ),
        child: child!,
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(16),
      child: InputDecorator(
        isEmpty: v == null,
        decoration: orgInput(label, icon: icon).copyWith(
          suffixIcon: v == null
              ? const Icon(Icons.calendar_month_rounded, color: OrgColors.muted)
              : IconButton(
                  tooltip: tr('Clear'),
                  onPressed: () => onChanged(null),
                  icon: const Icon(Icons.close_rounded, color: OrgColors.muted, size: 20),
                ),
        ),
        child: v == null ? null : m.Text(lifeDate(v), style: const TextStyle(fontSize: 14.5)),
      ),
    );
  }
}

/// More about where someone is now: since when, where, and whether they
/// will come to vote.
class StatusDetails extends StatelessWidget {
  const StatusDetails({
    super.key,
    required this.status,
    required this.on,
    required this.onDate,
    required this.place,
    this.plan,
    this.onPlan,
  });

  final VoterStatus status;
  final DateTime? on;
  final ValueChanged<DateTime?> onDate;
  final TextEditingController place;
  final VotePlan? plan;

  /// Null for someone with no vote here.
  final ValueChanged<VotePlan?>? onPlan;

  @override
  Widget build(BuildContext context) {
    final onPlan = this.onPlan;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status.hasPlace) ...[
            TextField(
              controller: place,
              textCapitalization: TextCapitalization.words,
              decoration: orgInput(
                status == VoterStatus.abroad ? 'Which country or city? (optional)' : 'Which place? (optional)',
                icon: Icons.place_outlined,
              ),
            ),
            const SizedBox(height: 10),
          ],
          DateField(
            label: switch (status) {
              VoterStatus.died => 'Date of death (optional)',
              VoterStatus.married => 'When did they move? (optional)',
              _ => 'Since when? (optional)',
            },
            icon: Icons.event_outlined,
            value: on,
            onChanged: onDate,
          ),
          if (status.mayCome && onPlan != null) ...[
            const SmallHeading('Will they come to vote?'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in VotePlan.values)
                  SoftChip(
                    label: p.label,
                    color: p == VotePlan.coming ? OrgColors.success : OrgColors.text,
                    selected: plan == p,
                    onTap: () => onPlan(plan == p ? null : p),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
