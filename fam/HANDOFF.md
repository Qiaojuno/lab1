# fam — handoff for Claude Code

## Kickoff prompt (paste into Claude Code from this folder)
> Read HANDOFF.md fully, then README.md. Your job: get `fam.xcodeproj` building and running, fix the known bugs listed under "Known bugs", and keep everything simple — no new features, no server. Work milestone by milestone, build with `xcodebuild` after every change, and stop to ask me before changing the architecture, the bubble format, or any game's rules.

---

## 1. What fam is
A GamePigeon-style **iMessage app for families** (adult kids + parents). The team's research says the core problem isn't age or careers — parents and kids are **free at different times**, and contact stays surface-level. fam drops one short timed game a day into a dedicated family group chat; everyone plays **inside the bubble on their own time**, and results unlock once you've played.

Product rules (from the research — don't break them):
- Light and funny beats deep. No guilt: "who's waiting" is **counts, never names**.
- Under someone's result: **reactions only** (heart / laugh / "Tell me more"), no reply box.
- Reactions/votes are batched behind one "Send reactions" tap — never ping the family per tap.
- Each player's clock **only runs during their own turn**; no deadlines between turns.

## 2. Hard constraints
- **No server.** The iMessage bubble is the save file: each bubble carries the round + family state; every phone merges and caches.
- iOS **can't auto-send** game bubbles. Delivery = host's 2-tap flow (reminder → send sheet → Send). Don't try to automate this.
- iOS 17 min, Swift 5 mode, SwiftUI, no third-party packages.
- Xcode 16 **synchronized folders**: anything under `Shared/` compiles into both targets; `.json` there is bundled automatically. Don't hand-edit file lists in the pbxproj.
- Paid dev team; App Group `group.com.qiaojuno.fam` on both targets (`Entitlements/`).
- The code has **never been compiled** — it was written without Xcode. Expect a fix pass.

## 3. Delivery flow (the agreed MVP)
| Who | Setup | Daily |
|---|---|---|
| Host | App → name → "Start our fam" → pick family (CNContactPicker, no permission) → **Send** (MFMessageCompose with recipients + MSMessage) creates the chat → reminder times | Reminder → tap → send sheet pre-filled → **Send** (2 taps). 8:30 PM fallback if unsent |
| Family | Added to chat → tap bubble → install → name → play | iMessage alert → tap bubble → play (1 tap) |
| Anyone | — | Chat → + → fam → "Start today's game" if nothing posted |

Keep the fam chat **unnamed** (named groups can split threads when the host sends to the recipient list).

## 4. Code map
```
fam.xcodeproj           targets: fam (app), famMessages (iMessage extension)
Shared/GameKit/         game contract — GameSession, RoundState/PlayerEntry, TurnTimer(+Bar),
                        HF design tokens, StableSeed/SeededGenerator/SecretHash, AnswerNormalizer,
                        shared UI (GameHeader, HFPrimaryButtonStyle, HFPill, HFCard, ReactionBar,
                        LikePrompt, WaitingFooter)
Shared/Games/<Game>/    Firewords, DeepCuts, Sketchy, Fireside — self-contained, type-prefixed
Shared/Core/            BubbleCodec (JSON→zlib→base64url, 24 KB cap, validated decode),
                        FamilyState (toggles, games/day, streak modes, like ratings) + FamilyLedger,
                        GamePicker (seeded, like-weighted, recency penalty) + RoundFactory,
                        FamStore (App Group JSON file, file protection, merge logic),
                        GameCatalog + GameScreen (routes gameID → view), BubbleBuilder (+ card image),
                        DayKey, StreakBadge
famMessages/            MessagesViewController (plumbing), ExtensionModel (rules), ExtensionRootView,
                        ThreadResolver (conversation fingerprint → threadID, archived MSSession per round)
fam/                    FamApp (+ AppDelegate for notification taps), AppModel, Onboarding, HomeView,
                        HostReminders, UIKitPresenters (contact picker + message composer)
```

### Game contract (every game follows it)
- `enum <Game>Game { static let info: GameInfo }` and `struct <Game>View: View { let session: GameSession }`.
- Play phase when `!session.hasPlayed`, reveal phase after. Submit via `session.submit(entry, score:, elapsed:)` (Sketchy drawer: `submitAsHost`).
- Per-round randomness only from `SeededGenerator(seed: session.round.seed)` — never `hashValue`.
- Entries are compact Codable; data from other phones is untrusted.

### Rules that matter
- **Merge:** union of entries/reactions; my own entry and reactions always come from this phone; first host wins (`FamStore.mergeRounds`).
- **Resend:** if this phone has my answer but the latest bubble lost it → banner with one-tap Resend.
- **Round IDs** are `threadID.day.slot`, so two phones starting the same slot converge.
- **Streak** is folded from finished rounds when the next round is created; `displayStreak()` applies missed days. Modes: strict (default), grace, weekly, runningTotal.
- **Security (OWASP MASTG):** bubbles are untrusted (bounded inflate, version check, clamping); local data in an encrypted file, not UserDefaults (only timer start times live in UserDefaults); never log names/answers; notifications never contain answers.
- **Design (swiftui-design-skill):** dark-first, black bg, #141414 cards, one tint per game, ember accent, serif display copy, SF Symbols only (no emoji in UI), 8pt grid, ≥44pt targets.

## 5. Milestones
1. **Build.** `xcodebuild -project fam.xcodeproj -scheme famMessages -destination 'platform=iOS Simulator,name=<available iPhone>' build`, then the `fam` scheme. Fix compile errors with the smallest change; don't restyle or restructure. Likely trouble spots (flagged by the authors):
   - `HFCard { … }` / `StepLayout { … }` rely on `@ViewBuilder` stored property → memberwise init closure. If it fails, add explicit `init(padding:@ViewBuilder content:)`.
   - Main-actor isolation: `GameCatalog` is `@MainActor`; views creating `TurnTimer` in `init`; `nonisolated` delegate methods in `UIKitPresenters`/`AppDelegate`.
   - Firewords: `withAnimation(_:) { } completion: { }`, `rotation3DEffect(..., perspective:)`, `GeometryEffect` shake, `.accessibilityValue(state?.spoken ?? "")`.
   - Sketchy: `.equatable()` on `SketchyStrokeLayer`, `.accessibilityAddTraits(.allowsDirectInteraction)` (delete if it errors), `NSData.compressed/decompressed(using: .zlib)`, `TimelineView` builder `let`.
   - Deep Cuts: `DeepCutsEntry.init(from:)` in an extension calling memberwise init; `@Bindable`/`@FocusState` with explicit init; `Animation.snappy`.
   - Fireside: `TextField(…, prompt:, axis: .vertical)` with `.lineLimit(3...6)`; `Color.gradient`.
   - Compression: `compression_encode_buffer/decode_buffer` closures in `BubbleCodec`.
2. **Simulator check.** Run `famMessages` → Messages; in the two-sided sim chat play all four games end to end (start from + → fam). Confirm bubbles update in place (same MSSession) and reveal unlocks after playing.
3. **Known bugs** (fix minimally):
   - **Firewords resume exploit:** reopening mid-game resets the board while the clock keeps running (fresh guesses). Persist in-progress guesses per `roundID` locally (like Deep Cuts/Sketchy do) and restore on open.
   - **Sketchy drawer race:** two people opening at once can both draw. On open, if the merged round already has `hostID` ≠ me and I'm mid-draw, discard my draft and switch me to GUESS.
   - **Fireside:** add a quiet "Skip this one" before time runs out (some prompts can be painful).
   - **TurnTimer:** add `clear(key:)` so `hf.turn.*` keys don't accumulate; prune keys for rounds older than 14 days.
4. **Device test (2+ iPhones).** Host onboarding → chat created → reminder → send sheet → Send; family plays in bubble; reactions batch; resend banner when two people play simultaneously; streak increments next day; toggles/games-per-day propagate via the next bubble. Check the encoded bubble stays under 24 KB with a heavy Sketchy drawing + 6 players.

## 6. Out of scope (don't build)
Server/Firebase, room codes, Shortcut auto-send, App Clip, Android/SMS, photo games, Stories archive, leaderboards. Placeholder domain `fam.app` in bubble URLs is intentional.
