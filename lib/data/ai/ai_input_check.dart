import 'package:characters/characters.dart';

import '../../core/utils/content_filter.dart';
import 'ai_service.dart';

/// What the safety check before sending decided (LOOMA_AI_SPEC 2.4).
enum AiInputVerdict {
  /// Fine to send to the AI.
  ok,

  /// Nothing to send.
  empty,

  /// Sounds like she may be in danger: never sent; show the help lines.
  distress,

  /// A phone number, an email, an IC-like number or a link: never sent.
  personalDetails,

  /// Abusive words: never sent (Looma Guide; Kinder words exists for them).
  disrespectful,
}

/// The screens' check before sending, in this order: distress first (so
/// someone in danger always sees the help lines), then personal details,
/// then respect. The AI service runs [AiSafetyGate] again on every call.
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
    // Links: http://… https://… www.…
    RegExp(r'(https?://|www\.)', caseSensitive: false),
    // Web addresses: shop.com, bit.ly/x, name.my …
    RegExp(
      r'\b[a-z0-9-]+\.(com|net|org|my|io|me|co|app|ly|gg|xyz|info|biz|link)'
      r'(?![a-z])',
      caseSensitive: false,
    ),
  ];

  /// Phone numbers, emails, IC numbers and links.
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

/// The AI refused to be called: what she wrote must never be sent.
class AiInputRefused extends AiException {
  AiInputRefused(this.verdict) : super(AiErrorKind.refused, verdict.name);

  final AiInputVerdict verdict;
}

/// The ONE gate every AI call passes through (AiService runs it before
/// any request; screens cannot skip it). In this order:
///
/// 1. Danger: words that suggest she may be in danger, in English, Malay
///    or Manglish. The AI is never called (callers show the help lines).
/// 2. Personal details: phone numbers, emails, IC numbers and links are
///    never sent.
/// 3. Length: Looma Guide 300 characters, every other call 1,500, cut
///    safely (never inside an emoji or a letter, at a space when close).
class AiSafetyGate {
  AiSafetyGate._();

  /// Checks [texts] and returns them cut to [maxChars]. Throws
  /// [AiInputRefused] for danger words or personal details.
  static List<String> pass(List<String> texts, {required int maxChars}) {
    final all = texts.join('\n');
    if (ContentFilter.suggestsDistress(all)) {
      throw AiInputRefused(AiInputVerdict.distress);
    }
    if (AiInputCheck.hasPersonalDetails(all)) {
      throw AiInputRefused(AiInputVerdict.personalDetails);
    }
    return [for (final t in texts) cut(t, maxChars)];
  }

  /// [text] trimmed and cut to at most [maxChars] characters: never in the
  /// middle of an emoji or a letter with accents, and at the last space if
  /// one is near the end (so a word is not cut in half).
  static String cut(String text, int maxChars) {
    final t = text.trim();
    final chars = t.characters;
    if (chars.length <= maxChars) return t;
    final head = chars.take(maxChars).toString();
    final space = head.lastIndexOf(RegExp(r'\s'));
    final cut =
        space > 0 && head.length - space < 40 ? head.substring(0, space) : head;
    return cut.trimRight();
  }
}
