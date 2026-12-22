V='lib/geography/voters/'
def rd(p):return open(V+p,encoding='utf-8').read()
def wr(p,s):open(V+p,'w',encoding='utf-8').write(s)
def r(s,a,b,n=1):
    assert s.count(a)==n,(a[:70],s.count(a)); return s.replace(a,b)
s=rd('voter_demo.dart')
s=r(s,"      case 'voter_summary':","      case 'voter_dashboard':\n        return _dashboard(p);\n      case 'voter_summary':")
s=r(s,"      if (p['p_need'] != null &&","""      for (final (k, f) in const [('p_side', 'side'), ('p_community', 'community'), ('p_job', 'employment')]) {
        final want = p[k] as String?;
        if (want == null) continue;
        final has = v[f] as String?;
        final known = f != 'employment' || VoterJob.values.any((j) => j.db == has);
        if (want == 'none' ? has != null : (f == 'employment' && want == 'other') ? has == null || known : has != want) {
          return false;
        }
      }
      if (p['p_need'] != null &&""")
s=r(s,"  Future<List<Map<String, dynamic>>> _households(","""  /// A branch or a booth, counted from the same made-up people as its lists,
  /// so every number opens a list of just as many.
  Future<Map<String, dynamic>> _dashboard(Map<String, dynamic> p) async {
    final side = <String, int>{}, gender = <String, int>{}, age = <String, int>{};
    final community = <String, int>{}, job = <String, int>{}, polling = <String, int>{};
    void add(Map<String, int> m, String k) => m[k] = (m[k] ?? 0) + 1;
    var voters = 0, houses = 0, visited = 0;
    final booths = <Map<String, dynamic>>[];
    for (final (i, b) in _scope(p).indexed) {
      if (i % 3 == 2) await Future<void>.delayed(Duration.zero);
      final people = _people(b);
      houses += people.houses.length;
      var seen = 0, ours = 0, noted = 0;
      for (final raw in people.voters) {
        final v = _noted(raw);
        voters++;
        if (v['updated_at'] != null) seen++;
        final sd = v['side'] as String?;
        if (sd != null) noted++;
        if (sd == 'ours') ours++;
        add(side, sd ?? 'none');
        add(gender, v['gender'] as String);
        final a = v['age'] as int;
        add(age, a <= 25 ? '18-25' : a <= 40 ? '26-40' : a <= 55 ? '41-55' : a <= 70 ? '56-70' : '71+');
        add(community, v['community'] as String? ?? 'none');
        final j = v['employment'] as String?;
        add(job, j == null ? 'none' : VoterJob.values.any((x) => x.db == j) ? j : 'other');
        final needs = v['needs'] as List? ?? const [];
        if (needs.contains('transport')) add(polling, 'transport');
        if (needs.contains('home_vote')) add(polling, 'home_vote');
        if (needs.contains('follow_up')) add(polling, 'visit_again');
        final st = v['status'];
        if (st == 'died') add(polling, 'died');
        if (v['vote_plan'] == 'coming') add(polling, st == null ? 'will_vote' : 'abroad_coming');
      }
      visited += seen;
      booths.add({
        'part_id': b.id, 'part_number': b.number, 'ac_number': b.ac.number, 'voters': people.voters.length,
        'visited': seen, 'ours': ours, 'noted': noted,
      });
    }
    return {
      'voters': voters, 'houses': houses, 'visited': visited, 'side': side, 'gender': gender, 'age': age,
      'community': community, 'job': job, 'polling': polling, 'booths': booths,
    };
  }

  Future<List<Map<String, dynamic>>> _households(""")
s=r(s,"      if (p.leaning != null) v['leaning'] = p.leaning;\n      if (p.at != null) {","""      if (p.leaning != null) {
        v['leaning'] = p.leaning;
        v['side'] = switch (p.leaning) {
          'supporter' => 'ours',
          'leaning_us' => 'can_win',
          'undecided' => 'neutral',
          'leaning_away' => 'other',
          // Families together, about two in three UDF.
          _ => p.house % 14 < 9 ? 'udf' : 'bjp',
        };
      }
      if (p.at != null) {
        // The made-up head's family, one community in a house.
        if (p.house % 9 != 4) {
          v['community'] = const {3, 6, 10, 14, 18, 22, 25, 28}.contains(head.name)
              ? 'muslim'
              : const {4, 7, 12, 24}.contains(head.name)
                  ? 'christian'
                  : 'hindu';
        }
        final j = _jobFor(p, i);
        if (j != null) v['employment'] = j;
        if (p.status == null && (p.leaning == 'supporter' || p.leaning == 'leaning_us') && i % 5 != 0) {
          v['vote_plan'] = 'coming';
        }""")
s=r(s,"const _workerNames = [","""/// A likely job for a made-up person; one in eight is not noted.
String? _jobFor(_Person p, int i) {
  if (i % 8 == 3) return null;
  if (p.status == 'abroad') return 'gulf';
  if (p.age >= 62) return i % 3 == 0 ? 'farmer' : 'retired';
  if (p.age <= 22) return 'student';
  final l = p.male
      ? const ['daily_wage', 'private', 'daily_wage', 'business', 'govt', 'farmer', 'private', 'fishing', 'daily_wage', 'no_job']
      : const ['homemaker', 'private', 'homemaker', 'daily_wage', 'govt', 'homemaker', 'private', 'no_job', 'homemaker', 'business'];
  return l[(i * 7 + p.age) % l.length];
}

const _workerNames = [""")
wr('voter_demo.dart',s)
# shared section
s=rd('voter_state_overview.dart')
i=s.index("/// A heading and its one-line answer"); j=s.index("/// This week's visits with the weeks before")
sec=s[i:j].replace('_Section','VoterSection').replace("const VoterSection({required","const VoterSection({super.key, required")
s=(s[:i]+s[j:]).replace('_Section(','VoterSection(')
wr('voter_state_overview.dart',s)
a=rd('voter_atlas.dart'); a=a.rstrip()+'\n\n'+sec.rstrip()+'\n'
wr('voter_atlas.dart',a)
# a booth opens its own page (as in the plan), not straight a list
s=rd('voter_overview_screen.dart')
s=r(s,"    _push(VoterListScreen(scope: VoterScope.booth(partId), title: 'Booth $number voters'));","    _push(VoterDashboardScreen(scope: VoterScope.booth(partId), title: '${tr('Booth')} $number'));")
s=r(s,"import 'voter_data.dart';","import 'voter_dashboard_screen.dart' show VoterDashboardScreen;\nimport 'voter_data.dart';")
wr('voter_overview_screen.dart',s)
