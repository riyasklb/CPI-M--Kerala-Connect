import 'org_models.dart';
import 'org_repository.dart';

/// Demo organisation: the State Committee, all 14 district committees and
/// their area committees, with local committees and branches filled in for
/// Kochi (Ernakulam) and Thiruvananthapuram City.
/// Every person here is fictional; replace with real data from the backend.
OrgRepository buildSampleOrganisation() => _SampleBuilder().build();

class _SampleBuilder {
  final Map<String, OrgUnit> _units = {};
  final Map<String, Member> _members = {};
  final List<Meeting> _meetings = [];
  final List<ActionItem> _actions = [];
  final List<Circular> _circulars = [];
  final Map<String, int> _order = {};
  final DateTime _today = DateTime.now();
  int _people = 0;

  OrgRepository build() {
    final state = _unit(
      id: 'state',
      name: 'Kerala State Committee',
      level: OrgLevel.state,
      place: 'Kerala',
    );
    for (final d in _districts) {
      final district = _unit(
        id: 'd-${_slug(d.name)}',
        name: '${d.name} District Committee',
        level: OrgLevel.district,
        place: d.name,
        parentId: state.id,
      );
      for (final areaName in d.areas) {
        final area = _unit(
          id: '${district.id}-${_slug(areaName)}',
          name: '$areaName Area Committee',
          level: OrgLevel.area,
          place: areaName,
          parentId: district.id,
          membership: 2400 + _spread(5600),
        );
        for (final localName in _locals[areaName] ?? const <String>[]) {
          final local = _unit(
            id: '${area.id}-${_slug(localName)}',
            name: '$localName Local Committee',
            level: OrgLevel.local,
            place: localName,
            parentId: area.id,
            membership: 280 + _spread(600),
          );
          for (final branchName in _branches[localName] ?? const <String>[]) {
            _unit(
              id: '${local.id}-${_slug(branchName)}',
              name: '$branchName Branch',
              level: OrgLevel.branch,
              place: branchName,
              parentId: local.id,
            );
          }
        }
      }
    }
    for (final u in _units.values) {
      _addMeetings(u);
      _addActions(u);
    }
    _addMemberTask();
    _addCirculars();
    return OrgRepository(
      units: _units,
      members: _members,
      meetings: _meetings,
      actions: _actions,
      circulars: _circulars,
      applications: _sampleApplications(),
    );
  }

  /// Gives the demo branch member (first non-secretary seat of Amaravathi
  /// branch) a task of their own, decided at the branch's last meeting.
  void _addMemberTask() {
    const branchId = 'd-ernakulam-kochi-fort-kochi-amaravathi';
    final branch = _units[branchId];
    if (branch == null) return;
    final seat = branch.seats.firstWhere((s) => s.role == CommitteeRole.member);
    _actions.add(ActionItem(
      id: 'ac-$branchId-member',
      unitId: branchId,
      title: 'Collect membership fees from houses in Ward 2',
      assigneeId: seat.memberId,
      due: DateTime(_today.year, _today.month, _today.day + 5),
      meetingId: 'mt-$branchId-1',
    ));
  }

  /// A few applications waiting at Fort Kochi and Vanchiyoor branches.
  List<MembershipApplication> _sampleApplications() {
    const fortKochi = 'd-ernakulam-kochi-fort-kochi';
    const vanchiyoor = 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor';
    DateTime ago(int days) =>
        DateTime(_today.year, _today.month, _today.day - days, 10, 30);
    final list = [
      MembershipApplication(
        id: 'app-1',
        kind: ApplicationKind.join,
        name: 'Aswathy K. R.',
        age: 24,
        phone: '+91 9•••• ••318',
        occupation: 'Nurse',
        locality: 'Amaravathi, Ward 2',
        branchId: '$fortKochi-amaravathi',
        submittedAt: ago(1),
        recommendedBy: 'Branch members of Amaravathi',
      ),
      MembershipApplication(
        id: 'app-2',
        kind: ApplicationKind.join,
        name: 'Rahul P. S.',
        age: 29,
        phone: '+91 9•••• ••507',
        occupation: 'Fish worker',
        locality: 'Veli',
        branchId: '$fortKochi-veli',
        submittedAt: ago(3),
        recommendedBy: 'Two members of Veli branch',
      ),
      MembershipApplication(
        id: 'app-3',
        kind: ApplicationKind.renew,
        name: 'Sherin Thomas',
        age: 41,
        phone: '+91 9•••• ••226',
        occupation: 'Teacher',
        locality: 'Amaravathi, Ward 3',
        branchId: '$fortKochi-amaravathi',
        submittedAt: ago(4),
        membershipNumber: 'EKM-FK-0412',
      ),
      MembershipApplication(
        id: 'app-4',
        kind: ApplicationKind.join,
        name: 'Nikhil Raj',
        age: 22,
        phone: '+91 9•••• ••894',
        occupation: 'Student',
        locality: 'Vanchiyoor',
        branchId: '$vanchiyoor-vanchiyoor-north',
        submittedAt: ago(2),
        recommendedBy: 'Local committee member',
      ),
    ];
    // Keep only applications whose branch exists in the sample organisation.
    return [for (final a in list) if (_units.containsKey(a.branchId)) a];
  }

  OrgUnit _unit({
    required String id,
    required String name,
    required OrgLevel level,
    required String place,
    String? parentId,
    int membership = 0,
  }) {
    final (size, secretariat) = switch (level) {
      OrgLevel.state => (16, 5),
      OrgLevel.district => (11, 4),
      OrgLevel.area => (9, 0),
      OrgLevel.local => (7, 0),
      OrgLevel.branch => (11, 0),
    };
    final seats = <Seat>[Seat(_person().id, CommitteeRole.secretary)];
    for (var i = 0; i < secretariat; i++) {
      seats.add(Seat(_person().id, CommitteeRole.secretariat));
    }
    while (seats.length < size) {
      seats.add(Seat(_person().id, CommitteeRole.member));
    }
    final unit = OrgUnit(
      id: id,
      name: name,
      level: level,
      place: place,
      parentId: parentId,
      seats: seats,
      reportedMembership: level == OrgLevel.branch ? seats.length : membership,
    );
    _order[id] = _order.length;
    _units[id] = unit;
    // The secretary of a lower committee also sits on the committee above.
    if (parentId != null) {
      _units[parentId]!.seats.add(Seat(seats.first.memberId, CommitteeRole.member));
    }
    return unit;
  }

  Member _person() {
    final i = _people++;
    final given = _givenNames[i % _givenNames.length];
    final initials =
        _initials[(i * 7 + i ~/ _givenNames.length) % _initials.length];
    final member = Member(
      id: 'p$i',
      name: '$initials $given',
      occupation: _occupations[(i * 5) % _occupations.length],
      memberSince: 1984 + (i * 13) % 38,
      phoneSuffix: (100 + (i * 37) % 900).toString(),
    );
    _members[member.id] = member;
    return member;
  }

  int _spread(int range) => (_order.length * 7919 + 13) % range;

  DateTime _day(int offset, OrgLevel level) {
    final (hour, minute) = switch (level) {
      OrgLevel.state => (10, 0),
      OrgLevel.district => (10, 30),
      OrgLevel.area => (15, 0),
      OrgLevel.local => (17, 30),
      OrgLevel.branch => (19, 0),
    };
    return DateTime(_today.year, _today.month, _today.day + offset, hour, minute);
  }

  List<String> _agenda(OrgLevel level, int k) {
    final pool = _agendaPool[level]!;
    return [for (var i = 0; i < 3; i++) pool[(k + i) % pool.length]];
  }

  void _addMeetings(OrgUnit u) {
    final k = _order[u.id]!;
    final seats = u.seats;
    final title = '${u.level.title} meeting';
    final lastHeld = 4 + (k * 5) % 24;
    if (u.level.index <= OrgLevel.area.index) {
      _meetings.add(Meeting(
        id: 'mt-${u.id}-0',
        unitId: u.id,
        title: title,
        startsAt: _day(-(lastHeld + 30), u.level),
        venue: defaultVenueFor(u),
        agenda: _agenda(u.level, k + 2),
        status: MeetingStatus.held,
        present: {
          for (var j = 0; j < seats.length; j++)
            if ((j + k) % 5 != 1) seats[j].memberId,
        },
        minutes: _minutes,
      ));
    }
    _meetings.add(Meeting(
      id: 'mt-${u.id}-1',
      unitId: u.id,
      title: title,
      startsAt: _day(-lastHeld, u.level),
      venue: defaultVenueFor(u),
      agenda: _agenda(u.level, k),
      status: MeetingStatus.held,
      present: {
        for (var j = 0; j < seats.length; j++)
          if ((j + k) % 7 != 3) seats[j].memberId,
      },
      minutes: _minutes,
    ));
    // The committees in the "Viewing as" switcher met yesterday and still
    // have to record minutes, so the demo can start from there.
    if (_demoUnits.contains(u.id)) {
      _meetings.add(Meeting(
        id: 'mt-${u.id}-y',
        unitId: u.id,
        title: title,
        startsAt: _day(-1, u.level),
        venue: defaultVenueFor(u),
        agenda: _agenda(u.level, k + 3),
      ));
    }
    _meetings.add(Meeting(
      id: 'mt-${u.id}-2',
      unitId: u.id,
      title: title,
      startsAt: _day(1 + (k * 3) % 18, u.level),
      venue: defaultVenueFor(u),
      agenda: _agenda(u.level, k + 1),
    ));
  }

  void _addActions(OrgUnit u) {
    final k = _order[u.id]!;
    final pool = _taskPool[u.level]!;
    final seats = u.seats;
    for (var i = 0; i < 2; i++) {
      final n = k + i;
      _actions.add(ActionItem(
        id: 'ac-${u.id}-$i',
        unitId: u.id,
        title: pool[n % pool.length],
        // The second task of every committee is on its secretary.
        assigneeId: i == 1 ? seats.first.memberId : seats[(n + 1) % seats.length].memberId,
        due: DateTime(
            _today.year, _today.month, _today.day + ((k * 5 + i * 9) % 22) - 7),
        status: switch (n % 4) {
          0 => ActionStatus.done,
          1 => ActionStatus.inProgress,
          _ => ActionStatus.open,
        },
        meetingId: i == 0 ? 'mt-${u.id}-1' : null,
      ));
    }
  }

  void _addCirculars() {
    List<String> kidsOf(String id) =>
        [for (final u in _units.values) if (u.parentId == id) u.id];
    DateTime day(int offset) =>
        DateTime(_today.year, _today.month, _today.day + offset, 11);
    CircularResponse reply(ResponseStatus status, int daysAgo, [String note = '']) =>
        CircularResponse(status: status, at: day(-daysAgo), note: note);
    const pending = CircularResponse(status: ResponseStatus.pending);
    const ekm = 'd-ernakulam';
    const tvm = 'd-thiruvananthapuram';
    const kochi = 'd-ernakulam-kochi';
    final districts = kidsOf('state');
    final ekmAreas = kidsOf(ekm);
    final tvmAreas = kidsOf(tvm);
    final kochiLocals = kidsOf(kochi);

    // 1. Membership renewal: most districts have replied, and two passed it
    //    down to their areas (Ernakulam's went on to Kochi's local committees).
    final renewal = Circular(
      id: 'cr-renewal',
      fromUnitId: 'state',
      title: 'Membership renewal: send district reports',
      body: 'All district committees should complete membership renewal in '
          'their areas and send a consolidated report with area-wise figures, '
          'new members enrolled, and members not renewed with reasons.',
      issuedAt: day(-6),
      dueBy: day(8),
      targetIds: districts,
      responses: {
        for (var i = 0; i < districts.length; i++)
          districts[i]: switch (i % 5) {
            0 || 1 => reply(ResponseStatus.acknowledged, 5 - i % 3),
            2 => reply(ResponseStatus.actedOn, 2, 'Area-wise figures compiled and sent.'),
            3 => reply(ResponseStatus.acknowledged, 4),
            _ => pending,
          },
        ekm: reply(ResponseStatus.acknowledged, 5, 'Passed on to area committees.'),
        tvm: reply(ResponseStatus.acknowledged, 5, 'Passed on to area committees.'),
      },
    );
    final renewalEkm = Circular(
      id: 'cr-renewal-ekm',
      fromUnitId: ekm,
      forwardedFromId: renewal.id,
      title: renewal.title,
      body: renewal.body,
      issuedAt: day(-5),
      dueBy: day(5),
      targetIds: ekmAreas,
      responses: {
        for (var i = 0; i < ekmAreas.length; i++)
          ekmAreas[i]: i < 3 ? reply(ResponseStatus.acknowledged, 4 - i) : pending,
        kochi: reply(ResponseStatus.acknowledged, 4, 'Passed on to local committees.'),
      },
    );
    final renewalKochi = Circular(
      id: 'cr-renewal-kochi',
      fromUnitId: kochi,
      forwardedFromId: renewalEkm.id,
      title: renewal.title,
      body: renewal.body,
      issuedAt: day(-4),
      dueBy: day(3),
      targetIds: kochiLocals,
      responses: {
        for (var i = 0; i < kochiLocals.length; i++)
          kochiLocals[i]: i.isEven ? reply(ResponseStatus.acknowledged, 3) : pending,
      },
    );
    final renewalTvm = Circular(
      id: 'cr-renewal-tvm',
      fromUnitId: tvm,
      forwardedFromId: renewal.id,
      title: renewal.title,
      body: renewal.body,
      issuedAt: day(-5),
      dueBy: day(6),
      targetIds: tvmAreas,
      responses: {
        for (var i = 0; i < tvmAreas.length; i++)
          tvmAreas[i]: i < 2
              ? reply(ResponseStatus.actedOn, 2, 'Membership registers verified.')
              : pending,
      },
    );

    // 2. Urgent and recent: only a few replies so far.
    final booths = Circular(
      id: 'cr-booths',
      fromUnitId: 'state',
      priority: CircularPriority.urgent,
      title: 'Local body elections: form ward-level booth committees',
      body: 'Booth committees must be formed in every ward before the end of '
          'the month. District committees should confirm the schedule for each '
          'area and report any ward where a committee cannot be formed.',
      issuedAt: day(-2),
      dueBy: day(5),
      targetIds: districts,
      responses: {
        for (var i = 0; i < districts.length; i++)
          districts[i]: i % 4 == 0 ? reply(ResponseStatus.acknowledged, 1) : pending,
      },
    );

    // 3. Older and fully completed.
    final relief = Circular(
      id: 'cr-relief',
      fromUnitId: 'state',
      title: 'Monsoon relief: coordinate volunteer teams',
      body: 'Districts should set up volunteer teams for relief camps, work '
          'with local bodies, and report the number of volunteers deployed.',
      issuedAt: day(-40),
      dueBy: day(-30),
      targetIds: districts,
      responses: {
        for (final d in districts)
          d: reply(ResponseStatus.actedOn, 33, 'Volunteer teams deployed.'),
      },
    );

    // 4. From a district committee to its area committees.
    final convention = Circular(
      id: 'cr-convention',
      fromUnitId: ekm,
      title: 'District cadre convention: confirm delegates',
      body: 'Each area committee should confirm the names of its delegates '
          'for the district cadre convention.',
      issuedAt: day(-3),
      dueBy: day(4),
      targetIds: ekmAreas,
      responses: {
        for (var i = 0; i < ekmAreas.length; i++)
          ekmAreas[i]: switch (i) {
            0 => reply(ResponseStatus.actedOn, 1, 'Delegate list sent.'),
            1 => reply(ResponseStatus.acknowledged, 2),
            _ => pending,
          },
      },
    );

    _circulars.addAll(
        [renewal, renewalEkm, renewalKochi, renewalTvm, booths, relief, convention]);
  }

  static String _slug(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
}

const Set<String> _demoUnits = {
  'state',
  'd-ernakulam',
  'd-ernakulam-kochi',
  'd-ernakulam-kochi-fort-kochi',
  'd-ernakulam-kochi-fort-kochi-amaravathi',
};

const String _minutes =
    'The secretary presented the report. Members discussed each agenda item '
    'and the committee agreed on the follow-up tasks listed below.';

const List<({String name, List<String> areas})> _districts = [
  (name: 'Thiruvananthapuram', areas: ['Thiruvananthapuram City', 'Neyyattinkara', 'Attingal', 'Nedumangad']),
  (name: 'Kollam', areas: ['Kollam', 'Karunagappally', 'Punalur']),
  (name: 'Pathanamthitta', areas: ['Pathanamthitta', 'Thiruvalla', 'Adoor']),
  (name: 'Alappuzha', areas: ['Alappuzha', 'Cherthala', 'Kayamkulam']),
  (name: 'Kottayam', areas: ['Kottayam', 'Changanassery', 'Pala']),
  (name: 'Idukki', areas: ['Thodupuzha', 'Kattappana', 'Munnar']),
  (name: 'Ernakulam', areas: ['Kochi', 'Kalamassery', 'Aluva', 'Tripunithura']),
  (name: 'Thrissur', areas: ['Thrissur', 'Chalakudy', 'Kodungallur']),
  (name: 'Palakkad', areas: ['Palakkad', 'Ottapalam', 'Chittur']),
  (name: 'Malappuram', areas: ['Malappuram', 'Manjeri', 'Tirur']),
  (name: 'Kozhikode', areas: ['Kozhikode', 'Vadakara', 'Koyilandy']),
  (name: 'Wayanad', areas: ['Kalpetta', 'Mananthavady', 'Sulthan Bathery']),
  (name: 'Kannur', areas: ['Kannur', 'Thalassery', 'Payyanur']),
  (name: 'Kasaragod', areas: ['Kasaragod', 'Kanhangad', 'Nileshwar']),
];

const Map<String, List<String>> _locals = {
  'Kochi': ['Fort Kochi', 'Mattancherry', 'Palluruthy', 'Thoppumpady'],
  'Thiruvananthapuram City': ['Pettah', 'Vanchiyoor', 'Kowdiar'],
};

const Map<String, List<String>> _branches = {
  'Fort Kochi': ['Amaravathi', 'Veli', 'Beach Road'],
  'Mattancherry': ['Bazaar Road', 'Chakkamadam'],
  'Vanchiyoor': ['Vanchiyoor North', 'Vanchiyoor South'],
};

// 60 given names x 16 initials gives unique, fictional names.
const List<String> _givenNames = [
  'Anil', 'Bindu', 'Sureshan', 'Lekha', 'Vinod', 'Sreeja', 'Manoj', 'Deepa',
  'Pradeep', 'Ambika', 'Sajeev', 'Reshmi', 'Gopakumar', 'Nisha', 'Bijoy',
  'Sindhu', 'Harikumar', 'Anjana', 'Shibu', 'Prasanna', 'Jayan', 'Latha',
  'Faisal', 'Jaseena', 'Shaji', 'Mini', 'Sudheesh', 'Beena', 'Ajith', 'Remya',
  'Santhosh', 'Divya', 'Unnikrishnan', 'Sabitha', 'Anoop', 'Smitha', 'Sujith',
  'Preetha', 'Vineeth', 'Jisha', 'Salim', 'Rasheeda', 'Shinoj', 'Maya',
  'Dileep', 'Saritha', 'Rejith', 'Bincy', 'Midhun', 'Athira', 'Sanal',
  'Jyothi', 'Nizar', 'Sumayya', 'Jomon', 'Neethu', 'Shalini', 'Arun',
  'Haridas', 'Sobhana',
];

const List<String> _initials = [
  'K.', 'P.', 'M.', 'C.', 'T.', 'V.', 'A.', 'N.',
  'S.', 'E.', 'K. P.', 'P. K.', 'M. K.', 'V. K.', 'T. K.', 'C. P.',
];

const List<String> _occupations = [
  'Teacher', 'Farmer', 'Advocate', 'Nurse', 'Trade union worker',
  'Fish worker', 'Coir worker', 'Engineer', 'Shop owner',
  'Retired government employee', 'Cashew worker', 'Auto-rickshaw driver',
  'Doctor', 'Journalist', 'Cooperative bank employee', 'Student',
];

const Map<OrgLevel, List<String>> _agendaPool = {
  OrgLevel.state: [
    'Report on the political situation',
    'Review of district committee reports',
    'Membership renewal progress',
    'Preparations for local body elections',
    'Campaign and outreach plan for the quarter',
  ],
  OrgLevel.district: [
    'Report from the State Committee meeting',
    'Area-wise membership renewal review',
    'Organising the district cadre convention',
    'Review of elected representatives’ work',
    'Fund collection status',
  ],
  OrgLevel.area: [
    'Report from the District Committee',
    'Local committee reports',
    'House-visit campaign schedule',
    'Issues raised by the public',
    'Mass organisation activities',
  ],
  OrgLevel.local: [
    'Report from the Area Committee',
    'Branch meeting reports',
    'Ward-level public issues',
    'Membership fee collection',
    'Upcoming programmes',
  ],
  OrgLevel.branch: [
    'Report from the Local Committee',
    'Membership fee collection',
    'House visits in the ward',
    'Local issues to take up',
    'Study class',
  ],
};

const Map<OrgLevel, List<String>> _taskPool = {
  OrgLevel.state: [
    'Consolidate district-wise membership renewal report',
    'Circulate campaign guidelines to district committees',
    'Finalise the state convention schedule',
  ],
  OrgLevel.district: [
    'Collect area-wise membership renewal figures',
    'Organise the district cadre convention',
    'Send the monthly report to the State Committee',
  ],
  OrgLevel.area: [
    'Verify local committee membership registers',
    'Prepare the house-visit campaign schedule',
    'Send the monthly report to the District Committee',
  ],
  OrgLevel.local: [
    'Collect branch reports for the Area Committee',
    'Book a venue for the general body meeting',
    'Follow up on ward-level public complaints',
  ],
  OrgLevel.branch: [
    'Collect membership fees',
    'Complete house visits in the ward',
    'Distribute party publications',
  ],
};
