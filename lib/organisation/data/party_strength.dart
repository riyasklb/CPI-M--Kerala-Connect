import 'org_models.dart';

/// CPI(M) Kerala's committees, as reported for the 24th State Conference
/// (Kollam, March 2025): 14 district, 210 area and 2,444 local committees
/// and 38,426 branches. Update these after each conference.
///
/// The app shows these as the party's strength. Who actually receives a
/// circular is every committee set up in the app at the chosen levels; the
/// two match once every committee has been entered.
class PartyStrength {
  PartyStrength._();

  static const String asOf = 'March 2025';
  static const String source = '24th State Conference, Kollam';

  static int committeesAt(OrgLevel level) => switch (level) {
        OrgLevel.state => 1,
        OrgLevel.district => 14,
        OrgLevel.area => 210,
        OrgLevel.local => 2444,
        OrgLevel.branch => 38426,
      };

  /// Every committee and branch below the State Committee.
  static int get belowState =>
      committeesAt(OrgLevel.district) +
      committeesAt(OrgLevel.area) +
      committeesAt(OrgLevel.local) +
      committeesAt(OrgLevel.branch);
}
