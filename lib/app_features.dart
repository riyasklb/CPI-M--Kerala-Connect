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

  /// Action items from meetings, with the Tasks tab. Hidden for now: the
  /// tables, rules and screens stay in place.
  static const bool tasks = false;

  /// Committee and branch group chats and one-to-one messages.
  static const bool chat = true;

  /// The Voter tab for visitors (eligibility check, roll search, official
  /// links). Hidden for now: the screen stays in place.
  static const bool voterHelp = false;

  /// Voter overview: offer made-up figures for the whole state (real place
  /// names), clearly labelled "Sample", next to the real loaded rolls.
  /// Set to false once real rolls cover enough of Kerala.
  static const bool voterOverviewSample = true;
}
