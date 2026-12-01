import '../../core/utils/content_filter.dart';

/// What the safety check before sending decided (LOOMA_AI_SPEC 2.4).
enum AiInputVerdict {
  /// Fine to send to the AI.
  ok,

  /// Nothing to send.
  empty,

  /// Sounds like she may be in danger: never sent; show the help lines.
  distress,

  /// A phone number, an email or an IC-like number: never sent.
  personalDetails,

  /// Abusive words: never sent.
  disrespectful,
}

/// Runs before ANY text goes to the AI, in this order: distress first (so
/// someone in danger always sees the help lines), then personal details,
/// then respect.
class AiInputCheck {
  AiInputCheck._();

  static final List<RegExp> _personal = [
    // name@mail.com
    RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}'),
    // IC number: 900101-14-5678 (also without dashes; caught below too).
    RegExp(r'\b\d{6}-\d{2}-\d{4}\b'),
    // Phone numbers and other long numbers: 8 or more digits, allowing
    // spaces, dashes, dots, brackets and +.
    RegExp(r'(\d[ ()+.\-]*){8,}'),
  ];

  static bool hasPersonalDetails(String text) =>
      _personal.any((p) => p.hasMatch(text));

  static AiInputVerdict check(String text) {
    final t = text.trim();
    if (t.isEmpty) return AiInputVerdict.empty;
    if (ContentFilter.suggestsDistress(t)) return AiInputVerdict.distress;
    if (hasPersonalDetails(t)) return AiInputVerdict.personalDetails;
    if (ContentFilter.isDisrespectful(t)) return AiInputVerdict.disrespectful;
    return AiInputVerdict.ok;
  }
}
