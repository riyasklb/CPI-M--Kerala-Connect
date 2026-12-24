import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import 'voter_atlas.dart' show AtlasSwitch;
import 'voter_dashboard_screen.dart' show VoterDashboard;
import 'voter_data.dart';
import 'voter_widgets.dart' show voterNum, voterPct;

// Age, gender, job and community of the voters, one at a time.

enum _Who {
  age('Age'),
  gender('Gender'),
  job('Job'),
  community('Community');

  const _Who(this.label);
  final String label;
}

class VotersWho extends StatefulWidget {
  const VotersWho({super.key, required this.d, this.onList});

  final VoterDashboard d;

  /// Opens the voters of a bar; null: numbers only.
  final void Function(String label, VoterFilter filter)? onList;

  @override
  State<VotersWho> createState() => _VotersWhoState();
}

class _VotersWhoState extends State<VotersWho> {
  _Who _who = _Who.age;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AtlasSwitch<_Who>(
          values: [for (final w in _Who.values) (w, w.label)],
          selected: _who,
          onChanged: (w) => setState(() => _who = w),
        ),
        const SizedBox(height: 10),
        ..._rows(),
      ]);

  /// One way of looking at the voters at a time, as bars; those not noted
  /// yet are last and pale.
  List<Widget> _rows() {
    final d = widget.d;
    final rows = <(String, int, VoterFilter)>[];
    var none = 0;
    VoterFilter? noneFilter;
    switch (_who) {
      case _Who.age:
        for (final (key, min, max) in const [
          ('18-25', 18, 25), ('26-40', 26, 40), ('41-55', 41, 55), ('56-70', 56, 70), ('71+', 71, null),
        ]) {
          rows.add((key, d.age[key] ?? 0, VoterFilter(ageMin: min, ageMax: max)));
        }
      case _Who.gender:
        for (final (key, label) in const [('female', 'Women'), ('male', 'Men'), ('third_gender', 'Third gender')]) {
          rows.add((label, d.gender[key] ?? 0, VoterFilter(gender: key)));
        }
      case _Who.job:
        for (final j in VoterJob.values) {
          rows.add((j.label, d.job[j.db] ?? 0, VoterFilter(job: j.db)));
        }
        rows.sort((a, b) => b.$2.compareTo(a.$2));
        rows.add((trAs('Other', 'people'), d.job['other'] ?? 0, const VoterFilter(job: 'other')));
        none = d.job['none'] ?? 0;
        noneFilter = const VoterFilter(job: 'none');
      case _Who.community:
        for (final c in VoterCommunity.values) {
          rows.add((c.label, d.community[c.db] ?? 0, VoterFilter(community: c.db)));
        }
        none = d.community['none'] ?? 0;
        noneFilter = const VoterFilter(community: 'none');
    }
    rows.removeWhere((x) => x.$2 == 0);
    final top = rows.fold(none, (a, x) => x.$2 > a ? x.$2 : a);
    return [
      for (final (label, n, f) in rows)
        _Bar(label: label, count: n, top: top, total: d.voters, onTap: widget.onList == null ? null : () => widget.onList!(label, f)),
      if (none > 0)
        _Bar(
            label: 'Not noted yet',
            count: none,
            top: top,
            total: d.voters,
            muted: true,
            onTap: widget.onList == null ? null : () => widget.onList!('${_who.label} not noted', noneFilter!)),
      if (_who == _Who.community)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Only as people told us, never guessed.', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        ),
    ];
  }
}

/// A bar that opens the voters it counts.
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.count, required this.top, required this.total, this.muted = false, required this.onTap});

  final String label;
  final int count;
  final int top;
  final int total;
  final bool muted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: count == 0 ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            SizedBox(
              width: 104,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted ? Pal.muted : Pal.ink, fontSize: 14)),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: top == 0 ? 0.006 : (count / top).clamp(0.006, 1.0),
                  child: Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: muted ? const Color(0xFFDDD5D0) : const Color(0xFF3F6B8C),
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 92,
              child: m.Text.rich(
                TextSpan(children: [
                  TextSpan(text: voterNum(count), style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600)),
                  TextSpan(text: '  ${voterPct(count, total)}%', style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                ]),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ]),
        ),
      );
}
