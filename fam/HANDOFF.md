# fam: handoff (updated 2026-11-30)

## Kickoff prompt (paste into a Claude Code session on a Mac with Xcode 16+)
> Clone `https://github.com/qiaojuno/lab1.git`, branch `claude/kind-einstein-ke7aka`, into `~/Desktop/lab1`. Read `fam/HANDOFF.md` fully, then `fam/README.md`. The code has **never been compiled**. Your first job is milestone 1: get both schemes building with `xcodebuild`, fixing compile errors with the smallest change. Then milestone 2, the Simulator check. Ask me before changing the architecture, the bubble format or any game's rules.

```bash
git clone -b claude/kind-einstein-ke7aka https://github.com/qiaojuno/lab1.git ~/Desktop/lab1
```

Everything lives in `fam/`. A playable web prototype of the planned game lineup is at `fam/prototype/games.html`; open it in a browser.

---

## 1. What fam is
A GamePigeon-style **iMessage app for families** (adult kids + parents). Parents and kids are free at different times, so everyone plays a short game **inside the bubble on their own time**, and results unlock once you've played.

Product rules (don't break them):
- Light and funny beats deep. No guilt: "who's waiting" is **counts, never names**.
- Under someone's result, **reactions only** (heart / laugh / "Tell me more"); no reply box.
- Reactions and votes are batched behind one "Send reactions" tap, so the family isn't pinged per tap.
- Each player's clock **only runs during their own turn**.

## 2. Hard constraints
- **No server.** The iMessage bubble is the save file; each bubble carries the round + family state, and every phone merges and caches.
- iOS **can't auto-send** bubbles. Delivery is the host's flow: reminder → pick a game → send sheet → Send.
- iOS 17 minimum, Swift 5 mode, SwiftUI, no third-party packages.
- Xcode 16 **synchronized folders**: anything under `Shared/` compiles into both targets and `.json` there is bundled automatically. Don't hand-edit file lists in the pbxproj.
- App Group `group.com.qiaojuno.fam` on both targets (`Entitlements/`). It needs a paid team: set the Team on **both** targets before building.
- Bubble payload cap is **24 KB** (`BubbleCodec.maxEncodedBytes`).

## 3. Status
### Done (pushed, not compiled)
- **Code review** of every file for compile problems; nothing certain found. The one fix made: email-address bridging in `UIKitPresenters.swift`.
- **Known bugs from the first handoff, fixed:**
  - Firewords resume: guesses are saved per round (`FirewordsProgressStore`) and the board is restored on reopen.
  - Sketchy drawer race: if anyone else is the artist, you get GUESS and your unsent drawing is discarded (`SketchyDrawPhase.discardDraft`).
  - Fireside: a quiet "Skip this one" link.
  - TurnTimer: `clear()` / `clear(key:)` after each submitted turn, and `prune()` on launch drops start times older than 14 days.
- **Renames (display names only):** Firewords → **Wordle**, Deep Cuts → **Krillion**. Code names and `GameID` raw values are unchanged so bubbles already sent still decode. Both names belong to other companies (Wordle is a NYT trademark), so they're fine for testing but a likely App Store rejection.
- **Game menu (GamePigeon-style):**
  - The iMessage drawer (+ → fam) is a 3-column grid of looping game previews, plus **Random game** and "waiting for you" rows.
  - The companion app has the same menu: the host's Home screen has **Pick a game** and **Random** buttons, and a reminder tap opens the menu.
  - Previews are drawn live (`Shared/Core/GamePreview.swift`); the grid is shared (`Shared/Core/GameMenu.swift`).
- **Round IDs:** random rounds are `thread.day.slot`; menu-picked rounds are `thread.day.<gameID>.slot`. `FamStore.mergeRounds` refuses to merge rounds whose `gameID` differs.
- **Web prototype** (`fam/prototype/games.html`): all 13 planned games plus the family board, the new art style, and a "See it in Messages" phone mock-up with the drawer.

### Not done
- Never compiled or run. There's no Xcode in the cloud session that wrote this.
- The Swift app has **4 games** (Wordle/Firewords, Krillion/Deep Cuts, Sketchy, Fireside). The other 9 games and the family board exist only in the prototype.
- The Swift UI still uses the old dark `HF` style, not the prototype's bright cartoon style.

## 4. Decisions the owner has made
- **The new game lineup**, grouped as in the prototype:
  - **Glimpse:** Cursed Cam, Guess Me
  - **Roast:** Same Brain (Herd Mentality-style), Most Likely, Odd One Out (Imposter), No Cap (slang; kids' day and parents' day)
  - **Skill:** Lucky Five (Yahtzee-style), Seven Tiles (Scrabble letters), Wordle, Krillion, Then vs Now, Sketchy, Emoji Flicks
  - **Scoring layer:** the family board. Each daily win earns a die roll on a 36-square snakes-and-ladders board that resets monthly.
- **Dropped on purpose:** "this or that", "rate your day", deep daily questions (Fireside is still in code but not in the lineup), physical games, 2-player games, and turn-based games where one slow player holds everyone up.
- **Art style:** the prototype's. Charcoal background, one saturated colour per game, thick near-black outlines, Lilita One titles with an outline in a darker shade of the card colour, and chunky buttons with a hard bottom shadow. All art is original; don't copy GamePigeon or other apps' assets.
- **Choosing the game:** a menu instead of always random, with a Random button kept. The reminder flow is now 3 taps (reminder → pick → Send).

## 5. Open questions (ask the owner)
1. **Cursed Cam vs the 24 KB bubble:** four photos won't fit. Use tiny thumbnails (about 6 KB each), or send photos as normal iMessage photos with only the votes in the bubble?
2. **Then vs Now** uses "$2.32 Big Mac in the US, 1995" (The Economist's Big Mac index), recalled from memory. Verify it, and source every trivia fact.
3. **Sketchy, two drawers:** if two people finish a drawing before seeing each other's, each phone may show the other as the artist (incoming bubble wins). Proposed fix: earliest `finishedAt` wins. Needs the owner's OK, because it changes the "first host wins" merge rule.
4. **Reminder:** keep 3 taps, or go back to 2 (random game) with the menu only inside the app?
5. **Port order** for the 9 new games, and whether to restyle the Swift UI to the prototype look first.

## 6. Milestones
1. **Build.** Set the Team on both targets, then build each scheme. Fix errors with the smallest change; don't restyle or restructure.
   ```bash
   xcodebuild -project fam.xcodeproj -scheme famMessages -destination 'platform=iOS Simulator,name=iPhone 16' build
   ```
   ```bash
   xcodebuild -project fam.xcodeproj -scheme fam -destination 'platform=iOS Simulator,name=iPhone 16' build
   ```
   If xcodebuild can't find the schemes, open the project in Xcode once so it creates them. Spots most likely to complain:
   - Main-actor isolation: `GameCatalog`, `FamStore`, `TurnTimer` and `GameSession` are `@MainActor`; views create `TurnTimer` in `init`; `nonisolated` delegate methods in `UIKitPresenters` and `AppDelegate`.
   - `HFCard { … }` and `StepLayout { … }` rely on a `@ViewBuilder` stored property feeding the memberwise init. If that fails, add an explicit `init(padding:@ViewBuilder content:)`.
   - `GamePreview` Canvas calls: `trimmedPath`, `currentPoint`, `.linearGradient`.
   - Firewords: `withAnimation { } completion: { }`, `rotation3DEffect(…, perspective:)`, the `GeometryEffect` shake.
   - Sketchy: `.equatable()` on `SketchyStrokeLayer`; `NSData.compressed(using: .zlib)`.
   - Deep Cuts: `DeepCutsEntry.init(from:)` in an extension calling the memberwise init.
   - `BubbleCodec`: the `compression_encode_buffer` / `compression_decode_buffer` closures.
2. **Simulator check.** Run `famMessages` → Messages. In the two-sided Simulator chat:
   - Open + → fam: the menu grid animates.
   - Pick each game and play it end to end.
   - Bubbles update in place (same MSSession), reveal unlocks after playing, and "Send reactions" batches.
   - Random game works, and "waiting for you" rows appear.
3. **Port the new games** from `fam/prototype/games.html` (one JS function per game: `cursed`, `guessMe`, `sameBrain`, `likely`, `odd`, `nocap`, `dice`, `tiles`, `thenNow`, `emoji`; plus `board` for the family board). Follow the game contract below. Each game needs:
   - a `GameID` case
   - two lines in `GameCatalog` (info + screen)
   - a preview in `GamePreviewArt`
   - its own `Shared/Games/<Game>/` folder
4. **Family board.** Store positions in `FamilyState` (they ride in every bubble); a win means you top the day's round. Keep it small so it fits the 24 KB cap.
5. **Device test (2+ iPhones):**
   - Host onboarding → chat created → reminder → menu → Send.
   - Resend banner when two people play at once.
   - Streak increments the next day.
   - Toggles propagate.
   - The bubble stays under 24 KB with a heavy Sketchy drawing and 6 players.

## 7. Code map
```
fam.xcodeproj           targets: fam (app), famMessages (iMessage extension)
Shared/GameKit/         game contract: GameSession, RoundState/PlayerEntry, TurnTimer(+Bar), HF tokens,
                        StableSeed/SeededGenerator/SecretHash, AnswerNormalizer, shared UI
                        (GameHeader, HFPrimaryButtonStyle, HFPill, HFCard, ReactionBar, LikePrompt, WaitingFooter)
Shared/Games/<Game>/    Firewords (shown as Wordle), DeepCuts (shown as Krillion), Sketchy, Fireside
Shared/Core/            BubbleCodec, FamilyState + FamilyLedger, GamePicker + RoundFactory, FamStore (merge),
                        GameCatalog + GameScreen, BubbleBuilder, DayKey, StreakBadge,
                        GamePreview (looping tile art), GameMenu (GameMenuGrid/GameMenuTile)
famMessages/            MessagesViewController (plumbing), ExtensionModel (rules: play/playRandom/resume),
                        ExtensionRootView (menu, notices, compact card), ThreadResolver
fam/                    FamApp (+ AppDelegate, menu sheet), AppModel (pickGame/sendNextGame), OnboardingView,
                        HomeView (+ GameMenuSheet), HostReminders, UIKitPresenters
prototype/games.html    web prototype of all 13 games, the family board and the Messages drawer
```

### Game contract (every game follows it)
- `enum <Game>Game { static let info: GameInfo }` and `struct <Game>View: View { let session: GameSession }`.
- Play phase while `!session.hasPlayed`, reveal phase after. Submit with `session.submit(entry, score:, elapsed:)`; a spotlight host (Sketchy's drawer) uses `submitAsHost`.
- Per-round randomness only from `SeededGenerator(seed: session.round.seed)`, never `hashValue`.
- Entries are compact Codable; data from other phones is untrusted (lenient decode, clamp).
- Clear your `TurnTimer` key after submitting.

### Rules that matter
- **Merge:** union of entries and reactions; my own entry and reactions always come from this phone; the incoming host wins; rounds with a different `gameID` never merge.
- **Resend:** if this phone has my answer but the latest bubble lost it, show a banner with one-tap Resend.
- **Streak** is folded from finished rounds when the next round is created. Modes: strict (default), grace, weekly, runningTotal.
- **Security (OWASP MASTG):**
  - Bubbles are untrusted: bounded inflate, version check, clamping.
  - Local data goes in the App Group JSON file with file protection.
  - UserDefaults holds only timer start times and per-round in-progress state.
  - Never log names or answers, and notifications never contain answers.

## 8. Out of scope (don't build)
Server/Firebase, room codes, Shortcut auto-send, App Clip, Android/SMS, Stories archive, global leaderboards (the family board is in scope). The placeholder domain `fam.app` in bubble URLs is intentional.
