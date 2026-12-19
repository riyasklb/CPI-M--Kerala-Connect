import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import 'mass_org_party.dart' show orgColor;
import 'mass_org_screens.dart' show openMassOrgUnit;
import 'mass_org_store.dart';

// "My profile" for DYFI / SFI people, laid out like the party profile:
// a coloured header with the initials, the positions held, settings and
// sign out.

void openMoProfile(BuildContext context, {bool asPage = false}) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MoProfileScreen(partyMember: asPage)),
    );

class MoProfileScreen extends StatelessWidget {
  const MoProfileScreen({super.key, this.partyMember = false});

  /// Opened from the party app: signing out is on the party profile.
  final bool partyMember;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final me = store.me;
          final roles = store.myRoles;
          final accent = roles.isEmpty ? Pal.red : orgColor(roles.first.orgId);
          final top = MediaQuery.paddingOf(context).top;
          final initials = () {
            final parts = (me?.name ?? '').replaceAll('.', ' ').split(' ').where((p) => p.trim().isNotEmpty).toList();
            if (parts.isEmpty) return '?';
            final first = parts.length > 1 ? parts[parts.length - 2] : parts.first;
            return (first[0] + parts.last[0]).toUpperCase();
          }();
          return Scaffold(
            backgroundColor: Pal.page,
            body: ListView(
              padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                Container(
                  padding: EdgeInsets.fromLTRB(16, top + 6, 16, 26),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accent, Color.lerp(accent, Colors.black, 0.35)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: tr('Back'),
                          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      CircleAvatar(
                        radius: 44,
                        backgroundColor: Colors.white,
                        child: Text(initials, style: TextStyle(color: accent, fontSize: 28, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 12),
                      Text(me?.name ?? '', style: Pal.serif(size: 26, color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(
                        [for (final r in roles.take(2)) '${tr(r.kind.label)}, ${store.hasUnit(r.unitId) ? store.unit(r.unitId).label : ''}']
                            .join(' · '),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 13.5),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final o in {for (final r in roles) r.orgId})
                            _Chip(icon: Icons.flag_rounded, text: store.orgShort(o)),
                          if ((me?.tenDigits ?? '').isNotEmpty) _Chip(icon: Icons.phone_rounded, text: '+91 ${me!.tenDigits}'),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const StarTitle('Positions held'),
                      const SizedBox(height: 10),
                      PaperCard(
                        padding: EdgeInsets.zero,
                        radius: 18,
                        child: Column(
                          children: [
                            for (final (i, r) in roles.indexed) ...[
                              if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                              ListTile(
                                onTap: store.hasUnit(r.unitId) ? () => openMassOrgUnit(context, r.unitId) : null,
                                leading: CircleAvatar(
                                  backgroundColor: orgColor(r.orgId).withValues(alpha: 0.12),
                                  child: Icon(Icons.groups_rounded, color: orgColor(r.orgId), size: 20),
                                ),
                                title: Text(store.hasUnit(r.unitId) ? store.unit(r.unitId).label : r.unitId,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                                subtitle: Text(
                                  [
                                    '${store.orgShort(r.orgId)} · ${tr(r.kind.label)}',
                                    if (r.startedOn != null) '${tr('since')} ${formatDate(r.startedOn!)}',
                                  ].join(' · '),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      const StarTitle('Settings'),
                      const SizedBox(height: 10),
                      PaperCard(
                        padding: EdgeInsets.zero,
                        radius: 18,
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.translate_rounded, color: Pal.red),
                              title: Text(tr('Language')),
                              trailing: Text(AppLanguage.instance.isMalayalam ? 'മലയാളം' : 'English',
                                  style: const TextStyle(color: Pal.muted)),
                              onTap: () => showLanguagePicker(context),
                            ),
                            const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                            ListTile(
                              leading: const Icon(Icons.notifications_active_outlined, color: Pal.red),
                              title: Text(tr('Notifications')),
                              subtitle: Text(tr('Programmes, reminders, reports and campaigns'),
                                  style: const TextStyle(fontSize: 12.5)),
                            ),
                            const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                            ListTile(
                              leading: const Icon(Icons.lock_outline_rounded, color: Pal.red),
                              title: Text(tr('Privacy')),
                              subtitle: Text(
                                tr('Only your name and mobile number are kept. Office-bearers of your unit and the committee just above it see them.'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!partyMember) ...[
                        const SizedBox(height: 22),
                        OutlinedButton.icon(
                          style: orgOutlinedButton,
                          icon: const Icon(Icons.logout_rounded),
                          label: Text(tr('Sign out')),
                          onPressed: () async {
                            final navigator = Navigator.of(context);
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text(tr('Sign out?')),
                                content: Text(tr('You can sign in again with your mobile number.')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
                                  FilledButton(
                                      style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('Sign out'))),
                                ],
                              ),
                            );
                            if (ok == true) {
                              navigator.popUntil((r) => r.isFirst);
                              await Backend.signOut();
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
            Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
