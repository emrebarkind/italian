# Gatto design rules

Read this before writing or changing any screen, widget or notification. If a screen cannot follow a rule here, say so in the PR instead of quietly averaging styles.

Status: 2026-12-23. Sections 1 and 2 are observations from real iOS screens on Mobbin. Sections 3 to 7 follow the owner's Gatto logo. The rest are working decisions.

## 1. Genre: Character

Winning apps pick one genre and commit. Gatto is a **Character** app (like Duolingo, Finch, Tolan). It is not Quiet (Flighty), Atmosphere (Calm), Data (Strava) or Loud (Partiful), and it must not borrow from them.

Character means: a character with feelings, round forms, bold colours the brand owns, and big celebration moments.

**The delete test.** Gatto is the product, not a decoration. If you can remove Gatto from a screen and the screen still works the same, the screen is wrong. On every screen, write down which job Gatto has:

| Job | Meaning | Example |
|---|---|---|
| Speaker | The question or instruction is Gatto's line | Onboarding questions |
| Partner | Gatto is the other side of the conversation | Voice chat, roleplay coach |
| Reactor | Gatto's mood changes with what the learner just did | Right or wrong answer, streak |
| Host | Gatto fills a moment that has no content | Empty, loading, error, win |

## 2. What the references do (Mobbin, iOS)

| App | What we saw | Screens |
|---|---|---|
| Duolingo | White canvas. One owned green. Duo is the hero of every win and streak screen, at about a third of the screen height. Chunky buttons with a darker bottom edge. Rounded bold sans, uppercase button labels. Copy jokes with the learner ("How much caffeine have you had?"). Wins show three small stat tiles, then one CTA. | [win](https://mobbin.com/screens/fe966528-929c-475b-b917-9b342e3868a5), [win 2](https://mobbin.com/screens/e40fbb2d-6f69-4bb6-b27f-8cc5968c95c0), [streak](https://mobbin.com/screens/e319cd42-df5e-4862-ad4a-9cffdc5234d2), [path](https://mobbin.com/screens/a13f2a69-17ab-48d1-b6bd-9b64b5cd426e) |
| Finch | The top third of home is the pet's room, a full-colour scene. Tasks sit under it in cream cards with large radii. Pastel teal, green and sand backgrounds, never plain white on home. Rounded sans. Buttons have a bottom edge. | [home](https://mobbin.com/screens/e7f40efd-01a8-4f03-828e-31db0c35dbc2), [home 2](https://mobbin.com/screens/274b0501-513a-4505-90cd-5cf273669fe9), [profile](https://mobbin.com/screens/ef6def48-4a50-4003-84c7-df80f8e8f0a3) |
| Tolan | The character is the whole screen, standing in a 3D world. Chrome is three or four bare icons. Text sits in speech bubbles over the scene. One white pill CTA. | [home](https://mobbin.com/screens/ffe464e5-482f-45a2-aa76-a231b802c4cd), [prompts](https://mobbin.com/screens/fef8f596-cf97-475f-bb17-d3ca5fb435f7), [chat](https://mobbin.com/screens/f1474ff0-3e47-4d6b-b9b6-b945415c183e) |
| Speak | One owned electric blue on white. Roleplay is a full-screen scene with a 3D avatar, the line in a bubble on top and one big round mic button. Setup screens are plain rounded fields. The blob mascot is small and mostly a helper. | [roleplay](https://mobbin.com/screens/bd1e2ff5-6a71-4579-b3c2-bd86055ef9f5), [brief](https://mobbin.com/screens/7064abeb-f698-4760-8cc6-19e486f74298) |

Flighty is not in Mobbin's library, so there is nothing observed for it. It is a Quiet app, so it would only have served as a contrast.

**What they all do the same**

- One owned colour each: green (Duolingo), blue (Speak), teal and green pastels (Finch), pink character on sky blue (Tolan).
- Rounded geometric sans everywhere. No serif anywhere.
- White or cool pastel backgrounds.
- The character is large on the moments that matter (win, streak, home) and the UI gets out of its way.
- Tactile buttons: thick, rounded, with a pressed state you can feel.

## 3. The gap Gatto owns

The owner's logo (`docs/gatto-logo.png`) sets the look: a **glossy, 3D, yellow blob of a cat** sitting inside a heavy near-black geometric wordmark on white. Nobody in the reference set owns warm yellow, and nobody's character is a glazed, toy-like object. That is Gatto's lane: one shiny yellow cat, near-black type, white space, nothing else competing.

Do not drift toward green (Duolingo), electric blue (Speak), zinc grey (generic shadcn) or cream-and-serif editorial.

## 4. Colour

Sampled from the logo. In code: `AppColors` in `app/lib/app/region_palette.dart` and `gattoColorScheme` in `onboarding_kit.dart`.

| Token | Hex | Use |
|---|---|---|
| `gattoYellow` | `#FBD341` | The owned colour. Gatto, primary buttons, progress fill, stage backgrounds |
| `gattoYellowDeep` | `#E0A92B` | Gatto's shaded side, bottom edge of yellow buttons |
| `gattoYellowSoft` | `#FFF3BF` | Gatto's speech bubble, selected rows, hint panels |
| `gattoInk` | `#1E1A16` | All text and icons, Gatto's eyes. Never pure black |
| muted ink | `#7B756C` | Secondary text |
| white | `#FFFFFF` | Default background for working screens |
| muted | `#F6F4EF` | Quiet panels, other people's speech bubbles |
| border | `#E6E1D7` | Borders, dividers, progress track |
| `gattoNose` | `#DE6B4A` | Gatto's nose. Also wrong answers, errors, the last 10 seconds of a timer |
| basil | `#2F7D4F` | Correct, only as feedback |

Rules:

- **Stage screens** (welcome, win, streak, review ask, empty states) use full-bleed `gattoYellow` with ink text. Gatto stands in a white circle so the fur does not vanish, and the main button is ink with white text.
- **Working screens** (questions, lessons, lists) are white. Yellow appears on the primary button, progress and Gatto's bubble.
- Text on yellow is always ink. Never white on yellow.
- The nose red and basil are feedback only, never decoration.
- No gradients in the UI (only on Gatto's body), no glass, no drop shadows.

## 5. Type

One family: **Inter**, heavy for anything that should feel like the wordmark. Fraunces stays bundled for older screens but is not used in new work.

| Role | Size / weight |
|---|---|
| Hero (win, streak) | 30 / 800, tracking -0.5 |
| Gatto's question | 25 / 800 (21 or 18 for long lines) |
| Row title, button | 17 / 700 |
| Body | 16 / 500 |
| Caption, label | 13 / 600 |

Sentence case everywhere. No all-caps.

## 6. Shape and space

- Spacing scale: 4, 8, 12, 16, 24, 32, 48. Screen side padding is 24.
- Radii: 18 for buttons and option rows, 24 for bubbles and panels, full circle for the mic and Gatto's spotlight. Everything is round, like Gatto.
- **Buttons are chunky** (`OnboardingButton`): about 58 pt tall, radius 18, with a 4 pt bottom edge in the deeper tone. On press the edge collapses and the button moves down. Kinds: primary (yellow, ink text), secondary (white, stone edge), dark (ink, for yellow stages), ghost (text only).
- Option rows (`ChoiceCard`): white with a 2 pt border. Selected: soft yellow fill and an ink border.
- One icon set per screen area. Onboarding uses Lucide (from `shadcn_ui`), 18 to 20 pt, ink. Never emoji as icons.
- One primary action per screen, pinned at the bottom.
- `shadcn_ui` is plumbing only (inputs, cards, rows, checkboxes) under the Gatto colour scheme. Its stock zinc look is not Gatto.

## 7. Gatto

- The reference is the owner's logo: a glossy pear-shaped body, two soft pointed ears, tall oval black eyes with a small highlight, a tiny red nose, a tail curled along the ground. **No whiskers, no outline.** The mouth appears only when Gatto talks or smiles.
- Until real 3D or Rive art exists, `GattoFacePainter` draws this in code with a face per mood: idle, listening (head tilt, bigger eyes), talking (open mouth), happy (smiling eyes), thinking (glance up). Add `sad` and `sleepy` before building screens that need them.
- Real art should be rendered from the owner's 3D model, one image per mood, into `assets/gatto/states/`. Generating or commissioning it costs money, so ask the owner first.
- Sizes: about 100 on working screens, above the bubble that holds what Gatto says. At least 180 on stage screens.
- Gatto reacts within 150 ms of every answer. Never a dead face.
- Gatto speaks in a soft yellow bubble with a tail (`GattoSays`). Other speakers get muted grey bubbles; the learner gets ink bubbles.
- In roleplay Gatto is the coach: the hint is Gatto whispering the line, and Gatto listens while the learner holds the mic.

## 8. Motion and haptics

- Springs, not linear eases. Things arrive with a small overshoot (scale 0.96 to 1.0) and settle in about 350 ms.
- Step changes slide 16 pt and fade, 280 ms. Ignore taps until the transition settles.
- Selection: `HapticFeedback.selectionClick()`. Correct answer: light impact. Win: medium impact with Gatto's jump.
- Wins get one celebration (Gatto jumps, a short burst of yellow and white confetti), then stillness. No looping animation behind text.

## 9. Voice

Gatto talks like a friend who lives in Rome. First person, short, warm, one Italian word at most per line, and a joke is allowed.

| Moment | Not this | This |
|---|---|---|
| Error | "An error occurred. Please try again." | "I lost the signal for a second. Try again?" |
| Empty cards | "No cards available." | "Nothing to review yet. Finish today's lesson and I'll save the good ones here." |
| Wrong answer | "Incorrect." | "Close! Listen once more." |
| Win | "Lesson complete." | "You just ordered a coffee in Italian. Bravo!" |
| Reminder | "Time for your daily lesson." | "Five minutes before dinner? I saved you a seat at the bar." |

All UI copy is English.

## 10. Build order: widget, notification, app

The screens that bring the learner back come first.

1. **Lock screen and Home Screen widget**: Gatto's face in today's mood, the streak number, and one line (today's phrase or the trip countdown). One tap opens today's lesson.
2. **Live Activity / Dynamic Island**: only while a lesson or roleplay timer is running.
3. **Notifications**: written as Gatto, following section 9. One per day at the chosen time. Never guilt, never streak threats.
4. **In-app screens**, in this order: win and streak, Today, roleplay and chat, onboarding, the rest.

Widgets and Live Activities need native iOS work outside Flutter. Plan that with the owner before starting.

## 11. Every screen, before you ship it

- One job on this screen, and I can say it in one sentence.
- Gatto has a named job from section 1, and the delete test fails.
- Only tokens from sections 4 to 6. No new colour, font, radius or icon set.
- On yellow, Gatto has a white spotlight and the main button is ink.
- Empty, loading, error and success states exist and Gatto hosts them.
- Copy passes section 9 when read aloud.
- Motion follows section 8, and there is a haptic on every tap that commits something.
