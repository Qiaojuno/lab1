# fam — family games in iMessage

A daily game lands in the family's fam group chat. Everyone plays inside the bubble on their own time, results unlock once you've played, and the family streak lives in the bubble. No server: the latest bubble is the save file.

## Run it
1. Open `fam.xcodeproj` (Xcode 16+). For **both** targets (`fam`, `famMessages`) → Signing & Capabilities → pick your Team.
2. **App Group:** both targets use `group.com.qiaojuno.fam` (see `Entitlements/`). With automatic signing Xcode registers it; this needs a paid Apple Developer team. If you change bundle IDs, keep the extension's as `<app ID>.MessagesExtension`.
3. **Simulator:** run the `famMessages` scheme → choose Messages. The simulator chat can test playing inside the bubble; the host send sheet needs a real iPhone.
4. **Real phones:** install the `fam` scheme on each phone (or TestFlight). Host: open the app → name → *Start our family's fam* → pick family → **Send**. Everyone else: tap the bubble in the new chat.

## How it fits together
| Folder | What |
|---|---|
| `Shared/GameKit` | Game contract: `GameSession`, `RoundState`, timer, design tokens (`HF`), shared UI (reactions, likes, waiting footer) |
| `Shared/Games/*` | Firewords, Deep Cuts, Sketchy, Fireside — each self-contained |
| `Shared/Core` | Bubble codec (compressed, size-capped, validated), family state + streak modes + like-rate ledger, game picker, encrypted App Group store, bubble card |
| `famMessages` | Chat panel: open bubble → merge → play → send; resend if your answer got lost; batched reactions |
| `fam` | Companion app: onboarding, host's 2-tap send (reminder → send sheet), game toggles, games per day, reminder times, streak style |

## Daily flow
- **Host:** reminder → tap → send sheet with the family + today's game → Send. Evening fallback if nothing went out.
- **Everyone:** iMessage alert → tap the bubble → play. Your result updates the same bubble.
- **Anyone** can start today's game from the chat (+ → fam) if the host hasn't.

## Known limits (no server)
- Answers are hidden by the UI, not encrypted; history lives on each phone.
- Everyone who plays needs the app; one non-iMessage member disables game bubbles in that chat.
- Keep the fam chat **unnamed** so the host's daily send lands in it.
- `fam.app` in bubble URLs is a placeholder domain.
- Not compiled yet — expect a first-build fix pass.

## Status (handoff milestone 3 done by code review, not yet built)
- Firewords: in-progress guesses saved per round on this phone and restored on reopen (no fresh board while the clock runs).
- Sketchy: if someone else already drew this round, you always get GUESS and your unsent drawing is discarded.
- Fireside: quiet "Skip this one" under Share, before time runs out.
- TurnTimer: `clear()` / `clear(key:)` after each submitted turn; `prune()` on launch drops start times older than 14 days.
