import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/top_toast.dart' show ToastKind;
import '../geo_ui.dart';
import 'voter_atlas.dart' show atlasGreen;
import 'voter_data.dart';
import 'voter_walk.dart';
import 'voter_widgets.dart' show voterNum;

// Who works with these voters and which houses each of them walks. The app
// shares the houses out equally; the branch secretary changes how many each
// one has. If the team changes, the parts are equal again.

class VoterTeamScreen extends StatefulWidget {
  const VoterTeamScreen({super.key, required this.scope, required this.title, required this.tiles});

  final VoterScope scope;
  final String title;

  /// Choosing the people and the booths, for those who may.
  final List<Widget> tiles;

  @override
  State<VoterTeamScreen> createState() => _VoterTeamScreenState();
}

class _VoterTeamScreenState extends State<VoterTeamScreen> {
  VoterWalk? _w;
  bool _failed = false;

  static const colours = [Color(0xFFB3121B), Color(0xFF2F5F7E), Color(0xFFC0892F), Color(0xFF2C8157), Color(0xFF7A4B8C)];

  bool _onTop = false;

  /// Loads at first, and again when a page opened from here is closed: the
  /// team or the booths may have changed there.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = ModalRoute.isCurrentOf(context) ?? true;
    if (now && !_onTop) _load();
    _onTop = now;
  }

  Future<void> _load() async {
    if (_failed) _failed = false;
    try {
      final w = await VoterWalk.load(widget.scope);
      if (mounted) setState(() => _w = w);
    } catch (_) {
      if (mounted) setState(() => _failed = _w == null);
    }
  }

  Future<void> _change(WalkTeam t) async {
    final saved = await showOrgSheet<bool>(context, _ShareSheet(team: t));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar('Team', subtitle: widget.title),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 10, 20, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (w == null)
              _failed
                  ? PaperCard(
                      onTap: _load,
                      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
                    )
                  : const SkeletonList(count: 3)
            else if (w.teams.isNotEmpty) ...[
              Text('Who walks which houses', style: Pal.serif(size: 21)),
              const SizedBox(height: 4),
              const Text('Shared out so that nobody goes to the same house twice. Anyone can still open any house.',
                  style: TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
              const SizedBox(height: 16),
              for (final t in w.teams)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _TeamCard(
                      team: t, several: w.teams.length > 1, onChange: t.canShare && t.members.length > 1 ? () => _change(t) : null),
                ),
              const SizedBox(height: 18),
            ],
            if (widget.tiles.isNotEmpty) ...[
              Text('Choose people and booths', style: Pal.serif(size: 21)),
              const SizedBox(height: 14),
              TileGrid(children: widget.tiles),
            ],
          ],
        ),
      ),
    );
  }
}

/// The houses as one bar, a colour for each person.
class _Bar extends StatelessWidget {
  const _Bar(this.parts);

  final List<int> parts;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 16,
            child: Row(children: [
              for (final (i, n) in parts.indexed)
                if (n > 0)
                  Expanded(
                    flex: n,
                    child: Container(
                      margin: const EdgeInsets.only(right: 2),
                      color: _VoterTeamScreenState.colours[i % _VoterTeamScreenState.colours.length],
                    ),
                  ),
            ]),
          ),
        ),
      );
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.team, required this.several, required this.onChange});

  final WalkTeam team;
  final bool several;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final t = team;
    var from = 0;
    final rows = <Widget>[];
    for (final (i, x) in t.members.indexed) {
      final n = t.parts[i];
      final own = t.houses.sublist(from, from + n);
      final done = own.where((h) => !h.first).length;
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
                color: n == 0 ? const Color(0xFFD8CEC8) : _VoterTeamScreenState.colours[i % _VoterTeamScreenState.colours.length],
                borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              m.Text(x.isMe ? '${tr(x.name)} (${tr('you')})' : tr(x.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 1),
              Text(x.role, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
              if (n > 0) ...[
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                      value: done / n, minHeight: 6, color: atlasGreen, backgroundColor: const Color(0xFFE4F0E9)),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 16),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            m.Text(n == 0 ? tr('Not walking') : '${from + 1}–${from + n}',
                style: TextStyle(
                    color: n == 0 ? Pal.muted : Pal.ink, fontSize: n == 0 ? 13 : 16, fontWeight: FontWeight.w700)),
            if (n > 0)
              Text('$done of ${voterNum(n)} done', style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
          ]),
        ]),
      ));
      from += n;
    }
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        m.Text(
            [
              if (several) tr(t.branchName),
              '${tr('Booth')} ${t.partNumber}',
              tr('${voterNum(t.houses.length)} houses in roll order'),
            ].join(' · '),
            style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 11),
        if (t.members.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Nobody is chosen for these houses yet.', style: TextStyle(color: Pal.muted, fontSize: 13.5)),
          )
        else ...[
          _Bar(t.parts),
          const SizedBox(height: 6),
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 24),
            r,
          ],
        ],
        if (onChange != null)
          TextButton.icon(
            onPressed: onChange,
            style: TextButton.styleFrom(foregroundColor: Pal.red, minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.tune_rounded, size: 20),
            label: const Text('Change who has how many', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

/// More or fewer houses for one person: the others change by themselves, so
/// that every house always has somebody.
class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.team});

  final WalkTeam team;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  late List<int> _n = List.of(widget.team.parts);
  bool _equal = false;
  bool _saving = false;

  int get _all => widget.team.houses.length;

  void _set(int i, int v) {
    HapticFeedback.selectionClick();
    final want = v.clamp(0, _all);
    final others = [for (final (k, n) in _n.indexed) k == i ? 0 : n];
    // Nobody else had any: they share equally what is left.
    if (others.every((n) => n == 0)) {
      for (var k = 0; k < others.length; k++) {
        if (k != i) others[k] = 1;
      }
    }
    final rest = shareOut(_all - want, others);
    setState(() {
      _n = [for (final (k, n) in rest.indexed) k == i ? want : n];
      _equal = false;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await VoterWalk.share(
          widget.team, _equal ? null : {for (final (i, x) in widget.team.members.indexed) x.id: _n[i]});
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e), kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _all < 40 ? 1 : 5;
    Widget round(IconData i, String tip, VoidCallback? f) => IconButton.filled(
          tooltip: tr(tip),
          onPressed: f,
          style: IconButton.styleFrom(
              backgroundColor: Pal.cream, foregroundColor: Pal.ink, disabledBackgroundColor: const Color(0xFFFAF8F7)),
          icon: Icon(i, size: 21),
        );
    return OrgSheet(
      title: 'Who has how many houses?',
      subtitle: 'Change one, and the others change by themselves.',
      children: [
        _Bar(_n),
        const SizedBox(height: 10),
        for (final (i, x) in widget.team.members.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                    color: _n[i] == 0
                        ? const Color(0xFFD8CEC8)
                        : _VoterTeamScreenState.colours[i % _VoterTeamScreenState.colours.length],
                    borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  m.Text(x.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(_n[i] == 0 ? 'Not walking' : x.role, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                ]),
              ),
              round(Icons.remove_rounded, 'Fewer houses', _n[i] == 0 ? null : () => _set(i, _n[i] - step)),
              SizedBox(
                width: 52,
                child: m.Text(voterNum(_n[i]),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Pal.ink, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              round(Icons.add_rounded, 'More houses', _n[i] == _all ? null : () => _set(i, _n[i] + step)),
            ]),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: Pal.red,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: Text(_saving ? 'Saving…' : 'Save', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        TextButton(
          onPressed: _saving
              ? null
              : () => setState(() {
                    _n = shareOut(_all, List.filled(_n.length, 1));
                    _equal = true;
                  }),
          style: TextButton.styleFrom(foregroundColor: Pal.red, minimumSize: const Size.fromHeight(46)),
          child: const Text('Share equally', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
