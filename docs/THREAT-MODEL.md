# BugTavern — Threat Model

**Scope:** the BugTavern escrow protocol as deployed on Onyx testnet
(`gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern`,
pure rules `gno.land/p/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/tavernrules`).
Written from an auditor's point of view: for each threat, the attack,
the mitigation in the design/code, and how it is tested. Design doc §7,
expanded into a repo document on day 9 (28 Nov 2026).

**Invariants that must always hold** (design §4.2, asserted by
`Bounty.CheckInvariant` / `Finding.CheckInvariant` after every move,
and by `TestMixedRunInvariant` — 3 seeds × 1000 pseudo-random moves):

1. `poolLeft + paidOut + refunded == poolTotal` per bounty.
2. `totalLocked(realm) == Σ poolLeft` over all Open bounties.
3. `realm balance >= totalLocked` (it may be MORE — stray coins are
   untracked and lost; never less).
4. One finding pays at most once (a non-zero `Payout` is returned
   only together with a move to a final state).
5. `poolLeft >= 0` always; a payout only when `poolLeft >= tier price`.
6. No Open bounty with `deadline < createdAt`; no finding with
   `revealDeadline <= committedAt`.

## Threats

### T1 — Escrow theft (admin sweep)

**Attack:** an admin, or anyone, calls a function that sweeps funds
out of the realm.

**Mitigation:** there is **no sweep / admin-withdraw function at all**.
The only way money leaves the realm is a state-machine transition
(Accept / ClaimPayout / refund on Close / Cancel). No role, including
the deployer, can move funds outside those transitions.

**Test:** `TestNoAdminDrain` (enumeration of all public functions —
only the listed transitions send coins) + the §4.2 invariant after
every transition.

### T2 — Double payout

**Attack:** `Verdict(Accept)` called twice, or reentrancy, paying the
same finding (or the same tier) twice.

**Mitigation:** a non-zero payout is returned only together with a
move to a final state, and final states reject all moves (CEI: the
status changes **before** `SendCoins`). There is no cross-realm call
on the money path. The tier-once rule (§5.6) is enforced by state,
not by a caller-supplied list: `Bounty` carries a `paidTiers`
bitmask, and `RecordPayout(to, sev, amount)` — the single choke
point where hunter money moves — panics on an already-paid tier
(day-3 fix, deviation 13).

**Test:** `TestNoDoublePayout` (second Accept panics); `TestMixedRunInvariant`
fuzz; **live on Onyx day 9:** a second Accept was refused in the
local flow and the payout was exactly 5,000,000 once (realm
9,500,000 → 4,500,000, hunter +5,000,000 exactly).

### T3 — Front-running the disclosure

**Attack:** an attacker sees a reveal in the mempool and claims the
same finding first.

**Mitigation:** commit-reveal. Attribution locks at commit (hunter
address + height); a reveal without a matching commit panics; the
commit binds `(bounty, severity, title, pocURL, salt)` via
`sha256_hex(...)`. A commit hash already carried by any non-expired
finding on the same bounty is rejected (deviation 11/14 — including
after Accept/Reject, when the salt is public).

**Honest limit:** the *contents* become public at reveal — what
commit-reveal protects is **attribution and ordering**, not eternal
secrecy (see "Not guaranteed" below).

**Test:** reveal with a wrong salt panics; a second commit of the
same hash is rejected; `MakeCommitment` is byte-identical to system
`sha256sum` (day-1 gate). **Live day 9:** commit hash
`7a752cbd…37bc1` (height 1465357) → reveal (height 1465358) verified
on-chain by recomputation.

### T4 — Corrupt arbiter (accept junk, split with the hunter)

**Attack:** arbiter + hunter collude; the arbiter accepts a worthless
finding and they split the payout.

**Mitigation:** the sponsor chooses the arbiter (a trusted auditor is
recommended); every verdict + reason is **public** in Render;
`ArbiterStats` (accept rate, verdicts, timeouts) are public; the
sponsor is the backup judge. **Residual risk (cannot be prevented
on-chain): arbiter–sponsor collusion** — documented, not hidden.

**Test:** a verdict by a non-arbiter panics; `ArbiterStats` update
correctly. **Live day 9:** verdict by arbiter
`g12fqnh9rnas905yulatpup9m57cc5tswam8uz8z`, reason
"Confirmed: drains vault", visible on the finding page and ledger.

### T5 — Arbiter / sponsor goes silent (griefing by inaction)

**Attack:** the arbiter never decides; the hunter is never paid.

**Mitigation:** layered timeouts (design §6.3, all in block height):
reveal 24,600 (~24h), review 72,000 (~3d), sponsor 72,000,
dispute 36,000 (~36h), fix 345,600 (~14d). Arbiter → sponsor →
hunter `ClaimPayout`. Disputed findings get the same ladder mirrored
from `disputedAt` (day-3 fix, deviation 17 — the design gave no
window for a dispute re-verdict, which would have locked the pool
forever).

**Test:** filetest `z_4` advances height past each window with
`SetHeight` and asserts the right to decide moves; `z_5` covers
Close after deadline. (Live `gnodev` testing of the timeouts is
impractical — blocks only advance per transaction — so these paths
are verified by filetest + rules unit tests, not by a live run.)

### T6 — Corrupt sponsor (reject good work via a puppet arbiter)

**Attack:** the arbiter is the sponsor's crony and rejects everything.

**Mitigation:** the hunter can dispute once (36,000 blocks); the
arbiter's public track record lets future sponsors see the pattern;
the timeout claim is the backstop. **Residual risk:** same as
QuestMaster — the final defence is public reputation.

### T7 — Duplicate farming

**Attack:** one bug reported by many accounts / many times.

**Mitigation:** first-valid-wins by `committedAt` (same-block ties
broken by lower finding id, deviation 15); the arbiter marks
`Duplicate` with a reference to the original finding; duplicate
counts are public on the hunter profile.

**Test:** two commits of the same bug → the second is Duplicate
(filetest `z_2`).

### T8 — Storage-deposit griefing

**Attack:** giant strings / dust bounties bloat realm storage (100
ugnot/byte, paid by the caller).

**Mitigation:** hard limits (design §3.4): title ≤ 100, scope ≤
1,000, PoC URL ≤ 300 (`https://` only), reason ≤ 300, minimum bounty
1 GNOT, minimum tier 0.1 GNOT; the deposit is paid by the caller,
never by the realm.

**Test:** title of 101 characters panics; PoC URL of 301 / `http://`
panics.

### T9 — Render injection

**Attack:** a title / URL containing live Markdown (heading, link,
table break, script) hijacks a rendered page.

**Mitigation:** every caller-supplied string passes through one
central place (`escape.gno`): `escInline` (`sanitize.InlineText`),
`escCell` (`sanitize.TableCell`), `escBlock` (`sanitize.Block`),
`escURL` (`sanitize.URL`, scheme allowlist), `escAddr`
(`sanitize.BechString`). The bounty scope uses `escCell`, not
`escBlock`, because `Block` preserves inline links by design
(deviation 23). Render never panics: bad paths / ids / addresses
render "not found" (deferred `recover()` backstop).

**Test:** `TestEveryCallerSuppliedStringIsEscaped` pushes a hostile
payload (`#`, `[x](y)`, `|`, newline, `---`, `<script>`) through
every helper AND every Render page — no live heading, link, table
break or script survives. Golden Render filetest `z_8`.

### T10 — Reentrancy

**Attack:** a called realm calls back into BugTavern mid-payout.

**Mitigation:** no cross-realm call on the money path; CEI (state
final before `SendCoins`); native `SendCoins` does not execute
receiver code (community claim — **not verified officially**, so the
design does not rely on it: CEI is enforced regardless).

**Test:** payout-after-state-mutation order verified via events.

### T11 — Integer overflow / rounding

**Attack:** `amount * bps`, `poolLeft += topup` wrapping silently
(Gno integers wrap).

**Mitigation:** manual checked math (`CheckedAdd` / `CheckedSub` —
check `a > MaxInt64 - b` before `+`); one side computed by
multiplication, the other by subtraction (`refund = total - payout`,
zero dust); all amounts `int64` ugnot, no floats.

**Test:** boundary values (MaxInt64, 0, minimum tier) in the rules
tests; `TopUp` at exactly MaxInt64.

### T12 — Wrong denom / stray coins

**Attack:** sending another denom, or sending coins straight to the
realm address.

**Mitigation:** only `ugnot` is accepted; the amount must match
**exactly** (`==`, not `>=` — overpayment is not refunded);
`requireNoCoins` on every non-payment function; stray coins are
documented as lost; the ledger shows tracked vs balance.

**Test:** `-send` with another denom panics; sending to a
non-payable function panics (filetest `z_7`).

### T13 — Identity spoofing

**Attack:** calling a function with a forged `address` parameter.

**Mitigation:** identity comes only from `cur.Previous().Address()`
after the user-call guard — never from a transaction parameter.
`OriginCaller` (tx.origin) is **not** used for money authorization
(phishing risk).

**Test:** fake callers via `testing.SetRealm(NewUserRealm(...))` per
role.

### T14 — Coins stuck in the wrong function

**Attack:** a user sends coins to a non-payable function by mistake.

**Mitigation:** `requireNoCoins` on every function except
`CreateBounty` / `TopUpBounty`.

### T15 — Realm cannot be upgraded

**Attack / risk:** a critical bug is found after deploy.

**Mitigation:** get it right before deploy (heavy tests, §10) +
a written migration plan: bounties go to a new path, old bounties
finish on the old path. Never deploy before `gno test` +
local-flow are green.

## What the live demo (day 9, Onyx) proved

End-to-end happy path §6.4 on the public testnet, three throwaway
keys, real balances asserted at every step (see `docs/DEMO-SCRIPT.md`
and `docs/demo-onyx-day9.log`):

| Step | Evidence |
|---|---|
| Real Critical vulnerability | `vault.Withdraw` drains any victim (hunter +4,950,000 net, victim 0) — tx `WGr64XAzjHSBJ4gYr6ctxjTAPq01Jc+4SjBMdGVxmEg=`, height 1465353 |
| Escrow locks exactly | realm bank 9,500,000 == poolTotal; `GetTotals` locked 9,500,000 |
| Commit-reveal binds | hash `7a752cbd…37bc1` committed (h1465357), revealed (h1465358), recomputed on-chain |
| Payout exact + once | hunter +5,000,000 exactly, realm −5,000,000 exactly, status Accepted, ledger entries `[payout 5,000,000, lock 9,500,000]` |
| Disclosure public | `MarkFixed` → status Disclosed; board + leaderboard show the finding + 5 GNOT |

What the demo did **not** prove live (verified by filetest / unit
test instead, stated honestly): the timeout ladder (T5), dispute
flow (T6), duplicate marking (T7) and the double-payout refusal
(T2, negative) — all covered by `z_2`/`z_3`/`z_4`/`z_6` filetests
and the 67 rules tests, not by an Onyx transaction.

## What is NOT guaranteed

- **Arbiter–sponsor collusion** cannot be prevented on-chain (public
  verdicts + track records are the defence).
- **Finding contents become public at reveal** — commit-reveal
  protects **attribution and ordering**, not eternal secrecy.
- **Severity judgement is human**; the code only enforces the money.
- **GNOT price fluctuates**; tiers are fixed in ugnot.
- **Stray coins sent directly to the realm address are lost**
  (untracked by design — only `totalLocked` is truth).
