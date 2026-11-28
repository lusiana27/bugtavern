# BugTavern — DoraHacks Submission Checklist (Gnome Tavern Hackathon)

**Status: READY TO SUBMIT** (day 10, 29 Nov 2026). The DoraHacks
submission itself is done by the project owner (Pejuang) — this file
is the complete hand-over package: everything a submitter (or a
judge) needs, with every live link verified on 29 Nov 2026.

## 1. Project

**BugTavern — the Immunefi for Gno.land.**

Gno.land has no bug-bounty platform. BugTavern is a security-only
bounty escrow for Gno realms: sponsors lock GNOT per severity tier,
hunters report vulnerabilities as a **hash commitment first, content
later** (anti-front-running), then reveal the PoC; an arbiter
appointed by the sponsor decides Accept (escrow pays automatically),
Duplicate (linked to the original finding) or Reject (public reason).
If the arbiter stays silent, the right to decide falls to the sponsor,
then to an automatic hunter claim. After the fix, findings appear on
a public disclosure page, and hunter/arbiter track records are public
on the leaderboard. The money logic is a pure-rules package
(`tavernrules`, frozen API, 67 tests incl. a 3-seed × 1000-step
invariant fuzz) plus a thin realm that only holds coins and executes
payouts — no admin sweep function exists anywhere.

**Repository:** https://github.com/lusiana27/bugtavern
⚠️ PLACEHOLDER — the repo is created by the submitter at submission
time; do NOT treat this URL as already live. This checklist, the
README, and all code live in the local repo until then.

**Video demo:** `docs/bugtavern-demo-day9.mp4` in the repo
(212 s, 1280×720, H.264, 2.4 MB). See §5 for the honest production
notes (no voice-over; narration as caption bars + script in
`docs/DEMO-SCRIPT.md`).

## 2. Live deployment (Onyx testnet, chain-id `onyx-1`)

Deployer (throwaway testnet key, NOT a user wallet):
`g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m`

| Package | Path | Deploy tx |
|---|---|---|
| Pure rules | `gno.land/p/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/tavernrules` | `8UPnpSlhcuHFOF65PB118hSfHQfcao41OOHgUCULiz0=` (h1463536) |
| Realm | `gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern` | `MBSynSy8O0QFpGatcWXrd8vtz/JvIaouOoAM5DKak5s=` (h1465282) |
| Demo vulnerable realm | `gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault` | `h78alYHuPN/pl8Wj82piwuvPWzNAl7NcZfRxFeisYVE=` (h1464491) |
| Fixed vault | `gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vaultfixed` | `0/CS34lHxntGgHcNMkJSkf2KciPspJvDhQkVNteKVyE=` (h1464505) |

All four packages are `live` (`qpkgmeta_json` status `live`).

### Pages (all verified HTTP 200 on 29 Nov 2026 ~10:15 WIB)

Base: `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern`

| Page | URL |
|---|---|
| Board | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern` |
| Bounty #1 (demo, Disclosed finding) | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:bounty/1` |
| Bounty #2 (open for judges) | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:bounty/2` |
| Finding #1 (Critical, paid 5 GNOT) | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:finding/1` |
| Hunter profile (demo hunter) | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:hunter/g1xsclvl0cs870wz2ke842h8jqav07t7yx8uaq9a` |
| Leaderboard | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:leaderboard` |
| Ledger (money trail) | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:ledger` |
| Help | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern:help` |
| Rules package | `https://onyx.testnets.gno.land/p/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/tavernrules` |
| Vulnerable vault | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault` |
| Fixed vault | `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vaultfixed` |

URL verification (29 Nov 2026, `curl -o /dev/null -w '%{http_code}'`):
all 11 URLs above returned **HTTP 200**.

### Live state snapshot (29 Nov 2026 ~10:13 WIB, height ~1465785)

- Bounty #1 "TavernVault audit": Open, pool left 4.5 GNOT, finding #1
  Disclosed (Critical, paid 5 GNOT). Deadline height 1489955 (~24 h
  after creation) — it will expire by design; it is the demo record.
- Bounty #2 "TavernVault audit — open for judges": Open, pool
  9.5 GNOT, deadline height 2205785 (~30 days). **This is the bounty
  judges should try** — see §4.
- `GetTotals()` = (2 bounties, 1 finding, locked 14,000,000 ugnot,
  paid out 5,000,000, refunded 0). Realm bank balance 14,000,000
  ugnot == locked. Sponsor 55,189,600; hunter 11,572,200;
  arbiter 1,659,800 ugnot.
- Full bounty #2 record: `docs/bounty2-day10.log`.

## 3. Key demo transactions (day 9, Onyx — the video's evidence)

| Step | Tx hash | Height |
|---|---|---|
| Sponsor deposits 5 GNOT to vault | `M1PPYKQFD8rts16OZFjZtKuubswajk0DbLxsi1ohSQA=` | 1465351 |
| PoC: hunter drains the vault (`Withdraw`) | `WGr64XAzjHSBJ4gYr6ctxjTAPq01Jc+4SjBMdGVxmEg=` | 1465353 |
| Sponsor creates bounty #1 (+ 9.5 GNOT) | `BrlWmH9TdNM0SkCGLsiApcmR4BK93TVLoIHD3jZ8ozQ=` | 1465355 |
| Hunter commits finding #1 (hash `7a752cbd…37bc1`) | `Ya8+zsjjDj1Odok3QieGbvCuUAuD6B51yDavWS2m5vs=` | 1465357 |
| Hunter reveals finding #1 | `LKUBSbNa7yOBMoCxjRbZ0cJVa5ZooxVI3UW4VJ06Vx8=` | 1465358 |
| Arbiter accepts at Critical → **5 GNOT paid** | `3VqdH6mjbg6lh8zKvugP9hYkQHVA2jSr8myPWJrFM3Q=` | 1465360 |
| Sponsor marks fixed → finding Disclosed | `U7zz3A6I/bl05IiGKWZziASwv2oeet53C8DJMIPWELw=` | 1465362 |
| Bounty #2 created (day 10, for judges) | `F1M7bqVeDa7iVpnaaQXa9qPgylAkUWUQrUOilgCry7A=` | 1465785 |

Full per-step log with balances: `docs/demo-onyx-day9.log`
(65/65 assertions, first run, no retries). Narration script:
`docs/DEMO-SCRIPT.md`. Threat model: `docs/THREAT-MODEL.md`.

## 4. Judge try-it guide (5 steps, on bounty #2 — live, ~30 days)

No CLI is required: every step below can be done from the bounty
page's **"What can happen next"** links, which open prefilled
transaction forms in gnoweb. The `gnokey` commands are the
equivalent for CLI users (replace `<your-key>` with an Onyx testnet
key; fund it from the Onyx faucet first).

**Step 1 — Compute a commit hash (off-chain, keeps the finding secret).**
Pick a salt (≥ 16 random characters) and hash
`bountyID|severity|title|pocURL|salt` (severity: 1 Low, 2 Medium,
3 High, 4 Critical):

```sh
echo -n "2|4|Missing access control on Withdraw|https://example.com/poc|<salt>" | sha256sum
```

**Step 2 — Commit the finding** (bounty #2, hash only — the content
stays hidden; attribution locks to your address at this height):

```sh
gnokey maketx call --pkgpath gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern \
  --func CommitFinding --args "2" --args "<sha256hex>" --args "4" \
  --gas-fee 50000ugnot --gas-wanted 20000000 <your-key>
```

**Step 3 — Reveal the finding** (within 24,600 blocks ≈ 24 h of the
commit; the realm recomputes the hash on-chain and rejects a mismatch):

```sh
gnokey maketx call --pkgpath gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern \
  --func RevealFinding --args "<finding-id>" --args "Missing access control on Withdraw" \
  --args "https://example.com/poc" --args "<salt>" \
  --gas-fee 50000ugnot --gas-wanted 20000000 <your-key>
```

**Step 4 — Verdict.** The arbiter of bounty #2 is the demo arbiter
key (`bt-arbiter-onyx`, a throwaway testnet key whose passphrase is
not shared), so judges verdict on **their own bounty**: create one
(`CreateBounty`, tiers 5/3/1/0.5 GNOT, arbiter = your own address,
+ 9.5 GNOT), have a second address commit + reveal a finding on it,
then decide it as arbiter — Accept pays the final tier immediately,
Duplicate needs the original finding's id, Reject needs a reason:

```sh
gnokey maketx call --pkgpath gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern \
  --func Verdict --args "<finding-id>" --args "1" --args "4" --args "confirmed" --args "0" \
  --gas-fee 50000ugnot --gas-wanted 20000000 <your-key>
```

(One rule you will hit on purpose: an arbiter cannot Accept their
*own* finding — self-payment is barred by design. Duplicate/Reject
on your own finding work fine.)

**Step 5 — See the payout and the trail.** Check the hunter's
balance before/after the verdict, then open the **Ledger** page
(lock / payout / refund entries, newest first) and the
**Leaderboard** (accepted findings + earned GNOT). The completed
day-9 payout is already there to inspect: finding #1, 5 GNOT paid
in tx `3VqdH6mjbg6lh8zKvugP9hYkQHVA2jSr8myPWJrFM3Q=`, ledger
`[payout 5,000,000, lock 9,500,000]`.

Timeouts (for the curious, not needed for a quick try): arbiter
review 72,000 blocks (~3 days) → sponsor decides → hunter claims.
Dispute once within 36,000 blocks of a rejection. Full windows and
limits are on the **Help** page.

## 5. Video notes (honest)

`docs/bugtavern-demo-day9.mp4` — 212 s, 1280×720, H.264, 2.4 MB,
all 6 shots of the design §9.3 covered. **There is no voice-over**
(no text-to-speech was reachable from the build VM) and **no screen
recording** (no external browser navigation from the VM). What the
video is: 13 stills — live page content re-typeset from `qrender`
output (values, numbers and hashes verbatim), verbatim terminal
slides from the demo log, the verbatim vault code, an architecture
diagram, and a closing card — with English caption bars carrying the
narration. It is NOT claimed to be a screen recording. The full
narration script is `docs/DEMO-SCRIPT.md`. Re-recording with a human
voice-over is a day-10+ polish item, not a blocker for submission.

## 6. KYC

The prize winner is **Pejuang (Lusiana)** — KYC with KTP, 22 Dec
2026 (per the hackathon schedule). No action needed at submission
time beyond the DoraHacks account itself.

## 7. What is NOT in this package (known limits, stated honestly)

- Arbiter–sponsor collusion cannot be prevented on-chain (public
  verdicts + track records are the defence).
- Finding contents become public at reveal — commit-reveal protects
  attribution and ordering, not eternal secrecy.
- Severity judgement is human; the code only enforces the money.
- Each severity tier pays at most once per bounty (first valid
  finding wins) — v1 design choice, documented in the README.
- The realm cannot be upgraded in place; a fix means a new realm
  path (migration plan in the README).
- Day-10 re-review found two minor Render-only issues (uint64 id
  overflow wrapping to another bounty; hunter pagination total capped
  at 50 findings) — both fixed in the repo source with tests
  (README deviations 32–33). The live Onyx realm was deployed on
  day 8 and still runs the pre-fix Render; neither issue touches
  money, and neither is visible in the demo (1 finding). A redeploy
  would need a new realm path and is not done for this submission.
- The sponsor passphrase was scrubbed from the working tree on
  day 10; it still exists in git history (committed days 4–7). The
  key is throwaway testnet-only (no real funds). History rewrite
  before the first GitHub push is the submitter's call.
- Timeouts, dispute, duplicate marking and the double-payout refusal
  are verified by filetests + unit tests (97 tests green), not by
  Onyx transactions — the day-9 live demo covers the happy path
  end to end. Stated in `docs/THREAT-MODEL.md`, not hidden.

## 8. Submission steps (for the owner — NOT done by the builder)

1. Create the public GitHub repo `lusiana27/bugtavern` (MIT) and push
   this tree (decide on the git-history passphrase note in §7 first).
2. Upload `docs/bugtavern-demo-day9.mp4` as the demo video.
3. Submit on DoraHacks (Gnome Tavern Hackathon) with this repo URL,
   the video, and the live realm links in §2. Deadline:
   **18 Dec 2026 08:00 WIB**.
4. KYC (KTP) on 22 Dec if placed.
