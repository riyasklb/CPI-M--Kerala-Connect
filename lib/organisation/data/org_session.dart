import 'package:flutter/foundation.dart';

import 'org_models.dart';
import 'org_repository.dart';

/// Who is using the app in the demo: a public visitor who has not signed in
/// (news, programmes, donate, apply), the secretary of a committee (sees that
/// committee and everything below it) or an ordinary branch member (sees
/// only their own branch, and cannot run it).
class OrgSession extends ChangeNotifier {
  OrgSession._();

  static final OrgSession instance = OrgSession._();

  /// Committees offered in the "Viewing as" switcher, top level first.
  static const List<String> demoUnitIds = [
    'state',
    'd-ernakulam',
    'd-ernakulam-kochi',
    'd-ernakulam-kochi-fort-kochi',
    'd-ernakulam-kochi-fort-kochi-amaravathi',
  ];

  /// Branch of the ordinary member offered in the switcher.
  static const String demoMemberBranchId = 'd-ernakulam-kochi-fort-kochi-amaravathi';

  String _unitId = 'state';

  /// True until someone signs in: the app opens as a public visitor.
  bool _guest = true;

  /// Set when signed in as an ordinary member rather than a secretary.
  String? _memberId;

  /// The signed-in committee, or the member's own branch.
  String get unitId => _unitId;
  OrgUnit get unit => OrgRepository.instance.unit(_unitId);

  /// Secretaries run their committee; members can only view and update
  /// their own tasks.
  bool get isSecretary => !_guest && _memberId == null;

  /// Not signed in: only the public parts of the app.
  bool get isGuest => _guest;

  Member get me {
    final id = _memberId;
    final repo = OrgRepository.instance;
    return id != null ? repo.member(id) : repo.secretaryOf(_unitId)!;
  }

  /// A secretary sees their committee and every unit below it; a member
  /// sees only their own branch.
  bool canSee(String unitId) {
    if (_guest) return false;
    return isSecretary
        ? OrgRepository.instance.isWithin(unitId, _unitId)
        : unitId == _unitId;
  }

  /// The ordinary member used in the demo: the first non-secretary seat
  /// in [demoMemberBranchId].
  static Member demoMember() {
    final repo = OrgRepository.instance;
    final seat = repo
        .unit(demoMemberBranchId)
        .seats
        .firstWhere((s) => s.role == CommitteeRole.member);
    return repo.member(seat.memberId);
  }

  void signInAs(String unitId) {
    if (!_guest && unitId == _unitId && _memberId == null) return;
    _guest = false;
    _unitId = unitId;
    _memberId = null;
    notifyListeners();
  }

  void signInAsMember(String memberId, String branchId) {
    if (!_guest && memberId == _memberId && branchId == _unitId) return;
    _guest = false;
    _unitId = branchId;
    _memberId = memberId;
    notifyListeners();
  }

  /// Back to the public visitor view.
  void signOut() {
    if (_guest) return;
    _guest = true;
    _unitId = 'state';
    _memberId = null;
    notifyListeners();
  }
}
