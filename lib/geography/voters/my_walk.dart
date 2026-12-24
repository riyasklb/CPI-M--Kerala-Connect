import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../geo_repository.dart';
import 'branch_data.dart';
import 'voter_data.dart';
import 'voter_walk.dart';

/// This evening's walk of the person signed in, for Home: only for someone
/// whose voter work is one branch or one booth (the same people who get the
/// walk as their Voters page).
class MyWalk {
  MyWalk._(this.scope, this.walk, this.begun, this.size);

  final VoterScope scope;
  final VoterWalk walk;

  /// The walk begun today on this phone, if any.
  final EveningWalk? begun;
  final int size;

  late final WalkToday today = WalkToday(walk, begun, size);

  /// The same voters, with today's walk put aside: other houses are picked.
  MyWalk get afresh => MyWalk._(scope, walk, null, size);

  /// "Booth 28", or "3 booths".
  String get place {
    final booths = {for (final h in walk.houses) h.partNumber};
    return booths.length == 1 ? '${tr('Booth')} ${booths.first}' : '${booths.length} ${tr('booths')}';
  }

  /// The one branch or booth, as the Voters tab works it out; null for others.
  static Future<VoterScope?> _scope() async {
    final geo = GeoRepository.instance;
    if (!geo.canUpdateVoters || OrgRepository.instance.isStateOffice(OrgSession.instance.memberId)) return null;
    final a = geo.voterAccess;
    if (geo.roles.isNotEmpty) return null;
    if (a.booths.isNotEmpty && !a.byBranch) {
      return a.booths.length == 1 ? VoterScope.booth(a.booths.first.id) : null;
    }
    if (!a.byBranch || (a.level ?? 'branch') != 'branch') return null;
    final branches = BranchTotals.of(await BranchLinks.overview(null));
    final id = branches.length == 1 ? branches.first.branchId : null;
    return id == null ? null : VoterScope.branch(null, id);
  }

  static Future<MyWalk?> load() async {
    final scope = await _scope();
    if (scope == null) return null;
    final walk = await VoterWalk.load(scope);
    if (walk.voters == 0) return null;
    return MyWalk._(scope, walk, await EveningWalk.read(scope), await EveningWalk.size());
  }
}
