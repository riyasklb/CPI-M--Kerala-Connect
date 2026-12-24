import 'package:flutter/foundation.dart';

import 'org_models.dart';
import 'org_repository.dart';
import '../../app_features.dart';

/// The kinds of people who use the app.
enum SessionRole {
  /// Not signed in: news, programmes, donate, apply (voter help when on).
  guest,

  /// Runs a committee; sees it and everything below it.
  secretary,

  /// Sits on a committee above branch level (not the secretary): sees the
  /// committee and everything below it, and updates only their own tasks.
  committeeMember,

  /// Ordinary member: sees only their own branch.
  branchMember,

  /// Looks after booths and wards for a local body or constituency (see
  /// GeoRepository) and holds no committee position: sees only the
  /// Booths & wards screens, no committees.
  dataAdmin,

  /// In DYFI or SFI but not a party member: sees only their own DYFI / SFI
  /// space (see MassOrgStore), never the party.
  massOrg,
}

/// Who is using the app: a visitor who has not logged in, or a party member
/// who logged in with their phone number. [Backend] sets the role from the
/// positions the member holds in the database.
class OrgSession extends ChangeNotifier {
  OrgSession._();

  static final OrgSession instance = OrgSession._();

  String _unitId = 'state';

  /// Opens as a public visitor until someone logs in.
  SessionRole _role = SessionRole.guest;

  /// The logged-in member.
  String? _memberId;

  SessionRole get role => _role;

  /// The logged-in member's id, or null for a visitor.
  String? get memberId => _memberId;

  /// The committee the member runs or sits on, or their own branch.
  String get unitId => _unitId;
  OrgUnit get unit => OrgRepository.instance.unit(_unitId);

  /// Secretaries run their committee; members can only view and update
  /// their own tasks.
  bool get isSecretary => _role == SessionRole.secretary;

  /// Member of a committee above branch level (not its secretary).
  bool get isCommitteeMember => _role == SessionRole.committeeMember;

  /// Everyone with a place in the party has the Circulars option: circulars
  /// go to secretaries, or to secretaries and members. Each person sees the
  /// ones sent to them (the server checks the same).
  bool get receivesCirculars => AppFeatures.circulars && !isGuest && !isDataAdmin && !isMassOrg;

  /// Ordinary member of a branch.
  bool get isBranchMember => _role == SessionRole.branchMember;

  /// Booths & wards only, without a committee position.
  bool get isDataAdmin => _role == SessionRole.dataAdmin;

  /// DYFI / SFI only (no party record): the app opens on their own space.
  bool get isMassOrg => _role == SessionRole.massOrg;

  /// Not logged in: only the public parts of the app.
  bool get isGuest => _role == SessionRole.guest;

  Member get me => OrgRepository.instance.member(_memberId ?? '');

  /// True when the logged-in person is the secretary of [unitId] itself.
  /// Only then may they schedule its meetings, record minutes, add tasks,
  /// send circulars and reply to circulars for it (the database allows a
  /// secretary to change only their own committee, not the ones below).
  bool runs(String unitId) => isSecretary && unitId == _unitId;

  /// True when the logged-in person is a secretary and [unitId] is their
  /// committee or anything below it: they may keep its member records and
  /// positions (the server checks the same).
  bool manages(String unitId) =>
      isSecretary && OrgRepository.instance.isWithin(unitId, _unitId);

  /// Secretaries and committee members see their committee and every unit
  /// below it; a branch member sees only their own branch.
  bool canSee(String unitId) => switch (_role) {
        SessionRole.guest => false,
        SessionRole.dataAdmin => false,
        SessionRole.massOrg => false,
        SessionRole.branchMember => unitId == _unitId,
        _ => OrgRepository.instance.isWithin(unitId, _unitId),
      };

  void signIn(SessionRole role, String unitId, String memberId) {
    if (_role == role && _unitId == unitId && _memberId == memberId) return;
    _role = role;
    _unitId = unitId;
    _memberId = memberId;
    notifyListeners();
  }

  /// Back to the public visitor view. Use Backend.signOut to also end the
  /// login on the server.
  void signOut() {
    if (_role == SessionRole.guest) return;
    _role = SessionRole.guest;
    _unitId = 'state';
    _memberId = null;
    notifyListeners();
  }
}
