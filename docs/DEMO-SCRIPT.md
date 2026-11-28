# BugTavern — Demo Script (live on Onyx, day 9)

**Video:** `docs/bugtavern-demo-day9.mp4` — 212 seconds (3:32),
1280×720, H.264, no audio track (see "How this video was made").
**Full log:** `docs/demo-onyx-day9.log` (65/65 assertions green,
first run, no retries).
**Demo script (runnable):** `scripts/demo.sh`.

## Cast (all throwaway Onyx testnet keys — never a user wallet)

| Role | Key | Address |
|---|---|---|
| Sponsor / deployer (victim) | `smoke-test` | `g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m` |
| Hunter / attacker | `bt-hunter-onyx` (created day 9) | `g1xsclvl0cs870wz2ke842h8jqav07t7yx8uaq9a` |
| Arbiter | `bt-arbiter-onyx` (created day 9) | `g12fqnh9rnas905yulatpup9m57cc5tswam8uz8z` |

Funding (sponsor → each 2,000,000 ugnot, 28 Nov 2026):
hunter tx `e4uJ03yRm6HZ5+5JEUXEG0pLF/uOECeM3nyq3A1zU1w=`,
height 1465342; arbiter tx
`d1ax7+r7t6in6PC5Uhqt8DrPZtON58zo+TUtlIqDiVE=`, height 1465343
(fee 50,000 ugnot each — the full `-gas-fee` requested, deviation 27).

Pre-demo balances: sponsor 80,469,000 · hunter 2,000,000 ·
arbiter 2,000,000 ugnot. All four packages `qpkgmeta_json ==
"live"`; `NextBountyID() == 1`, `NextFindingID() == 1`,
`GetTotals() == (0, 0, 0, 0, 0)`, vault `BalanceOf(sponsor) == 0`.

## Live realms (Onyx, chain `onyx-1`)

- Board: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern>
- Bounty #1: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:bounty/1>
- Finding #1: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:finding/1>
- Hunter: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:hunter/g1xsclvl0cs870wz2ke842h8jqav07t7yx8uaq9a>
- Leaderboard: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:leaderboard>
- Ledger: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:ledger>
- Help: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:help>
- Vulnerable vault: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault>
- Fixed vault: <https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vaultfixed>

## Shot list (§9.3) — narration + what is on screen

Narration is English (the jury is the Gno team). The video has **no
voice track** — the narration below is shown as on-screen caption
bars (see "How this video was made"). Timings are the final cut.

### Shot 1 — The problem (0:00–0:22)

> "Gno has no Immunefi. Every new realm needs an audit — but there
> is no bounty platform. BugTavern is the Immunefi for Gno.land:
> sponsors lock GNOT, hunters commit findings as hashes, an arbiter
> decides, and the escrow pays automatically."

On screen: title card, then the live board — 1 open bounty,
4.5 GNOT locked, 5 GNOT paid out, 1 finding accepted.

### Shot 2 — The vulnerability, proven live (0:22–0:52)

> "Meet TavernVault, a demo realm with a real Critical bug.
> Withdraw checks the victim's balance — but sends the coins to the
> caller. Watch: the sponsor deposits five GNOT, the hunter calls
> Withdraw on the victim — and the victim's balance is zero."

On screen: the vulnerable `Withdraw` code, then the terminal —
deposit tx `M1PPYKQFD8rts16OZFjZtKuubswajk0DbLxsi1ohSQA=`
(height 1465351), `BalanceOf(sponsor) = 5,000,000`; drain tx
`WGr64XAzjHSBJ4gYr6ctxjTAPq01Jc+4SjBMdGVxmEg=` (height 1465353),
`BalanceOf(sponsor) = 0`, vault bank 0, hunter bank 2,000,000 →
6,950,000 (+4,950,000 after gas).

### Shot 3 — The bounty + commit (0:52–1:32)

> "The sponsor opens a bounty: nine-point-five GNOT for the
> TavernVault audit, tiers five, three, one and half a GNOT, with an
> appointed arbiter. The hunter commits first — a hash, not the
> finding — so nobody can front-run the disclosure."

On screen: bounty #1 page (pool left 4.5 GNOT after payout — the
page is shown post-demo; the lock is in the ledger), then the
terminal — `CreateBounty` tx
`BrlWmH9TdNM0SkCGLsiApcmR4BK93TVLoIHD3jZ8ozQ=` (height 1465355,
fee 481,700), realm bank 9,500,000; commit input
`1|4|Missing access control on Withdraw|https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault|tavern-vault-salt-2026`
→ sha256 `7a752cbd818a139f131344cd02cdeab7d9c8b339ab3b8f363ddbd60e47837bc1`,
commit tx `Ya8+zsjjDj1Odok3QieGbvCuUAuD6B51yDavWS2m5vs=`
(height 1465357), reveal tx
`LKUBSbNa7yOBMoCxjRbZ0cJVa5ZooxVI3UW4VJ06Vx8=` (height 1465358).

### Shot 4 — Reveal, verdict, payout (1:32–2:12)

> "The hunter reveals the proof. The arbiter confirms it — drains
> the vault — and accepts at Critical. Five GNOT move to the hunter
> in the same transaction. The ledger shows every ugnot."

On screen: finding #1 page (status Disclosed, severity final
Critical, commit hash, verdict reason "Confirmed: drains vault"),
then the terminal — verdict tx
`3VqdH6mjbg6lh8zKvugP9hYkQHVA2jSr8myPWJrFM3Q=` (height 1465360,
fee 340,200, paid by the arbiter), hunter +5,000,000 exactly,
realm 9,500,000 → 4,500,000 exactly; then the ledger page —
payout 5 GNOT at height 1465360 ("verdict accepted"), lock
9.5 GNOT at height 1465355 ("bounty created").

### Shot 5 — Fix + disclosure (2:12–2:52)

> "The sponsor ships the fix — the fixed vault was already live —
> and marks the bounty fixed. The finding is now public disclosure,
> and the hunter's reputation is on the leaderboard: one accepted
> finding, five GNOT earned."

On screen: `MarkFixed` tx
`U7zz3A6I/bl05IiGKWZziASwv2oeet53C8DJMIPWELw=` (height 1465362,
fee 50,300), status Disclosed; board "Recently disclosed" table;
leaderboard — top hunter `g1xscl…aq9a`, 1 accepted, 5 GNOT.

### Shot 6 — Architecture + try it live (2:52–3:32)

> "Under the hood: pure rules, a thin realm, public render. The
> escrow can only move by state machine — there is no admin sweep.
> Try it live on Onyx. Every step in this video ran on the public
> testnet — verify each transaction hash and page yourself."

On screen: architecture diagram (tavernrules → bugtavern → Render;
vault / vaultfixed), then the closing card with the realm URL and
`github.com/lusiana27/bugtavern`.

## Balances after the demo (ugnot, verified live)

| Account | Before | After | Delta |
|---|---|---|---|
| Sponsor `g1ssyj…793m` | 80,469,000 | 65,370,100 | −5,000,000 deposit (drained) −9,500,000 bounty −598,900 fees |
| Hunter `g1xscl…aq9a` | 2,000,000 | 11,572,200 | +4,950,000 drain (net) +5,000,000 payout −377,800 fees |
| Arbiter `g12fqn…uz8z` | 2,000,000 | 1,659,800 | −340,200 verdict fee |
| BugTavern realm `g1mk6r…zadr` | 0 | 4,500,000 | +9,500,000 lock −5,000,000 payout |
| Vault realm `g142t5…34m` | 0 | 0 | +5,000,000 deposit −5,000,000 drained |

`GetTotals()` after: `(1, 1, 4500000, 5000000, 0)` — 1 bounty,
1 finding, locked 4,500,000, paidOut 5,000,000, refunded 0.
Finding #1 status: `7` = Disclosed.

Demo transaction fees (all are the full `-gas-fee` requested,
deviation 27): sponsor 66,900 + 481,700 + 50,300 = 598,900;
hunter 50,000 (drain) + 311,600 (commit) + 66,200 (reveal) =
427,800 — the hunter's −377,800 above is net of the drain fee
already counted in the +4,950,000; arbiter 340,200. Total demo
fees 1,366,900 ugnot (1.3669 GNOT) + 100,000 funding fees.

## How this video was made (honest production notes)

- **No voice-over.** No text-to-speech was reachable from this VM:
  `edge-tts` (Microsoft) fails with an SSL error through the VM
  egress proxy, and installing `espeak-ng` via apt needed an
  approval that timed out (not retried). The narration script above
  is shown as on-screen English caption bars instead. A re-record
  with a human voice-over is the day-10 polish item.
- **No browser recording.** Playwright in this VM cannot navigate
  to external sites (verified: live navigation to the gnoweb board
  fails), and the saved gnoweb HTML renders only an unstyled app
  shell offline (the content is rendered client-side). So the page
  slides are **re-typesets of the live rendered content**: the
  markdown for each page was fetched with `gnokey query vm/qrender`
  from Onyx at demo time (`video/raw/md-*.txt`) and converted to
  styled HTML with the same text, numbers and links. Every number
  on screen (4.5 locked, 5 paid, heights, hashes) is the live
  value; only the page chrome/styling is ours. The raw qrender
  files and the page HTML are kept in `~/workspace/gnome-tavern/video/`.
- **Terminal slides are verbatim** from the demo log
  (`docs/demo-onyx-day9.log`): real `gnokey` output, real tx
  hashes, real heights, real balances.
- **The vault code slide is verbatim** from
  `gno.land/r/.../vault/vault.gno` (the `Withdraw` function).
- Built with: Playwright 1.65.1 headless shell (local screenshots),
  PIL slide rendering, ffmpeg 8.1.2 (13 stills, 0.5 s fades,
  H.264 1280×720 @30 fps). Working files:
  `~/workspace/gnome-tavern/video/` (`build_slides.py`,
  `shot.mjs`, `slides-manifest.json`, `raw/`, `shots/`,
  `bugtavern-demo-day9.mp4`).
