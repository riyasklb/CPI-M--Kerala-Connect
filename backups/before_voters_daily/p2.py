V='lib/geography/voters/'
def rd(p):return open(V+p,encoding='utf-8').read()
def wr(p,s):open(V+p,'w',encoding='utf-8').write(s)
def r(s,a,b,n=1):
    assert s.count(a)==n,(a[:80],s.count(a)); return s.replace(a,b)
# ---------- demo: same for family
s=rd('voter_demo.dart')
s=r(s,"import 'voter_field_map.dart' show fieldMapKey;","import 'voter_data.dart' show VoterJob;\nimport 'voter_field_map.dart' show fieldMapKey;")
s=r(s,"      case 'voter_today':","""      case 'voter_family_apply':
        final id = p['p_voter_id'] as String;
        final people = _peopleOf(id);
        final house = people?.houses.values.where((l) => l.any((v) => v['id'] == id)).firstOrNull;
        const lean = {
          'ours': 'supporter', 'can_win': 'leaning_us', 'neutral': 'undecided',
          'other': 'leaning_away', 'udf': 'opposed', 'bjp': 'opposed',
        };
        for (final raw in house ?? const <Map<String, dynamic>>[]) {
          final v = _noted(raw);
          final side = p['p_side'] ?? v['side'];
          _notes[v['id'] as String] = {
            'p_side': side, 'p_leaning': lean[side], 'p_community': p['p_community'] ?? v['community'],
            'p_status': v['status'], 'p_needs': v['needs'], 'p_phone': v['phone'], 'p_employment': v['employment'],
            'p_remark': v['remark'],
            'p_life': {for (final k in const ['status_on', 'status_place', 'vote_plan', 'born_on', 'wedding_on']) k: v[k]},
          };
        }
        return null;
      case 'voter_today':""")
wr('voter_demo.dart',s)
# ---------- dashboard
s=rd('voter_dashboard_screen.dart')
s=r(s,"import 'polling_day_screen.dart';","import 'polling_day_screen.dart';\nimport 'voter_atlas.dart';")
s=r(s,"import 'voter_list_screen.dart';","import 'voter_house_wall.dart';\nimport 'voter_list_screen.dart';\nimport 'voter_widgets.dart' show voterNum, voterPct;")
s=r(s,"  BoothPoll? _poll;\n","  BoothPoll? _poll;\n  _Who _who = _Who.age;\n")
s=r(s,"class VoterDashboardScreen extends","""enum _Who {
  age('Age'),
  gender('Gender'),
  job('Job'),
  community('Community');

  const _Who(this.label);
  final String label;
}

class VoterDashboardScreen extends""")
s=r(s,"EdgeInsets.fromLTRB(16, 6, 16, 40 +","EdgeInsets.fromLTRB(20, 6, 20, 40 +")
i=s.index("    final ours = d.side['ours'] ?? 0;\n    final oursText"); j=s.index("      const SizedBox(height: 14),\n      Padding(\n        padding: const EdgeInsets.symmetric(horizontal: 4)")
s=s[:i]+"""    const gap = SizedBox(height: 38);
    final polling = [
      ('Will vote', d.polling['will_vote'] ?? 0, null),
      ('Need transport', d.polling['transport'] ?? 0, const VoterFilter(need: 'transport')),
      ('Home voting', d.polling['home_vote'] ?? 0, const VoterFilter(need: 'home_vote')),
      ('Away, coming to vote', d.polling['abroad_coming'] ?? 0, const VoterFilter(status: 'not_here')),
      ('Visit again', d.polling['visit_again'] ?? 0, const VoterFilter(need: 'follow_up')),
      ('Died, still on roll', d.polling['died'] ?? 0, const VoterFilter(status: 'died')),
    ].where((x) => x.$2 > 0).toList();
    return [
      _Top(d: d, enough: _enough),
      if (_names) ...[
        const SizedBox(height: 20),
        Row(children: [
          _Go(label: 'Not visited', count: d.voters - d.visited, onTap: () => _list('Not visited', const VoterFilter(updated: false))),
          const SizedBox(width: 10),
          _Go(label: 'All voters', count: d.voters, onTap: () => _list('All voters', const VoterFilter())),
        ]),
        const SizedBox(height: 34),
        HouseWall(
          key: ValueKey('wall-${widget.scope.partId}-${widget.scope.branchId}'),
          scope: widget.scope,
          canVisit: GeoRepository.instance.canUpdateVoters,
          onChanged: _load,
        ),
      ],
      if (widget.scope.partId != null) ...[const SizedBox(height: 20), ..._boothCards()],
      gap,
      VoterSection(
        title: 'Which side',
        line: d.sideNoted == 0
            ? tr('No sides noted yet. They come from house visits.')
            : '${voterNum(d.sideNoted)} ${tr('of')} ${voterNum(d.voters)} ${tr('voters noted')}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (d.sideNoted > 0) ...[
              SizedBox(
                height: 26,
                child: Row(children: [
                  for (final s in VoterSide.values)
                    if ((d.side[s.db] ?? 0) > 0)
                      Expanded(
                        flex: d.side[s.db]!,
                        child: Container(margin: const EdgeInsets.only(right: 2), color: s.color),
                      ),
                ]),
              ),
              const SizedBox(height: 8),
            ],
            for (final s in VoterSide.values)
              _Row(
                dot: s.color,
                label: s.label,
                count: d.side[s.db] ?? 0,
                share: d.sideNoted >= _enough ? _pct(d.side[s.db] ?? 0, d.sideNoted) : null,
                onTap: () => _list(s.label, VoterFilter(side: s.db)),
              ),
            _Row(
              dot: const Color(0xFFD8CEC8),
              label: 'Not noted yet',
              count: d.side['none'] ?? 0,
              muted: true,
              onTap: () => _list('Side not noted', const VoterFilter(side: 'none')),
            ),
          ],
        ),
      ),
      gap,
      VoterSection(
        title: 'Who the voters are',
        line: _names ? tr('Tap a line for those voters') : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AtlasSwitch<_Who>(
            values: [for (final w in _Who.values) (w, w.label)],
            selected: _who,
            onChanged: (w) => setState(() => _who = w),
          ),
          const SizedBox(height: 10),
          ..._people(d),
        ]),
      ),
      if (polling.isNotEmpty) ...[
        gap,
        VoterSection(
          title: 'For polling day',
          child: Column(children: [
            for (final (label, n, filter) in polling)
              _Row(label: label, count: n, onTap: filter == null ? null : () => _list(label, filter)),
          ]),
        ),
      ],
      if (d.booths.length > 1 || widget.scope.partId == null) ...[
        gap,
        VoterSection(
          title: 'By booth',
          child: Column(
            children: [
              for (final b in d.booths)
                _BoothRow(
                  booth: b,
                  enough: _enough,
                  onTap: () => openVoterDashboard(context, VoterScope.booth(b.partId), '${tr('Booth')} ${b.partNumber}'),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),
"""+s[j:].replace("      const SizedBox(height: 14),\n","",1)
i=s.index("class _Hero extends"); j=s.index("class _Row extends")
s=s[:i]+"""/// How far the visits are, large, with the share that is ours beside it.
class _Top extends StatelessWidget {
  const _Top({required this.d, required this.enough});

  final VoterDashboard d;
  final int enough;

  @override
  Widget build(BuildContext context) {
    final ours = d.side['ours'] ?? 0;
    final share = d.voters == 0 ? 0.0 : d.visited / d.voters;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text('${voterPct(d.visited, d.voters)}%',
                style: const TextStyle(
                    color: atlasGreen, fontSize: 60, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2.4)),
            const SizedBox(height: 4),
            m.Text('${voterNum(d.visited)} ${tr('of')} ${voterNum(d.voters)} ${tr('voters visited')}',
                style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w500)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          m.Text(d.sideNoted >= enough ? '${voterPct(ours, d.sideNoted)}%' : voterNum(ours),
              style: const TextStyle(
                  color: Pal.red, fontSize: 32, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1)),
          const SizedBox(height: 4),
          m.Text('${tr('ours')}, ${voterNum(d.houses)} ${tr('houses')}',
              style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w500)),
        ]),
      ]),
      const SizedBox(height: 14),
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: share),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: v, minHeight: 8, color: atlasGreen, backgroundColor: const Color(0xFFE4F0E9)),
        ),
      ),
    ]);
  }
}

/// A way into a list, with how many are in it.
class _Go extends StatelessWidget {
  const _Go({required this.label, required this.count, required this.onTap});

  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Material(
          color: const Color(0xFFF7F4F2),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: count == 0 ? null : onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    m.Text(voterNum(count),
                        style: const TextStyle(color: Pal.ink, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                    Text(label, style: const TextStyle(color: Pal.inkSoft, fontSize: 13)),
                  ]),
                ),
                if (count > 0) const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
              ]),
            ),
          ),
        ),
      );
}

/// A bar that opens the voters it counts.
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.count, required this.top, required this.total, this.muted = false, required this.onTap});

  final String label;
  final int count;
  final int top;
  final int total;
  final bool muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: count == 0 || !_VoterDashboardScreenState._names ? null : onTap,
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

"""+s[j:]
i=s.index("class _AgeBars extends"); j=s.index("class _BoothRow extends"); s=s[:i]+s[j:]
s=r(s,"  static String _pct(int part, int whole)","""  /// One way of looking at the voters at a time, as bars; those not noted
  /// yet are last and pale.
  List<Widget> _people(VoterDashboard d) {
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
        rows.add(('Other', d.job['other'] ?? 0, const VoterFilter(job: 'other')));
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
        _Bar(label: label, count: n, top: top, total: d.voters, onTap: () => _list(label, f)),
      if (none > 0)
        _Bar(
            label: 'Not noted yet',
            count: none,
            top: top,
            total: d.voters,
            muted: true,
            onTap: () => _list('${_who.label} not noted', noneFilter!)),
      if (_who == _Who.community)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Only as people told us, never guessed.', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        ),
    ];
  }

  static String _pct(int part, int whole)""")
# booth row: visits as a bar
s=r(s,"""                  Text('${formatIndian(b.voters)} ${tr('voters')}',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),""","""                  Text('${formatIndian(b.voters)} ${tr('voters')}',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                        value: visited / 100, minHeight: 5, color: atlasGreen, backgroundColor: const Color(0xFFE4F0E9)),
                  ),""")
s=r(s,"            const SizedBox(width: 4),\n            const Icon(Icons.chevron_right_rounded, size: 18, color: Pal.muted),\n          ],\n        ),\n      ),\n    );\n  }\n}","            const SizedBox(width: 4),\n            const Icon(Icons.chevron_right_rounded, size: 18, color: Pal.muted),\n          ],\n        ),\n      ),\n    );\n  }\n}")
s=s.replace("                    style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w600)),\n                Text(ours,","                    style: const TextStyle(color: atlasGreen, fontSize: 13, fontWeight: FontWeight.w600)),\n                Text(ours,")
s=s.replace("            Column(\n              crossAxisAlignment: CrossAxisAlignment.end,\n              children: [\n                Text('$visited%","            const SizedBox(width: 18),\n            Column(\n              crossAxisAlignment: CrossAxisAlignment.end,\n              children: [\n                Text('$visited%")
wr('voter_dashboard_screen.dart',s)
# ---------- one voter
s=rd('voter_update_screen.dart')
s=r(s,"""            _RollCard(voter: v),
            const SizedBox(height: 12),
            _UpdatedBanner(voter: v, dirty: _dirty),""","""            _RollCard(voter: v),
            if (_family.length > 1) ...[
              const SizedBox(height: 16),
              _FamilyStrip(voters: _family, chosen: v.id, onTap: _saving ? null : (o) => _go(_list.indexOf(o))),
            ],
            const SizedBox(height: 16),
            _UpdatedBanner(voter: v, dirty: _dirty),
            const SizedBox(height: 14),
            _Noted(steps: [
              ('Side', _side != null),
              ('Job', _jobPick != null || (_otherJob && _job.text.trim().isNotEmpty)),
              ('Community', _community != null),
              ('Will vote', _plan != null || (_status != null && !_status!.mayCome)),
            ]),""")
i=s.index("              Wrap(\n                spacing: 8,\n                runSpacing: 8,\n                children: [\n                  for (final l in VoterSide.values)"); j=s.index("              const SmallHeading('Job'),")
s=s[:i]+"""              _SidePicker(value: _side, onPick: (l) => setState(() => _side = _side == l ? null : l)),
"""+s[j:]
s=r(s,"  bool get _hasNext =>","""  /// Everyone of this house in the list it was opened from.
  List<Voter> get _family => _v.householdId == null
      ? const []
      : [for (final o in _list) if (o.householdId == _v.householdId) o];

  bool get _hasNext =>""")
s=r(s,"EdgeInsets.fromLTRB(16, 4, 16, 24 +","EdgeInsets.fromLTRB(20, 4, 20, 24 +")
i=s.index("    return OrgCard(\n      child: Column(\n        crossAxisAlignment: CrossAxisAlignment.stretch,\n        children: [\n          Row(\n            crossAxisAlignment: CrossAxisAlignment.start,"); j=s.index("          if (v.relationName != null) fact(")
s=s[:i]+"""    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(v.name, style: Pal.serif(size: 28, height: 1.15)),
          const SizedBox(height: 4),
          Text(
            [if (v.nameEn != null) v.nameEn!, '${v.age ?? '–'}', tr(v.genderLabel)].join(', '),
            style: const TextStyle(color: Pal.inkSoft, fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
"""+s[j:]
s=r(s,"""              style: TextStyle(color: OrgColors.muted, fontSize: 11.5)),
        ],
      ),
    );""","""              style: TextStyle(color: OrgColors.muted, fontSize: 12)),
        ],
    );""")
s=s.rstrip()+"""

/// The six sides as large blocks: one tap, easy to hit while standing at a
/// door.
class _SidePicker extends StatelessWidget {
  const _SidePicker({required this.value, required this.onPick});

  final VoterSide? value;
  final ValueChanged<VoterSide> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 16) / 3 - 0.01;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in VoterSide.values)
            Semantics(
              button: true,
              selected: s == value,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onPick(s);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: w,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == value ? s.color : s.color.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: s == value ? s.color : s.color.withValues(alpha: 0.35), width: 1.2),
                  ),
                  child: Text(s.label,
                      style: TextStyle(
                        color: s == value && s.color.computeLuminance() < 0.22 ? Colors.white : Pal.ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      )),
                ),
              ),
            ),
        ]);
      });
}

/// The others in the house, to go from one to the next without the list.
class _FamilyStrip extends StatelessWidget {
  const _FamilyStrip({required this.voters, required this.chosen, required this.onTap});

  final List<Voter> voters;
  final String chosen;
  final ValueChanged<Voter>? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: voters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final v = voters[i];
            final on = v.id == chosen;
            return Material(
              color: on ? Pal.ink : const Color(0xFFF3EFEC),
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: on || onTap == null ? null : () => onTap!(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    if (v.isUpdated) ...[
                      Icon(Icons.check_circle_rounded, size: 16, color: on ? Colors.white : OrgColors.success),
                      const SizedBox(width: 6),
                    ],
                    Text('${v.name}, ${v.age ?? '–'}',
                        style: TextStyle(
                            color: on ? Colors.white : Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}

/// What is known so far, in four steps.
class _Noted extends StatelessWidget {
  const _Noted({required this.steps});

  final List<(String, bool)> steps;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, (label, done)) in steps.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: 5,
                decoration: BoxDecoration(
                  color: done ? OrgColors.success : const Color(0xFFE9E3DF),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 5),
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      color: done ? Pal.ink : Pal.muted,
                      fontSize: 12,
                      fontWeight: done ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        ],
      ]);
}
"""
wr('voter_update_screen.dart',s)
