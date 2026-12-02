import 'alias.dart';

/// Very small client-side checks that run before a post or reply is sent.
///
/// This is a first line of defence only. Real moderation is the report
/// button + moderator queue. Extend the word lists as needed.
class ContentFilter {
  ContentFilter._();

  static final RegExp _blocked = RegExp(
    r'\b(fuck|fucking|bitch|cunt|pukimak|puki|sial)\b',
    caseSensitive: false,
  );

  /// Words that suggest someone may be in danger, in English, Malay and
  /// Manglish, with common misspellings and short forms. Safety first: a
  /// few false alarms (only the help lines are shown) are better than a
  /// missed one. Spaces, apostrophes and repeated letters are loose.
  static final List<String> _distressPatterns = [
    // ── English ──
    r'\bsu[ie]?c{1,2}i?d(e|al|ing)?', // suicide, sucide, suicidal, suicde
    r'\bk+i+l+\s*(my\s*self|me\s*self|myslef|mysef)', // kill myself, kil myself
    r'\bkms\b',
    r'\bend(ing)?\s+(my|it)\s+(own\s+)?(life|all)',
    r'\btake\s+my\s+(own\s+)?life',
    r'\b(wan(t|na)|wish)\s*(to\s+)?(die|be\s+dead|disappear|vanish)',
    r'\bwish\s+i\s+(was|were)\s+(dead|gone|never\s+born)',
    r'\bi\s*(do\s*n.?t|dont|don\s*t)\s*(want|wanna)\s+to\s+(live|be\s+alive|exist)',
    r'\bdon.?t\s+wanna\s+(live|exist)',
    r'\bno\s+(reason|point)\s+(to|in)\s+(live|living|go(ing)?\s+on)',
    r'\bnothing\s+to\s+live\s+for',
    r'\bbetter\s+off\s+(dead|without\s+me)',
    r'\b(can.?t|cannot|cant)\s+go\s+on',
    r'\b(hurt|harm|cut|cutting|cuttin)\s+my\s*self',
    r'\bself[\s-]?(harm|hurt|injur)',
    r'\bover\s*dos(e|ing)',
    r'\bun\s*alive\s+my\s*self',
    // ── Malay and Manglish ──
    r'\bbunuh\s*diri',
    r'\b(nak|nk|mahu|mau|ingin|rasa\s+nak)\s+(mati|mampus)',
    // "tak nak hidup", "x nak hidup", "taknak hidup" (not "tak hidup":
    // a plant can be "tak hidup").
    r'\b((tak|tk|x|tidak)\s*(nak|nk|mahu|mau|ingin)|tknk|taknak|xnak)\s+hidup',
    r'\b(penat|letih|bosan|jemu)\s+(nak\s+)?hidup',
    r'\btak\s+(guna|ada\s+guna)\s+(aku\s+)?hidup',
    r'\b(baik|lebih\s+baik)\s+(aku|saya|i)\s+mati',
    r'\b(cederakan|sakitkan|lukakan|cedera)\s+diri',
    // "nak hilang" (want to disappear), not "barang hilang je".
    r'\b(nak|nk|rasa\s+nak)\s+hilang\b',
    r'\bhilang\s+dari\s+dunia',
  ];

  static final RegExp _distress = RegExp(
    _distressPatterns.join('|'),
    caseSensitive: false,
  );

  /// True if the text contains language we do not allow.
  static bool isDisrespectful(String text) => _blocked.hasMatch(text);

  /// True if the text suggests the writer may be in distress.
  static bool suggestsDistress(String text) => _distress.hasMatch(text);
}

/// Finds contact details: links, web addresses, emails, @handles and phone
/// numbers. Looma Connect never allows these (safety: no moving a chat
/// somewhere else, no sharing ways to find someone).
///
/// firestore.rules has the same patterns (`noContact`). Change both together.
class ContactFilter {
  ContactFilter._();

  static final List<RegExp> _patterns = [
    // http://… https://… www.…
    RegExp(r'(https?://|www\.)', caseSensitive: false),
    // something.com, name.my, link.io …
    RegExp(
      r'[a-z0-9-]+\.(com|net|org|my|io|me|co|app|ly|gg|xyz|info|biz)(?![a-z])',
      caseSensitive: false,
    ),
    // name@mail.com and @handle
    RegExp(r'@[A-Za-z0-9_]'),
    // 9 or more digits, allowing spaces, dashes, dots, brackets and +
    RegExp(r'([0-9][ ()+.\-]*){9,}'),
  ];

  static bool containsContactDetails(String text) =>
      _patterns.any((p) => p.hasMatch(text));

  /// Shown when a message, bio or alias is refused.
  static const String kindMessage =
      'For your safety, links and contact details are not allowed here.';
}

/// Checks for the chat alias and bio. Each returns null when the text is
/// fine, or a short, kind explanation of what to change.
class ChatProfileChecks {
  ChatProfileChecks._();

  static final RegExp _aliasChars = RegExp(r'^[A-Za-z0-9 _.\-]+$');

  /// "Siti Aminah", "Quiet Fern": two or more capitalised words. Looks like a
  /// real name, or like a post alias (which must never be reused for chat).
  static final RegExp _fullName = RegExp(r'^[A-Z][a-z]+( +[A-Z][a-z]+)+$');

  /// "Looma Team" and "Looma Buddy" (and lookalikes) belong to Looma.
  static const String reservedAlias =
      'That name belongs to Looma. Please choose another.';

  static String? alias(String raw, {String? email, String? displayName}) {
    final alias = raw.trim();
    if (alias.length < 3) return 'Use at least 3 characters.';
    if (alias.length > 20) return 'Use 20 characters or fewer.';
    if (!_aliasChars.hasMatch(alias)) {
      return 'Use only letters, numbers, spaces, dots, dashes or underscores.';
    }
    if (ContactFilter.containsContactDetails(alias) ||
        RegExp(r'[0-9]{7,}').hasMatch(alias)) {
      return ContactFilter.kindMessage;
    }
    if (ContentFilter.isDisrespectful(alias)) {
      return 'Please choose a kinder alias.';
    }
    if (AliasRules.isReserved(alias)) {
      return reservedAlias;
    }
    if (_containsOwnName(alias, email: email, displayName: displayName)) {
      return 'Please do not use your real name or email in your alias.';
    }
    if (_fullName.hasMatch(alias)) {
      return 'That looks like a real name. Try a nickname, like moonreader '
          'or calm_kitten.';
    }
    return null;
  }

  static String? bio(String raw) {
    final bio = raw.trim();
    if (bio.length > 120) return 'Keep it to 120 characters.';
    if (ContactFilter.containsContactDetails(bio)) {
      return ContactFilter.kindMessage;
    }
    if (ContentFilter.isDisrespectful(bio)) {
      return 'Please keep your bio kind.';
    }
    return null;
  }

  /// Words (3+ letters) from her email name or Google display name.
  static bool _containsOwnName(
    String alias, {
    String? email,
    String? displayName,
  }) {
    final words = <String>{
      if (email != null)
        ...email.split('@').first.toLowerCase().split(RegExp('[^a-z]+')),
      if (displayName != null)
        ...displayName.toLowerCase().split(RegExp('[^a-z]+')),
    }.where((w) => w.length >= 3);
    final lower = alias.toLowerCase();
    return words.any(lower.contains);
  }
}
