/// Parts of the app that are built but switched off for now. Set a switch
/// to true to bring that part back everywhere; nothing else needs changing.
class AppFeatures {
  AppFeatures._();

  /// Circulars from the State Committee to secretaries, to
  /// secretaries and members, or to chosen committees; edits and history kept.
  static const bool circulars = true;

  /// Committee meetings, minutes and decisions, with the Meetings tab.
  /// Hidden for now: the tables, rules and screens stay in place.
  static const bool meetings = true;

  /// Party work given to members (the Tasks tab, or Tasks in the Party tab
  /// for secretaries). Tasks can be added without a meeting.
  static const bool tasks = true;

  /// Committee and branch group chats and one-to-one messages.
  static const bool chat = true;

  /// The Voter tab for visitors (eligibility check, roll search, official
  /// links). Hidden for now: the screen stays in place.
  static const bool voterHelp = false;

  /// Voters for everyone who works with them: a demo with made-up voters and
  /// numbers, cut to their own committee or booth, switched on and off on the Voters page, where it is marked
  /// as demo. The real voter lists are not touched by it.
  /// TURN OFF (false) before real use.
  static const bool voterDemo = true;
}
