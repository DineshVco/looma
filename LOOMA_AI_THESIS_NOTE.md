# Looma: the AI demo features (note for the thesis)

In FYP1, Looma had no AI. For FYP2 we added three small **AI demo** features. They are a demonstration, not a counselling service.

## What the AI does

1. **Looma Guide** (in Care). A member asks a short question, such as "How do I use Quick exit?". Looma Guide answers **only** from Looma's own content: the guides the team has checked, the help line directory, and a short description of how the app works. Under each answer it shows its sources (a guide or a help line) and the line "AI can make mistakes. This is general information, not medical or legal advice."
2. **Kinder words** (when writing a post or reply). If a post contains words Looma does not allow, the member can ask the AI to suggest a kinder way to say the same thing. The AI only suggests. The member must tap "Use this", can still edit the text, and must press Post herself. The normal word check runs again before anything is posted.
3. **Looma Buddy** (a helper for moderators). Buddy is an AI member that is always labelled "AI". While a moderator has the Buddy desk open, Buddy gives new posts a short, kind first reply and invites other members to share their tips. In the same request it checks whether the post may break the rules. If so, it adds the post to the moderators' report queue instead of replying. Buddy never hides or removes anything. A moderator always decides. Moderators can also tap "Ask Buddy" on a report to get a suggestion (keep or remove) with a short reason.

## Model and provider

- Model: Google **Gemini** (`gemini-3.5-flash-lite`), a small, fast model.
- Provider: **Firebase AI Logic** with the **Gemini Developer API**, on the **free tier**. The Firebase project stays on the free Spark plan, with no billing account.
- There is no API key in the app or in GitHub. Firebase keeps the key on Google's side. Firebase App Check and a per-user rate limit protect it from misuse.

## Privacy: why personal details are blocked

On the free tier, Google may use what is sent to improve its products, and people at Google may read it. So Looma:

- sends **only** what the member types into Looma Guide or Kinder words, and (for Buddy) a new post's title, text and category;
- **never** sends the member's name, email, birthday, user ID, journal, mood log, safety plan or chat profile;
- blocks any message that looks like a phone number, an email address or an IC number, with "Please remove personal details before sending.";
- **never saves** AI conversations, in the database or on the phone. They disappear when the screen closes;
- shows this note on every AI screen: "AI demo. Please don't share personal details. Google may review what you type to improve its AI." The Privacy centre says the same.

## Safety check before anything is sent

Before any text goes to the AI, the app checks it on the phone:

1. **Distress first.** If the text sounds like the person may be in danger (for example "I want to die"), the AI is **not** used. The app shows the help lines and a "Call 999" button straight away. For posts, Buddy writes a fixed reply with the help line numbers, taken from Looma's checked directory (not written by the AI). The post goes to the top of the moderators' queue as "Buddy: may need care".
2. **Personal details** are blocked (see above).
3. **Abusive words** are blocked.

Buddy's replies are also checked **after** the AI writes them. A reply is not posted if it:

- is empty or unkind;
- contains a link or a phone number that is not in the directory;
- pretends to be a person ("me too", "as a woman", "I have been through this").

Every Buddy reply ends with "(I'm Looma Buddy, an AI. Members, please share your tips too.)".

## A demo, not a counsellor

The AI is told never to diagnose, never to give medicine doses, never to give legal advice, and never to make up phone numbers, names or links. If the answer is not in Looma's content, it must say it does not know and point to the guides, Ask Looma Team or the help lines. Every AI feature can be switched off in Me → Settings ("AI demo features"). The rest of the app works without it.

## Limits

- The free plan allows **500 AI requests a day** and **15 a minute**, shared by everyone using Looma (the limit is for the whole project, not per phone). These numbers are shown in Google AI Studio → Rate limit. The daily count resets at midnight Pacific time, which is 4 pm Malaysia time (3 pm from March to early November, while the US uses summer time).
- A low per-user rate limit is set in Firebase, so one visitor cannot use up the quota.
- Buddy uses **one** AI request per post, and at most 1 reply every 20 seconds and 30 an hour.
- The Buddy desk shows how many AI requests this device has made today (for example "12 of 500") and the note "Free plan: 500 AI requests a day and 15 a minute, shared by everyone. Resets at 4 pm Malaysia time."
- If the limit is reached, the app says "… is busy right now. Please try again in a minute." and keeps working.

## Future work

- A paid tier, so Google does not use the data to improve its products.
- Better distress detection, beyond a list of words, in English, Malay and Manglish.
- Replies in Malay when the member writes in Malay.
- Running Buddy on a server, so it works without a moderator's screen being open.
