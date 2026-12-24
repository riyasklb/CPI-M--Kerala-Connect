import 'package:flutter/material.dart';

import 'screens/circular_detail_screen.dart';
import 'screens/committee_detail_screen.dart';
import 'screens/meeting_detail_screen.dart';

void openCommittee(
  BuildContext context,
  String unitId, {
  CommitteeTab tab = CommitteeTab.structure,
  bool replace = false,
}) {
  final route = MaterialPageRoute<void>(
    builder: (_) => CommitteeDetailScreen(unitId: unitId, initialTab: tab),
  );
  if (replace) {
    Navigator.of(context).pushReplacement(route);
  } else {
    Navigator.of(context).push(route);
  }
}

void openMeeting(BuildContext context, String meetingId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => MeetingDetailScreen(meetingId: meetingId)),
  );
}

void openCircular(BuildContext context, String circularId, {String? viewingUnitId}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          CircularDetailScreen(circularId: circularId, viewingUnitId: viewingUnitId),
    ),
  );
}
