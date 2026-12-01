# Looma AI spec: "Looma Guide", "Kinder words" and "Looma Buddy · AI" (for the VS Code Claude)

Read this whole file first. Build ONE phase at a time. After each phase: `flutter analyze`, `flutter test`, a short manual test on the emulator AND the iPhone web build, then a commit on branch `feature/ai`.
Stop and report in simple English. Do not start the next phase until the user says "next".

These are FYP2 demo features. FYP1 left out AI. In the app and in the thesis, call them "AI demo" features.

## 0. Rules (do not break these)
1. **Free only.** Use **Firebase AI Logic** with the **Gemini Developer API** on the free tier. The Firebase project stays on the free Spark plan. No Cloud Functions, no paid APIs, no billing account.
2. **No API key in the app or in GitHub.** Firebase AI Logic keeps the key on Google's side. Never paste a Gemini key into Dart, web/index.html or any file.
3. **Privacy first.** On the free tier, Google may use what we send to improve its products, and people at Google may read it. So:
   - Never send the journal, mood log, safety plan, chat profile, email, name, birthday or user id to the AI.
   - Never store AI conversations anywhere: not in Firestore, not on the phone. They live in memory and disappear when the screen closes.
   - Show this note on every AI screen: **"AI demo. Please don't share personal details. Google may review what you type to improve its AI."**
4. **Not a counsellor.** The AI must never diagnose, give doses, or give legal advice. If a message sounds like the person may be in danger, the app must NOT send it to the AI. Show the help lines instead (see 2.4).
5. **Never post for her.** Kinder words only suggests. She must tap to use it, and she can always edit it. The AI only ever posts as Looma Buddy, clearly labelled AI (Phase 4), never in a member's name.
6. **One switch to turn AI off.** If the AI breaks at the booth, everything must still work without it.
7. Same style as the rest of Looma: Newsreader headings, black and white, blush accent, Cupertino feel, haptics, Reduce motion respected. All user-facing text in one place, like the other strings.

## 1. Phase 1: Setup
1. In the Firebase console: open **AI Logic**, choose **Gemini Developer API**, and let the console set it up. Do not link a billing account. Tell the user the exact clicks in simple steps.
2. Add the `firebase_ai` package (`flutter pub add firebase_ai`). If it needs newer `firebase_core` / `firebase_auth` / `cloud_firestore`, upgrade them together and run all tests again.
3. Create `lib/data/ai/ai_config.dart`:
   - `AiConfig.enabled` (bool, default true for the demo)
   - `AiConfig.model`: use the newest **Flash** or **Flash-Lite** Gemini model that the Firebase console shows for the free tier. Keep the name only here.
   - `maxInputChars = 300`, `maxTurns = 8`, `timeout = 20 seconds`
4. Create an interface `AiService` with four methods: `askGuide(...)`, `kinderWords(...)`, `buddyReply(...)` and `reviewSuggestion(...)` (the last two are used in Phase 4). Write a real version using Firebase AI Logic, and a `FakeAiService` for tests. Screens only talk to the interface.
5. Add a setting in **Me → Settings**: "AI demo features" (on/off, saved on the phone). When it is off, or when `AiConfig.enabled` is false, hide all AI entry points.
6. In the Firebase console, set the **per-user rate limit** for AI Logic to a low number (for example 10 requests per minute per user), so one visitor cannot use up the free quota.
7. **App Check:** set it up (reCAPTCHA v3 for web, Play Integrity for Android, debug provider for the emulator). Do NOT turn on enforcement until it works on the iPhone web build. Tell the user how to turn it on.
8. Make sure the web build can reach the AI (Firebase Hosting has no Content Security Policy now; keep it that way, or allow the Firebase AI endpoint if one is added).

Tests: `FakeAiService` works; AI entry points are hidden when the setting is off.

## 2. Phase 2: "Looma Guide" (ask the app)
Name it **Looma Guide**, NOT "Ask Looma", because **"Ask Looma Team"** already exists in Care (questions answered by the human team). Put a small "AI" tag next to the name.

### 2.1 Where
- A new tile in **Care**, just above "Guides library": icon sparkle or chat, title **"Looma Guide"**, subtitle **"Quick answers from Looma's guides and help lines"**.
- Also a small link at the bottom of the Guides list: "Can't find it? Ask Looma Guide".

### 2.2 Screen
- Large title "Looma Guide", the privacy note from rule 3 in a soft card at the top.
- Empty state: the Looma cat (blinking) and "Ask me about Looma, the guides or where to get help."
- 4 suggestion chips: "How do I use Quick exit?", "Who can I call about abuse?", "Tips for exam stress", "Is my journal private?"
- Messages as simple bubbles. Her messages on the right (black), Looma Guide on the left (white card).
- Under each answer: small chips for the sources, for example "Guide: Exam stress: small steps that help" or "Help line: Talian Kasih 15999". Tapping a guide chip opens that guide. Tapping a help line chip opens Get help.
- Footer under every answer: **"AI can make mistakes. This is general information, not medical or legal advice."**
- Input field with a 300 character limit and a send button. While waiting, show the paw loader.
- Keep at most 8 turns. After that: "Let's start fresh" button that clears the chat.

### 2.3 What the AI knows (grounding)
Build the knowledge text on the phone, in `lib/data/ai/guide_knowledge.dart`:
- Every guide in `content/guides.json` where `verified` is true (id, title, sections). Never include unverified guides.
- Every entry in `content/directory.json` (id, name, number or SMS/WhatsApp, what it helps with, hours, last checked).
- A short "How Looma works" list, written from the real app: Quick exit (weather disguise, press and hold 1 second or tap the temperature 3 times to come back; calculator disguise option), random alias when posting, Me too, reports and moderators, App lock, Care tools (Breathe, Ground yourself, How are you feeling, My journal, Safety plan), that the journal, mood log and safety plan are stored only on the phone, Gentle mode, and Privacy centre.

System instruction (keep it in one constant):
- You are Looma Guide, a kind helper inside Looma, a women's community support app in Malaysia.
- Answer ONLY from the knowledge text. If the answer is not there, say you don't know and suggest the Guides library, Ask Looma Team, or the help lines.
- Use short, simple, warm English (the user may write in Malay or Manglish; reply in simple English unless she writes fully in Malay).
- Never diagnose, never give medicine doses, never give legal advice. Never make up phone numbers, names, hours or links.
- If someone may be in danger, tell her to call 999, and give the help lines from the knowledge text.
- Keep answers under 120 words.

Ask for **structured output** (JSON schema) so the app can trust the format:
`{ "answer": string, "sourceIds": [string], "showHelpLines": bool }`
- Only keep `sourceIds` that really exist in guides.json or directory.json. Drop any others.
- If `showHelpLines` is true, show a soft card under the answer: "Want to talk to someone?" with a button to Get help.

### 2.4 Safety check BEFORE sending
Before any message goes to the AI:
1. If `ContentFilter.suggestsDistress(text)` is true: do NOT call the AI. Show the same kind message as the "Are you okay?" sheet, with buttons **"See who I can call"** (opens Get help) and **"Call 999"**.
2. If the text looks like personal details (a phone number, an email, an IC-like number), show "Please remove personal details before sending." and do not send.
3. If `ContentFilter.isDisrespectful(text)`, show "Please keep it respectful." and do not send.

### 2.5 When something goes wrong
- No internet: "You're offline. Looma Guide needs the internet."
- Rate limit or quota: **"Looma Guide is busy right now. Please try again in a minute."**
- Timeout or any other error: "Something went wrong. Please try again." and offer the Guides library.
- The rest of the app must keep working.

Tests (with `FakeAiService`): knowledge text only has verified guides; fake source ids are dropped; distress text never reaches the AI service; personal details are blocked; the busy message shows on a rate-limit error; reduce motion turns off animations.

## 3. Phase 3: "Kinder words" (help to say it kindly)
Today, when a post or reply has a blocked word, the app shows: "Please keep it respectful. Remove any abusive words and try again." (`create_post_screen.dart` line ~102, `post_detail_screen.dart` line ~149). Keep that check. Add a helper on top of it.

### 3.1 Flow
1. She taps Post (or Send on a reply) and `ContentFilter.isDisrespectful` is true.
2. Run `ContentFilter.suggestsDistress` FIRST. If it is true, show the existing "Are you okay?" sheet as today, and do NOT call the AI.
3. Otherwise show a bottom sheet (Cupertino on iPhone):
   - Title: **"Say it more kindly?"**
   - Text: "Some words here are not allowed on Looma. Looma's AI can suggest a kinder way to say the same thing."
   - Buttons: **"Suggest kinder words"** (default), **"I'll edit it myself"**.
4. On "Suggest kinder words": send ONLY the title and text of this post or reply (nothing else) to the AI.
5. Show a preview card: "Your words" (struck through, grey) and "Kinder version". Buttons: **"Use this"**, **"Try again"** (max 2 retries), **"Edit myself"**.
6. "Use this" puts the kinder text into the fields. She can still edit. She must tap Post again herself.
7. Before allowing Post, run `isDisrespectful` again on the new text. If it still fails, show the normal message.

### 3.2 Prompt rules (one constant)
- Rewrite the text so it keeps the same meaning and feelings, but removes insults, swearing and attacks on people.
- Keep it in the same language and style (English, Malay or Manglish). Keep it about the same length or shorter.
- Do not add advice, do not change facts, do not add emojis, do not add new opinions.
- Return JSON: `{ "title": string, "content": string }` (title can be empty for replies).

### 3.3 Errors
Same messages as 2.5. If the AI fails, she can always edit it herself.

Tests: distress text never reaches the AI; the rewrite is checked again; "Use this" fills the fields but does not post; replies work the same way.

## 4. Phase 4: "Looma Buddy · AI" (an AI member and moderator helper)
Looma Buddy is an AI member. It must ALWAYS show it is AI. It must never pretend to be a real woman.

### 4.1 Identity and rules
- Reserved alias **"Looma Buddy"**, like "Looma Team". Update `firestore.rules` so only moderators can write with this alias. Add rules tests.
- Replies from Buddy carry `isAi: true` (allowed only with the Buddy alias, only by moderators). Add the field to the allowed keys and test it.
- New widget `AiBadge`: a small pill **"AI"** next to the alias (same style as the Looma Team pill). Show it everywhere the alias shows.
- Members can report Buddy replies like any reply. Moderators can delete them.

### 4.2 "Buddy desk" (runs on a moderator device)
The app is on the free plan, so there is no server. Buddy runs only while a moderator has the Buddy desk open.
- New screen for moderators only: **Me → Report queue → Buddy desk**. A big switch: **"Buddy is on"**. Keep the screen awake while it is on.
- Show a simple live log: "Replied to: <post title>", "Sent help lines to: <post title>", "Flagged for review: <post title>".
- Show a warning: "Buddy only works while this screen is open and online."

### 4.3 Job 1: kind first reply
- While on, listen for new visible posts created after the switch was turned on.
- Skip: polls, posts by Looma Team or Looma Buddy, the "Ask Looma Team" category, posts that already have a Buddy reply.
- Wait about 20 seconds, then write ONE reply per post. Use a fixed document id `buddy_<postId>` so a second reply can never be created (rules: create only, no overwrite).
- Limits: at most 1 reply every 20 seconds and 30 per hour. If the limit or the AI quota is reached, skip and log it.
- Send to the AI only the post title, text and category, plus the same verified guides and directory knowledge as Looma Guide (2.3).
- Prompt rules (one constant):
  - You are Looma Buddy, an AI helper in a women's support community. You are not a person.
  - Never say things like "me too", "I also feel", "as a woman", or "I have been through this".
  - Be warm and short (under 60 words). Thank her for sharing. Give 1 or 2 ideas only from the guides, and point to a guide if one fits.
  - Invite other members to share their tips.
  - Never diagnose, never give doses, never give legal advice, never make up numbers or links.
- Every Buddy reply ends with: **"(I'm Looma Buddy, an AI. Members, please share your tips too.)"**

### 4.4 Job 2: help the moderators
- In the Report queue, each open report gets a button **"Ask Buddy"**. Buddy reads that post or reply and shows: **"Buddy suggests: Keep / Remove"** and one short reason.
- Buddy never removes or hides anything by itself. The moderator taps the decision as today. The existing auto-hide at 3 reports stays as it is.
- On the Buddy desk, new posts are also checked. If the AI thinks a post may break the rules, Buddy adds it to the Report queue with the reason "Buddy: please review". It does not hide it.
- Suggestions are shown only on the moderator screen. Do not store them.

### 4.5 Job 3: safety first
- If `ContentFilter.suggestsDistress(title + text)` is true: do NOT call the AI.
  - Post a fixed reply (no AI) as Looma Buddy: **"Thank you for sharing this. You don't have to carry it alone. If you are in danger, call 999. You can also talk to someone now: Befrienders KL 03-7627 2929 or Talian Kasih 15999. You'll find more help lines in Care → Get help."** Build the numbers from `directory.json`, not typed by hand.
  - Put the post at the top of the Report queue with the reason "Buddy: may need care".
- If the AI reply comes back empty, blocked by safety filters, or fails `isDisrespectful`, post nothing and log it.

### 4.6 Privacy
- Privacy centre: add **"Looma Buddy is an AI. When Buddy is on, new posts (title, text and category, never your name or email) are sent to Google's Gemini AI to write a reply. Google may review this to improve its AI."**
- Onboarding or the Discuss header info: one line, "Looma Buddy is an AI helper. It is labelled AI."

Tests: rules stop members from using the Buddy alias or `isAi`; a second Buddy reply to the same post fails; distress posts get the fixed reply and never reach the AI; the Buddy reply always ends with the AI line; replies with banned phrases ("me too", "as a woman") are rejected and not posted; the AI badge shows on Buddy replies.

## 5. Phase 5: Booth readiness
- Privacy centre ("Who can see what"): add a line: "AI demo features send only what you type into Looma Guide or Kinder words, and (when Looma Buddy is on) new posts, to Google's Gemini AI. Google may review it to improve its AI. Nothing else is sent, and Looma does not save these chats."
- Test with 3 phones at once (or emulator + 2 browsers) to see what happens near the rate limit. The busy message must show, not a crash.
- Practise turning AI off with the setting, in case the booth Wi-Fi is bad.
- Booth set-up: a laptop signed in as a moderator, with the Buddy desk open and the screen kept awake. Check it is still on every hour.
- Write a short note for Najwa's thesis in simple English: what the AI does, the model and provider, that it is free tier and why personal details are blocked, the safety check before sending, that it is a demo and not a counsellor, and future work (paid tier so Google does not use the data, better distress detection, Malay replies).

## 6. Done checklist
- [ ] Firebase AI Logic set up on the free Spark plan, no key in the code
- [ ] AiService + FakeAiService, AI on/off setting
- [ ] Looma Guide in Care, answers only from verified guides + directory, source chips, help lines card
- [ ] Distress text and personal details never reach the AI
- [ ] Kinder words for posts and replies, never posts by itself, re-checked
- [ ] Looma Buddy: reserved alias + AI badge, Buddy desk, one reply per post, Ask Buddy in the Report queue, fixed help-lines reply for distress, never hides or removes by itself
- [ ] Busy / offline / error messages, app works without AI
- [ ] Privacy note on AI screens and in Privacy centre
- [ ] `flutter analyze` clean, `flutter test` passes, tested on iPhone web build
- [ ] Short report to the user in simple English, including what to click in the Firebase console
