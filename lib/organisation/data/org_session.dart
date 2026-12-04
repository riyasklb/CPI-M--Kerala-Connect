import 'package:flutter/foundation.dart';

import 'org_models.dart';
import 'org_repository.dart';

/// Who is using the app in the demo. Each role is the secretary of one
/// committee and sees that committee and everything below it.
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

  String _unitId = 'state';

  String get unitId => _unitId;
  OrgUnit get unit => OrgRepository.instance.unit(_unitId);
  Member get me => OrgRepository.instance.secretaryOf(_unitId)!;

  /// True for the signed-in committee and every unit below it.
  bool canSee(String unitId) => OrgRepository.instance.isWithin(unitId, _unitId);

  void signInAs(String unitId) {
    if (unitId == _unitId) return;
    _unitId = unitId;
    notifyListeners();
  }
}
