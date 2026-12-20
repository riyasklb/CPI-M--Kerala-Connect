import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../organisation/widgets/my_profile_edit.dart' show GenderField, bloodGroups, genderLabel;
import '../organisation/widgets/top_toast.dart';
import 'mass_org_look.dart';
import 'mass_org_party.dart' show orgColor;
import 'mass_org_screens.dart' show openMassOrgUnit;
import 'mass_org_store.dart';

// "My profile" for DYFI / SFI people, like the party profile: photo, name,
// what they hold, "About me" (their own details, which they can change),
// positions held, settings and sign out. Name and mobile stay with the unit
// secretary (the mobile is the login).

void openMoProfile(BuildContext context, {bool asPage = false}) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MoProfileScreen(partyMember: asPage)),
    );

String _initials(String name) {
  final parts = name.replaceAll('.', ' ').split(' ').where((p) => p.trim().isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final first = parts.length > 1 ? parts[parts.length - 2] : parts.first;
  return (first[0] + parts.last[0]).toUpperCase();
}

/// A person's photo, or their initials.
class MoAvatar extends StatelessWidget {
  const MoAvatar({super.key, required this.person, this.size = 44, this.color = Pal.red, this.background});

  final MoPerson person;
  final double size;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final initials = CircleAvatar(
      radius: size / 2,
      backgroundColor: background ?? color.withValues(alpha: 0.12),
      child: Text(_initials(person.name),
          style: TextStyle(color: color, fontSize: size * 0.34, fontWeight: FontWeight.w700)),
    );
    final path = person.photoPath;
    if (path == null) return initials;
    return FutureBuilder<String?>(
      future: MassOrgStore.instance.personPhotoUrl(path),
      builder: (context, snap) => snap.data == null
          ? initials
          : CircleAvatar(
              radius: size / 2,
              backgroundColor: background ?? color.withValues(alpha: 0.12),
              backgroundImage: NetworkImage(snap.data!),
            ),
    );
  }
}

Future<void> _photoOptions(BuildContext context) async {
  final store = MassOrgStore.instance;
  final hasPhoto = store.me?.photoPath != null;
  final choice = await showOrgSheet<String>(
    context,
    Builder(
      builder: (c) => OrgSheet(
        title: hasPhoto ? 'Change photo' : 'Add a photo',
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded, color: Pal.red),
            title: Text(tr('Take a photo')),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded, color: Pal.red),
            title: Text(tr('Choose from gallery')),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          if (hasPhoto)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Pal.muted),
              title: Text(tr('Remove photo')),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'remove') {
    await runMemberAction(context, store.removeMyPhoto, done: tr('Photo removed.'));
    return;
  }
  try {
    final shot = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 80,
    );
    if (shot == null || !context.mounted) return;
    final bytes = await shot.readAsBytes();
    if (!context.mounted) return;
    await runMemberAction(context, () => store.setMyPhoto(bytes), done: tr('Photo saved.'));
  } catch (_) {
    if (context.mounted) showOrgSnack(context, tr('Could not open the photos.'), kind: ToastKind.error);
  }
}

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
          final d = store.myDetails;
          final roles = store.myRoles;
          final accent = roles.isEmpty ? Pal.red : orgColor(roles.first.orgId);
          final sfi = roles.isNotEmpty && roles.every((r) => r.orgId == 'sfi');
          final top = MediaQuery.paddingOf(context).top;
          final look = MoLook.ofColor(accent);
          void edit() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MoEditProfileScreen()));
          final rows = <(IconData, String, String)>[
            (Icons.call_outlined, 'Phone', me == null ? '' : '+91 ${me.tenDigits}'),
            (Icons.cake_outlined, 'Date of birth', d.birthDate == null ? '' : formatDate(d.birthDate!)),
            (Icons.person_outline_rounded, 'Gender', genderLabel(d.gender)),
            (Icons.bloodtype_outlined, 'Blood group', d.bloodGroup),
            (sfi ? Icons.school_outlined : Icons.work_outline_rounded, sfi ? 'Course and year' : 'Occupation', d.occupation),
            (Icons.menu_book_outlined, 'Education', d.education),
            (Icons.mail_outline_rounded, 'Email', d.email),
            (Icons.home_outlined, 'Address', d.address),
          ];
          return Scaffold(
            backgroundColor: Pal.page,
            body: RefreshIndicator(
              color: accent,
              onRefresh: store.load,
              child: ListView(
                padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Container(
                    padding: EdgeInsets.fromLTRB(16, top + 6, 16, 24),
                    decoration: look.band(),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            tooltip: tr('Back'),
                            icon: Icon(Icons.arrow_back_rounded, color: look.ink),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ),
                        if (me != null)
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              GestureDetector(
                                onTap: () => _photoOptions(context),
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: look.light ? sfiRed : const Color(0xFFE9BE72), width: 2),
                                  ),
                                  child: MoAvatar(
                                    person: me,
                                    size: 96,
                                    color: accent,
                                    background: look.light ? look.tint : Colors.white,
                                  ),
                                ),
                              ),
                              Positioned(
                                right: -2,
                                bottom: 2,
                                child: Material(
                                  color: Colors.white,
                                  shape: const CircleBorder(),
                                  elevation: 2,
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => _photoOptions(context),
                                    child: Padding(
                                      padding: const EdgeInsets.all(7),
                                      child: Icon(Icons.photo_camera_rounded, size: 18, color: accent),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 12),
                        Text(me?.name ?? '', textAlign: TextAlign.center, style: Pal.serif(size: 26, color: look.ink)),
                        const SizedBox(height: 4),
                        Text(
                          [for (final r in roles.take(2)) '${tr(r.kind.label)}, ${store.hasUnit(r.unitId) ? store.unit(r.unitId).label : ''}']
                              .join(' · '),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: look.soft, fontSize: 13.5),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final o in {for (final r in roles) r.orgId})
                              _Chip(icon: Icons.flag_rounded, text: store.orgShort(o), look: look),
                            if (d.occupation.isNotEmpty)
                              _Chip(icon: sfi ? Icons.school_outlined : Icons.work_outline_rounded, text: d.occupation, look: look),
                            if (d.bloodGroup.isNotEmpty) _Chip(icon: Icons.bloodtype_outlined, text: d.bloodGroup, look: look),
                          ],
                        ),
                        if (me != null) ...[
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: edit,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: look.ink,
                              side: BorderSide(color: look.light ? sfiRed : Colors.white.withValues(alpha: 0.7)),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            icon: const Icon(Icons.edit_rounded, size: 17),
                            label: Text(tr('Edit profile')),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (me != null) ...[
                          StarTitle('About me', action: tr('Edit'), onAction: edit),
                          const SizedBox(height: 10),
                          PaperCard(
                            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                            child: Column(
                              children: [
                                for (final (i, (icon, label, value)) in rows.indexed) ...[
                                  if (i > 0) const Divider(height: 1, color: Pal.line, indent: 46),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withValues(alpha: 0.09)),
                                          child: Icon(icon, size: 17, color: accent),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(tr(label),
                                                  style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                              const SizedBox(height: 1),
                                              value.isEmpty
                                                  ? InkWell(
                                                      onTap: edit,
                                                      child: Text(tr('Add'),
                                                          style: TextStyle(color: accent, fontSize: 14, fontWeight: FontWeight.w600)),
                                                    )
                                                  : Text(value, style: const TextStyle(color: Pal.ink, fontSize: 14, height: 1.35)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                        ],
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
                                    child: r.orgId == 'sfi'
                                        ? const SfiEmblem(size: 22)
                                        : Icon(Icons.groups_rounded, color: orgColor(r.orgId), size: 20),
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
                                leading: Icon(Icons.translate_rounded, color: accent),
                                title: Text(tr('Language')),
                                trailing: Text(AppLanguage.instance.isMalayalam ? 'മലയാളം' : 'English',
                                    style: const TextStyle(color: Pal.muted)),
                                onTap: () => showLanguagePicker(context),
                              ),
                              const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                              ListTile(
                                leading: Icon(Icons.notifications_active_outlined, color: accent),
                                title: Text(tr('Notifications')),
                                subtitle: Text(tr('Programmes, meetings, reminders and campaigns'),
                                    style: const TextStyle(fontSize: 12.5)),
                              ),
                              const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                              ListTile(
                                leading: Icon(Icons.lock_outline_rounded, color: accent),
                                title: Text(tr('Privacy')),
                                subtitle: Text(
                                  tr('Your details are seen only by you and the office-bearers of your unit and the committee just above it.'),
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
                                        style: orgFilledButton,
                                        onPressed: () => Navigator.pop(c, true),
                                        child: Text(tr('Sign out'))),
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
            ),
          );
        },
      );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text, required this.look});

  final IconData icon;
  final String text;
  final MoLook look;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: look.tint, borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: look.ink),
            const SizedBox(width: 5),
            Text(text, style: TextStyle(color: look.ink, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

// ------------------------------------------------------------- edit

/// The person changes their own details. Name and mobile are shown but
/// changed only by the unit secretary.
class MoEditProfileScreen extends StatefulWidget {
  const MoEditProfileScreen({super.key});

  @override
  State<MoEditProfileScreen> createState() => _MoEditProfileScreenState();
}

class _MoEditProfileScreenState extends State<MoEditProfileScreen> {
  final _store = MassOrgStore.instance;
  late final MoDetails _d = _store.myDetails;
  late final _occupation = TextEditingController(text: _d.occupation);
  late final _education = TextEditingController(text: _d.education);
  late final _email = TextEditingController(text: _d.email);
  late final _address = TextEditingController(text: _d.address);
  late DateTime? _birth = _d.birthDate;
  late String _gender = _d.gender;
  late String _blood = _d.bloodGroup;
  String? _error;

  @override
  void dispose() {
    _occupation.dispose();
    _education.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final last = DateTime(now.year - 18, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 22, 1, 1),
      firstDate: DateTime(1940),
      lastDate: last,
      initialEntryMode: DatePickerEntryMode.calendar,
    );
    if (d != null) setState(() => _birth = d);
  }

  Future<void> _save() async {
    final email = _email.text.trim();
    if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = tr('Check the email address.'));
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => _store.updateMyProfile(MoDetailsInput(
        birthDate: _birth,
        gender: _gender,
        bloodGroup: _blood,
        occupation: _occupation.text.trim(),
        education: _education.text.trim(),
        email: email,
        address: _address.text.trim(),
      ).toDetails()),
      done: tr('Profile saved.'),
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final me = _store.me;
          final roles = _store.myRoles;
          final accent = roles.isEmpty ? Pal.red : orgColor(roles.first.orgId);
          final sfi = roles.isNotEmpty && roles.every((r) => r.orgId == 'sfi');
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: AppBar(title: Text(tr('Edit profile'))),
            body: ListView(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (me != null) ...[
                  Center(
                    child: GestureDetector(
                      onTap: () => _photoOptions(context),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          MoAvatar(person: me, size: 96, color: accent),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent,
                                border: Border.all(color: Colors.white, width: 2.5),
                              ),
                              child: const Icon(Icons.photo_camera_rounded, size: 17, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      onPressed: () => _photoOptions(context),
                      child: Text(tr(me.photoPath == null ? 'Add a photo' : 'Change photo'),
                          style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  PaperCard(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Locked(icon: Icons.person_outline_rounded, label: 'Name', value: me.name),
                        const Divider(height: 18, color: Pal.line),
                        _Locked(icon: Icons.call_outlined, label: 'Phone (your login)', value: '+91 ${me.tenDigits}'),
                        const SizedBox(height: 10),
                        Text(tr('To change your name or phone number, ask your unit secretary.'),
                            style: const TextStyle(color: Pal.muted, fontSize: 12, height: 1.35)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const StarTitle('About me'),
                const SizedBox(height: 12),
                TextField(
                  controller: _occupation,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: orgInput(
                    sfi ? 'Course and year' : 'Occupation',
                    hint: sfi ? 'e.g. B.Sc Physics, 2nd year' : null,
                    icon: sfi ? Icons.school_outlined : Icons.work_outline_rounded,
                  ),
                ),
                const SizedBox(height: 12),
                PickerField(
                  icon: Icons.cake_outlined,
                  label: 'Date of birth',
                  value: _birth == null ? tr('Choose') : formatDate(_birth!),
                  onTap: _pickBirth,
                ),
                const SizedBox(height: 14),
                GenderField(value: _gender, onChanged: (v) => setState(() => _gender = v)),
                const SizedBox(height: 14),
                const Text('Blood group', style: TextStyle(color: Pal.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in bloodGroups)
                      ChoiceChip(
                        label: Text(g),
                        selected: _blood == g,
                        onSelected: (on) => setState(() => _blood = on ? g : ''),
                        showCheckmark: false,
                        selectedColor: accent,
                        backgroundColor: Pal.paper,
                        shape: const StadiumBorder(),
                        side: BorderSide(color: _blood == g ? accent : Pal.line),
                        labelStyle: TextStyle(color: _blood == g ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _education,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: orgInput('Education', hint: 'e.g. Plus Two, B.Com, ITI', icon: Icons.menu_book_outlined),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: orgInput('Email', icon: Icons.mail_outline_rounded),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _address,
                  maxLines: 3,
                  minLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: orgInput('Address', hint: 'House name, place, PIN', icon: Icons.home_outlined),
                ),
                const SizedBox(height: 10),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 15, color: Pal.muted),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'All of these are optional. Only you and the office-bearers of your unit and the committee just above it see them.',
                        style: TextStyle(color: Pal.muted, fontSize: 12, height: 1.35),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Pal.red, fontSize: 13)),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(tr('Save')),
                ),
              ],
            ),
          );
        },
      );
}

/// The edit form's values, made into [MoDetails] for saving.
class MoDetailsInput {
  const MoDetailsInput({
    required this.birthDate,
    required this.gender,
    required this.bloodGroup,
    required this.occupation,
    required this.education,
    required this.email,
    required this.address,
  });
  final DateTime? birthDate;
  final String gender;
  final String bloodGroup;
  final String occupation;
  final String education;
  final String email;
  final String address;

  MoDetails toDetails() => MoDetails.fromRow({
        'birth_date': birthDate?.toIso8601String().substring(0, 10),
        'gender': gender,
        'blood_group': bloodGroup,
        'occupation': occupation,
        'education': education,
        'email': email,
        'address': address,
      });
}

class _Locked extends StatelessWidget {
  const _Locked({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 19, color: Pal.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(label), style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                Text(value, style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Icon(Icons.lock_outline_rounded, size: 16, color: Pal.muted),
        ],
      );
}
