# Gatto design rules

Read this before writing or changing any screen, widget or notification. If a screen cannot follow a rule here, say so in the PR instead of quietly mixing styles.

## 1. One genre: Character

Gatto is a Character app, like Duolingo, Finch and Tolan. It does not borrow from quiet, data or atmosphere apps.

- **Gatto is the product, not an ornament.** If Gatto can be removed from a screen and the screen works the same, the screen is wrong.
- On every screen Gatto has one of four jobs: **speaker** (asks the question), **partner** (the other side of a conversation), **reactor** (mood follows what the learner did) or **host** (fills an empty, loading, error or win moment).
- Round forms, one bold owned colour, and clear celebration moments.

## 2. Signature: the obsidian stage

Gatto is a 3D render with a transparent background (`app/assets/gatto/gatto.png`). Gatto always appears on the **stage**: an obsidian panel with a soft giallo light, a 36 pt rounded bottom, and the interface laid over or under it. Use `GattoStage` for this.

| Screen | Stage |
|---|---|
| Speak | At least 46%, and all the free space when no scene is listed. Gatto's greeting sits in a bubble over it. |
| Onboarding question | About 40%. The question is the headline under it. |
| Chat | About 36%. The voice dots are centred at its bottom edge. |
| Win | About 45%, and Gatto springs up. |
| Empty, error, locked | Fills the space above the message and buttons. |

Course has no stage: its header is an obsidian band, and Gatto's portrait marks the current stop on the path.

Small Gatto moments (rows, snack bars, state views) use `GattoPortrait`, a circle crop on obsidian, at 36 pt or more. In onboarding Gatto is never smaller than 100 pt.

**The voice is four dots** (`VoiceDots`), in giallo: still when idle, a moving wave when Gatto speaks, breathing together when Gatto listens, fading in turn when Gatto thinks.

**The cast.** Four characters live together in the Rome neighbourhood (`SceneCharacter` in `app/lib/ui/scene_art.dart`, art in `app/assets/characters/`). A unit does not have a character of its own.

| Character | Who |
|---|---|
| Signor Paolo | A warm barista at his morning bar |
| Giulia | A bookshop and gallery owner |
| Enzo | A big-hearted trattoria chef |
| Matteo | A modern designer |

In a neighbourhood scene the character is on the stage; Gatto is the prompter and owns the summary. Everywhere else Gatto is the guide and the one on the stage. The scenes do not have their characters yet: today a scene is a chat with Gatto on the stage. The chat's task card names no character while Gatto is the one speaking.

Only one Gatto pose exists today. Mood is shown with motion (lean, spring, breathing) and the dots. More poses need new renders, which the owner supplies.

## 3. Colour: tokens only

Every colour is a role in `GattoColors` (`app/lib/app/gatto_colors.dart`). Screens read `GattoColors.of(context)`, never a hex value. Dark mode is the same theme built from the dark tokens.

| Role | Light | Dark | Use |
|---|---|---|---|
| `ground` | `#FFFFFF` | `#0A1217` | Page background |
| `surface` | `#F4F5F7` | `#17232B` | Cards, rows, quiet buttons |
| `surfaceMuted` | `#E9ECEF` | `#203039` | Tracks, disabled |
| `text` | `#101C23` | `#F4F6F8` | Text and icons |
| `textMuted` | `#5C6770` | `#9AA7B0` | Secondary text |
| `accent` (Giallo) | `#FFD60A` | same | Gatto's colour: progress, streak, done, highlights |
| `action` (Cobalt) | `#1F4BE0` | `#3D66F5` | The one primary action on a screen |
| `stage` (Obsidian) | `#101C23` | same | Behind Gatto and the cast |
| `success`, `danger` | `#1F8A4C`, `#D7372B` | lighter | Feedback only |

- **Giallo is never a button to move forward. Cobalt is never decoration.** Giallo says "Gatto" or "done"; cobalt says "tap here".
- One cobalt action per screen. A second choice is a quiet (`surface`) button, a third is text.
- All text pairs pass WCAG AA; `test/ui/gatto_ui_test.dart` checks it.
- The app ships in light mode until every older screen reads tokens instead of `AppColors`.

## 4. Type

- **Plus Jakarta Sans** for display: headlines, titles, buttons, numbers. Weight 700 to 800, tight tracking.
- **Inter** for body text and labels.
- Both are bundled in `app/assets/fonts/`. Do not add `google_fonts`. Fraunces stays in the bundle for old screens and is not used in new work.
- Use the theme's text styles (`headlineMedium` for a screen's main line, `titleMedium`, `bodyLarge` at 17 pt, `bodySmall`). Body text is never below 13 pt.

## 5. Shape, space, components

- Spacing in steps of 4 (`GattoSpace`). Page padding is 20.
- Radii (`GattoRadius`): 18 for controls, 24 for cards, 36 for the stage. Circles for icon buttons and step nodes.
- No borders and no drop shadows. Separate things with space and the `surface` colour.
- One icon set: `CupertinoIcons`.
- Tap targets are at least 44 pt.
- Shared pieces live in `app/lib/ui/`: `GattoButton`, `GattoCard`, `GattoBubble`, `GattoStateView`, `GattoStage`, `GattoPortrait`, `VoiceDots`. Themed `FilledButton`, `OutlinedButton` and `TextButton` match them and may be used too.
- The tab bar is `GattoTabBar`: translucent, hairline on top, 49 pt, filled icon and cobalt label for the current tab.

## 6. One job per screen

- Each screen has one main action, in the thumb zone and pinned at the bottom unless its line below says otherwise.
- The tabs are **Course**, **Speak** and **Keep**. Me is not a tab: it opens from the profile button in the Course header.
- **Course** is the unit as a path of lessons, open at the current stop. The stop holds the lesson's steps as one line of nodes (Listen, Notice when the day has it, Say, Keep) and the one cobalt button, which sits inside the stop and is not pinned. Weekly writing, when due, is a quiet button under it. The exams and the next unit end the path.
- **Speak** is Gatto on the stage, one cobalt **Talk with Gatto** button under it that no lesson locks, and below that the scenes "In the neighbourhood", which finished lessons open.
- **Keep** shows how many cards are due, with its one Review button beside the count at the top, and then the words kept.
- Onboarding asks one question per screen.
- If a screen needs a second headline, it is two screens.

## 7. Motion

- Things settle like physical objects: a short spring with a little overshoot (`GattoMotion.spring`, about 420 ms). Buttons give under the thumb and spring back.
- One orchestrated moment per screen at most. On a win, Gatto springs up and the phrases slide in one after another.
- Looping motion (breathing, dots) goes through `GattoMotion.loops`, which tests switch off.
- Haptics: a selection click on every tap that commits something, a light impact when the mic opens.

## 8. Voice

Gatto talks like a friend, in the first person, in words a person would say out loud. One Italian word per line at most. All UI copy is English. Never mention trips or travel.

| Moment | Not this | This |
|---|---|---|
| Error | "An error occurred." | "I lost your progress for a second. Check your connection and try again." |
| Empty | "No cards available." | "Nothing to review yet. Finish today's lesson and I'll save the good ones here." |
| Wrong | "Incorrect." | "Close! Listen once more." |
| Win | "Lesson complete." | "You said it in Italian. Bravo!" |

## 9. The moments apps skip

Empty, loading, error, locked and win states are designed, not left to defaults. Use `GattoStateView` (or a stage with a message under it): Gatto, one plain sentence, one way forward. A bare spinner or a line of grey text is a bug.

## 10. Before you ship a screen

- I can say the screen's one job in a sentence.
- Gatto has a named job from section 1.
- Only tokens, the two fonts, the radius scale and `CupertinoIcons`.
- One cobalt action. Every tap target is 44 pt or more.
- Empty, loading and error states exist and Gatto hosts them.
- The copy sounds right read aloud.
