import '../content_library.dart';

/// The only things Looma Guide (and later Looma Buddy) may answer from,
/// built on the phone from the bundled content (LOOMA_AI_SPEC 2.3):
///
/// - every checked guide (verified, no [VERIFY] mark left), never drafts;
/// - every help line in the directory;
/// - a short, true list of how Looma works.
///
/// Nothing about her is in here.
class GuideKnowledge {
  GuideKnowledge._();

  /// Guides the AI may use: the same ones she can read in a release build.
  static List<Guide> guides(ContentLibrary library) =>
      library.guides.where((g) => g.publishable).toList();

  /// How Looma works, written from the real app. Change it when the app
  /// changes.
  static const List<String> howLoomaWorks = [
    'Quick exit: the button at the top right of every screen hides Looma at '
        'once behind a weather screen. To come back, press and hold anywhere '
        'for 1 second, or tap the temperature 3 times. In Me, she can choose '
        'a calculator screen instead: with App lock on, she types her PIN '
        'and presses "="; without App lock, she presses and holds the '
        'display. Me also has "Practice Quick exit".',
    'Posting: in Discuss, every post and reply gets a random alias, like '
        '"Quiet Fern". The alias is different in every discussion, so posts '
        'cannot be linked to her. Her name and email are never shown.',
    'Me too: a tap on "Me too" quietly shows she relates, without writing '
        'a reply.',
    'Reports and moderators: anyone can report a post or reply. After 3 '
        'reports it is hidden until a moderator checks it. Moderators can '
        'keep it or remove it. She can see her own reports in Me.',
    'App lock: in Me, she can set a 6-digit PIN, and use fingerprint or face '
        'unlock if her phone has it. Looma locks when she leaves the app.',
    'Care tools: Breathe (slow breathing with the cat, 1 to 5 minutes), '
        'Ground yourself (5-4-3-2-1), How are you feeling (a private '
        'check-in), My journal, and Safety plan (contacts, a safe place, a '
        'code word).',
    'Privacy of Care: the journal, the mood log and the safety plan are '
        'stored only on her phone, encrypted, and never sent to Looma\'s '
        'servers. On the web they work on phones only (not laptops), need '
        'a Looma PIN, and are kept only in that browser: deleting Looma from '
        'the Home Screen, clearing browser data or signing out removes '
        'them.',
    'Ask Looma Team (in Care): a question for the human Looma team. It is '
        'posted in Discuss and the team answers as "Looma Team".',
    'Gentle mode (Me → Settings): hides numbers like reply and "me too" '
        'counts.',
    'Privacy centre (in Me): explains who can see what, and has "Delete my '
        'account and data".',
    'Guides library and Directory (in Care): short guides she can read '
        'offline, and organisations and help lines with Call and Copy '
        'buttons. Get help (in Care) lists the help lines.',
  ];

  /// The knowledge text sent with each question. Ids are written as
  /// "id: ..." so the AI can name its sources.
  static String build(ContentLibrary library) {
    final b = StringBuffer();
    b.writeln('GUIDES');
    for (final g in guides(library)) {
      b.writeln('id: ${g.id}');
      b.writeln('title: ${g.title}');
      for (final s in g.sections) {
        b.writeln('- ${s.heading}: ${s.text}');
      }
      b.writeln();
    }
    b.writeln('HELP LINES');
    for (final e in library.directory) {
      b.writeln('id: ${e.id}');
      b.writeln('name: ${e.name}');
      if (e.number != null) b.writeln('call: ${e.number}');
      if (e.sms != null) b.writeln('SMS: ${e.sms}');
      if (e.whatsapp != null) b.writeln('WhatsApp: ${e.whatsapp}');
      if (e.helps.isNotEmpty) b.writeln('helps with: ${e.helps}');
      if (e.shownHours != null) b.writeln('hours: ${e.shownHours}');
      final checked = e.lastChecked;
      if (checked != null) {
        b.writeln('last checked: ${checked.toIso8601String().split('T')[0]}');
      }
      b.writeln();
    }
    b.writeln('HOW LOOMA WORKS');
    for (final line in howLoomaWorks) {
      b.writeln('- $line');
    }
    return b.toString();
  }
}

/// A source the AI named, checked against the real content.
sealed class GuideSource {
  const GuideSource();
}

class GuideSourceGuide extends GuideSource {
  const GuideSourceGuide(this.guide);
  final Guide guide;
}

class GuideSourceLine extends GuideSource {
  const GuideSourceLine(this.entry);
  final DirectoryEntry entry;
}

/// Keeps only ids that really exist (a checked guide or a directory
/// entry), once each, in the AI's order. Made-up ids are dropped.
List<GuideSource> resolveSources(List<String> ids, ContentLibrary library) {
  final guides = {for (final g in GuideKnowledge.guides(library)) g.id: g};
  final lines = {for (final e in library.directory) e.id: e};
  final seen = <String>{};
  return [
    for (final id in ids)
      if (seen.add(id))
        if (guides[id] case final g?)
          GuideSourceGuide(g)
        else if (lines[id] case final e?)
          GuideSourceLine(e),
  ];
}
