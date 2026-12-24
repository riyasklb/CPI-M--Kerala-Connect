import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:skeletonizer/skeletonizer.dart' show Skeleton;

import '../home/page_bar.dart' show PageTitle;
import '../home/party_style.dart';
import '../home/visitor/visitor_widgets.dart' show openLink;
import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet;
import '../organisation/widgets/top_toast.dart';
import 'media_feed_screen.dart' show MediaEmpty;
import 'media_skeletons.dart';
import 'media_store.dart';

void openMediaAccounts(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaAccountsScreen()));
}

const Map<String, (String, IconData, Color)> _platforms = {
  'facebook': ('Facebook', Icons.facebook_rounded, Color(0xFF1877F2)),
  'instagram': ('Instagram', Icons.camera_alt_rounded, Color(0xFFE1306C)),
  'youtube': ('YouTube', Icons.smart_display_rounded, Color(0xFFFF0000)),
  'x': ('X (Twitter)', Icons.alternate_email_rounded, Color(0xFF111111)),
  'whatsapp': ('WhatsApp channel', Icons.chat_rounded, Color(0xFF1FAF55)),
  'telegram': ('Telegram', Icons.send_rounded, Color(0xFF229ED9)),
  'website': ('Website', Icons.language_rounded, Color(0xFF6F625B)),
};

/// Flow 6: the party's real accounts, State first, then your own district
/// and units. Links only, added by the State and district media teams, so
/// members don't follow fake pages. No passwords are kept in the app.
class MediaAccountsScreen extends StatefulWidget {
  const MediaAccountsScreen({super.key});

  @override
  State<MediaAccountsScreen> createState() => _MediaAccountsScreenState();
}

class _MediaAccountsScreenState extends State<MediaAccountsScreen> {
  final _store = MediaStore.instance;
  late Future<List<MediaAccount>> _load = _store.accounts();

  void _reload() => setState(() => _load = _store.accounts());

  String _unitName(String id) {
    final repo = OrgRepository.instance;
    if (id == 'state') return 'Kerala State Committee';
    if (repo.hasUnit(id)) return repo.unit(id).name;
    for (final u in _store.postUnits) {
      if (u.id == id) return u.name;
    }
    return id;
  }

  bool _canEdit(MediaAccount a) => _store.accountUnits.any((u) => u.id == a.unitId);

  Future<void> _add() async {
    final added = await showOrgSheet<bool>(context, _AddSheet(units: _store.accountUnits));
    if (added == true) _reload();
  }

  Future<void> _remove(MediaAccount a) async {
    try {
      await _store.removeAccount(a.id);
      showTopToast('Removed.', kind: ToastKind.success);
      _reload();
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not removed', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        title: const PageTitle('Official accounts', size: 21),
      ),
      floatingActionButton: _store.accountUnits.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: Pal.red,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Add account'),
            ),
      body: FutureBuilder<List<MediaAccount>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return const MediaEmpty(
                icon: Icons.wifi_off_rounded, title: 'Could not load.', text: 'Check the internet connection and try again.');
          }
          if (!snap.hasData) {
            return MediaSkeleton(
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  PaperCard(padding: const EdgeInsets.all(14), child: Text(fakeText(14))),
                  const SizedBox(height: 20),
                  Text(fakeText(3), style: Pal.serif(size: 16, weight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  PaperCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (final p in const ['youtube', 'facebook', 'instagram'])
                        _AccountRow(account: MediaAccount(id: p, unitId: 'state', platform: p, url: '', label: fakeText(2))),
                    ]),
                  ),
                ],
              ),
            );
          }
          final groups = <String, List<MediaAccount>>{};
          for (final a in snap.data!) {
            groups.putIfAbsent(a.unitId, () => []).add(a);
          }
          final order = groups.keys.toList()
            ..sort((a, b) => a == 'state' ? -1 : (b == 'state' ? 1 : a.length.compareTo(b.length)));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              const PaperCard(
                color: Pal.cream,
                padding: EdgeInsets.all(14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.verified_rounded, color: Pal.media, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Only links added by the party media team. Follow these, not look-alike pages.',
                      style: TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.4),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              if (order.isEmpty)
                const MediaEmpty(
                    icon: Icons.link_off_rounded, title: 'No accounts added yet.', text: 'The media team will add them here.'),
              for (final unit in order) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 6, 0, 8),
                  child: Text(_unitName(unit), style: Pal.serif(size: 16, weight: FontWeight.w600)),
                ),
                PaperCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < groups[unit]!.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 64, color: Pal.line),
                      _AccountRow(
                        account: groups[unit]![i],
                        onRemove: _canEdit(groups[unit]![i]) ? () => _remove(groups[unit]![i]) : null,
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, this.onRemove});

  final MediaAccount account;
  final VoidCallback? onRemove;

  Future<void> _confirm(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this account link?'),
        content: m.Text(account.url),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes == true) onRemove!();
  }

  @override
  Widget build(BuildContext context) {
    final (name, icon, color) = _platforms[account.platform] ?? ('Link', Icons.link_rounded, Pal.muted);
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: 21),
      ),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(name, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      subtitle: account.label.isEmpty ? null : m.Text(account.label),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (onRemove != null)
          IconButton(
            tooltip: tr('Remove'),
            onPressed: () => _confirm(context),
            icon: const Icon(Icons.delete_outline_rounded, color: Pal.muted, size: 20),
          ),
        Skeleton.leaf(
          child: FilledButton(
          onPressed: () => openLink(context, account.url),
          style: FilledButton.styleFrom(
            backgroundColor: color,
            visualDensity: VisualDensity.compact,
            shape: const StadiumBorder(),
          ),
          child: const Text('Follow'),
          ),
        ),
      ]),
    );
  }
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.units});

  final List<MediaPostUnit> units;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  late String _unit = widget.units.first.id;
  String _platform = 'facebook';
  final _url = TextEditingController();
  final _label = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final url = _url.text.trim();
    if (!url.startsWith('https://')) {
      showTopToast('Paste the full link, starting with https://', kind: ToastKind.error);
      return;
    }
    setState(() => _busy = true);
    try {
      await MediaStore.instance.addAccount(_unit, _platform, url, _label.text.trim());
      showTopToast('Account added.', kind: ToastKind.success);
      if (mounted) Navigator.of(context).pop(true);
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Add an official account',
      subtitle: tr('A link only. Never type a password here.'),
      children: [
        if (widget.units.length > 1) ...[
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final u in widget.units)
              ChoiceChip(
                label: Text(u.name),
                selected: u.id == _unit,
                onSelected: (_) => setState(() => _unit = u.id),
                selectedColor: Pal.red,
                labelStyle: TextStyle(color: u.id == _unit ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                showCheckmark: false,
              ),
          ]),
          const SizedBox(height: 12),
        ],
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in _platforms.entries)
            ChoiceChip(
              avatar: Icon(e.value.$2, size: 16, color: e.key == _platform ? Colors.white : e.value.$3),
              label: Text(e.value.$1),
              selected: e.key == _platform,
              onSelected: (_) => setState(() => _platform = e.key),
              selectedColor: Pal.red,
              labelStyle: TextStyle(color: e.key == _platform ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
              showCheckmark: false,
            ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: orgInput('Link', hint: 'https://www.facebook.com/…', icon: Icons.link_rounded),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _label,
          decoration: orgInput('Name shown (optional)', hint: '@CPIMKeralam'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: Pal.red,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
