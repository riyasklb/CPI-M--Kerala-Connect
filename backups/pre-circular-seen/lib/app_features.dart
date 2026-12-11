/// Parts of the app that are built but switched off for now. Set a switch
/// to true to bring that part back everywhere; nothing else needs changing.
class AppFeatures {
  AppFeatures._();

  /// Circulars from the State Committee to every committee secretary, with
  /// replies, edits and full history.
  static const bool circulars = true;

  /// Committee meetings, minutes and decisions, with the Meetings tab.
  /// Hidden for now: the tables, rules and screens stay in place.
  static const bool meetings = false;

  /// Party work given to members (the Tasks tab, or Tasks in the Party tab
  /// for secretaries). Tasks can be added without a meeting.
  static const bool tasks = true;

  /// Committee and branch group chats and one-to-one messages.
  static const bool chat = true;

  /// The Voter tab for visitors (eligibility check, roll search, official
  /// links). Hidden for now: the screen stays in place.
  static const bool voterHelp = false;

  /// Voter overview: fill the rest of Kerala with made-up figures (real place
  /// names) around the real loaded booths, shown together without a label.
  /// TURN OFF (false) before real use, so only real rolls are counted.
  static const bool voterOverviewSample = true;
}
