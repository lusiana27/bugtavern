# BugTavern — Bug Bounty Security for Gno Realms

**BugTavern is the Immunefi for Gno.land, which today has nothing in
this category.** Sponsors lock GNOT bounties for their realms with
severity tiers. Hunters post findings as a **hash commitment first,
content later** (anti-front-running), then reveal the PoC. An arbiter
appointed by the sponsor decides: accept (escrow pays automatically),
duplicate (not paid, linked to the original finding), or reject (with a
public reason). If the arbiter stays silent, the right to decide falls
to the sponsor, then to an automatic hunter claim. After the fix,
findings appear on a public disclosure page. Hunter reputation and
arbiter track records are public on the leaderboard.

Built for the **Gnome Tavern Hackathon** (DoraHacks, Gno.land).
Submit deadline: **18 Dec 2026 08:00 WIB**.

- Realm: `gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern`
- Pure rules: `gno.land/p/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/tavernrules`
- Demo vulnerable realm: `gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault`

> Status: **day 10 ✅** — final security re-review (T1–T15) done, two
> minor Render-only issues found + fixed with tests (deviations
> 32–33), **bounty #2 live on Onyx for judges** (ID 2, pool 9.5 GNOT,
> deadline ~30 days, tx `F1M7bqVe…`), repo scrubbed of passphrases
> (working tree clean; history note in deviation 34), submit package
> ready: `SUBMIT-CHECKLIST.md` (all 11 Onyx URLs verified HTTP 200).
> 100 tests green. The DoraHacks submission itself is done by the
> owner (Pejuang), not the builder. Video: `docs/bugtavern-demo-day9.mp4`
> (212 s, no voice-over — see `docs/DEMO-SCRIPT.md` for the honest
> production notes). Demo log: `docs/demo-onyx-day9.log`.

## How it works (5 steps)

1. Sponsor: `CreateBounty("TavernVault audit", tiers 5/3/1/0.5 GNOT,
   arbiter=A)` + 9.5 GNOT locked.
2. Hunter: `CommitFinding(1, sha256hex(...), Critical)` — hash only.
3. Hunter: `RevealFinding(1, "Missing access control on Withdraw",
   "https://...", salt)` — hash recomputed and compared on-chain.
4. Arbiter: `Verdict(1, Accept, severity=Critical, "confirmed")` —
   5 GNOT paid to the hunter in the same transaction.
5. Sponsor fixes the realm, calls `MarkFixed(1)` — the finding appears
   on the public disclosure page and the leaderboard updates.

## Day-1 gate decisions (verified with `gno test`, gno v1.8.0)

All gates were probed with small throwaway programs before any escrow
code was written. Evidence lives in
`~/workspace/gnome-tavern/gate/` (`gateprobe`, core APIs) and
`~/workspace/gnome-tavern/gate2/` (`avl` + `sanitize`).

| API | Verdict | Evidence |
|---|---|---|
| `crypto/sha256` `Sum256(data)` | ✅ AVAILABLE | `gno test` passes; known vector `sha256("sha256 this string")` = `1af1dfa8…77aacb`; commitment `MakeCommitment(1, 4, …)` = `ceba4aa5…c2c`, byte-identical to system `sha256sum` |
| `crypto/sha256` `New()` | ❌ NOT AVAILABLE | `undefined: sha256.New (code=gnoTypeCheckError)` — stdlib file `gnovm/stdlibs/crypto/sha256/sha256.gno` exports only `Sum256` |
| `encoding/hex` `EncodeToString` | ✅ AVAILABLE | used by the passing commitment tests |
| **Commit-reveal decision** | **✅ FULL commit-reveal stands** | `Sum256` is a one-shot hash; no streaming `hash.Hash` is needed. No fallback needed. `SubmitFinding`-lite is NOT used. |
| `chain.Coin` / `chain.Coins` (`Denom string`, `Amount int64`) | ✅ AVAILABLE | `NewCoin`, `NewCoins`, `AmountOf("ugnot")` (300 for 100+200, 0 for missing denom), `String()` all pass in `gno test` |
| `banker.NewBanker(BankerTypeRealmSend)` (one arg, as in older docs) | ❌ WRONG SPELLING | `not enough arguments in call to banker.NewBanker / want (banker.BankerType, banker.realm)` |
| `banker.NewBanker(BankerTypeRealmSend, rlm)` + `SendCoins` | ✅ AVAILABLE | compiles; used by `vault.Withdraw` |
| `banker.NewReadonlyBanker().GetCoin(addr, "ugnot")` | ✅ AVAILABLE | returns 0 in `gno test`; use this, never `GetCoins`, for one-denom reads (attacker-controlled denom count makes `GetCoins` gas-unbounded) |
| `runtime.ChainHeight()` | ✅ AVAILABLE | returns 0 in `gno test`; `int64` |
| `runtime.CurrentRealm()` | ❌ NOT AVAILABLE | `undefined: runtime.CurrentRealm (code=gnoTypeCheckError)` |
| `unsafe.CurrentRealm()` (`chain/runtime/unsafe`) | ✅ AVAILABLE | `CurrentRealm().Address()` compiles; prefer `cur.Address()` / `cur.PkgPath()` on the threaded `cur realm` parameter instead — `unsafe.*` is for tx-level identity only |
| `chain.Emit(typ, attrs...)` | ✅ AVAILABLE | `chain.Emit("GateProbe", "k", "v")` runs without panic in `gno test` |
| `avl.Tree` (`gno.land/p/nt/avl/v0`) | ✅ AVAILABLE (on Onyx) | `NewTree` / `Set` / `Has` / `Get` / `Size` pass in `gno test` — **but only after** `gno mod download -remote-overrides gno.land=http://127.0.0.1:26657` (see note below) |
| `sanitize.InlineText` / `Block` (`gno.land/p/nt/markdown/sanitize/v0`) | ✅ AVAILABLE (on Onyx) | `InlineText("# hi | [x](http://evil)")` escapes markdown; same download step required |
| `unsafe.OriginSend().AmountOf("ugnot")` | ✅ AVAILABLE | used by `vault.Deposit`; pair with `cur.Previous().IsUserCall()` (never `IsUser()`) for payment guards |

### Note: `gno test` downloads `gno.land/p/...` imports from a chain

A plain `gno test` of code importing `gno.land/p/nt/avl/v0` tries to
download it from mainnet RPC (`https://rpc.gno.land:443`) and fails in
environments without direct egress (TLS error). The working command,
using the local Onyx RPC proxy (both packages are live on Onyx):

```sh
gno mod download -remote-overrides gno.land=http://127.0.0.1:26657
```

Downloaded packages are cached in `~/.config/gno/pkg/mod/`. The pure
`tavernrules` package itself has only stdlib imports and needs no
download.

### Note: crossing functions cannot be declared in a `p/` package

`gno test` rejects a `p/` function whose FIRST argument is `realm`
(`crossing function (realm first argument) declared in non-realm
package`). A `p/` helper that needs a realm must take it as a
**non-first** argument, and the parameter must NOT be named `cur`
(`only the first realm type argument of a crossing function may have
name 'cur'`). Use `rlm realm` as a later argument; the realm calls it
from its own crossing function. Panics from a crossing call become an
abort at the realm boundary and are **not** catchable by `recover()`
in unit tests — test crossing-function panics via direct (non-`cross`)
calls in the same realm, or via filetests with `// Error:`.

## Layout (verified against the toolchain)

```
bugtavern/
├── README.md
├── LICENSE                 # MIT
├── gnowork.toml             # EMPTY — required: lets `gno test ./...`
│                           # resolve the local p/ <-> r/ dependencies.
│                           # Without it: "gnowork.toml file not found..."
├── gno.land/
│   ├── r/<addr>/bugtavern/        # realm (gnomod.toml here)
│   │   ├── bugtavern.gno         # day-1 skeleton: Render + commitment helper
│   │   └── bugtavern_test.gno
│   ├── p/<addr>/tavernrules/     # pure rules (gnomod.toml here)
│   │   ├── types.gno             # Bounty, Finding, stats, Payout, commitment
│   │   ├── transitions.gno       # day 2: all moves + deadline helpers
│   │   ├── tavernrules_test.gno  # 53 tests, incl. 3-seed x 1000-step invariant fuzz
│   │   └── tavernrules_adversarial_test.gno  # day 3: 14 adversarial tests
│   ├── r/<addr>/vault/           # DEMO VULNERABLE realm (day-1 bonus)
│   │   ├── vault.gno
│   │   └── vault_test.gno
│   └── r/<addr>/vaultfixed/      # fixed vault (separate realm path)
│       └── vault_fixed.gno
├── scripts/                # local-flow.sh, deploy.sh, demo.sh (days 4-7)
└── docs/                   # THREAT-MODEL.md, DEMO-SCRIPT.md (day 9)
```

`gnodev` was verified against this layout on day 1: starting it in
the repo root serves all three packages, and the bugtavern board
renders (HTTP 200, `Version 0.1.0-day1`).

## Running the tests

```sh
export PATH="$HOME/.local/bin:$HOME/.foundry/bin:$HOME/sdk/go/bin:$HOME/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT=$HOME/workspace/gnome-tavern/gno-src   # gnolang/gno v1.8.0 clone
cd bugtavern
gno fmt -w ./... && gno lint ./... && gno test ./...
```

Toolchain: **gno v1.8.0**, Go 1.27.4. `GNOROOT` must point at the
v1.8.0 source tree — the binary-only install has no stdlib, and
`gnodev` fails without it (`failed loading stdlib "errors"`).

Local dev node (serves the repo workspace):

```sh
gnodev local --node-rpc-listener 127.0.0.1:26658 --web-listener 127.0.0.1:8889
# then: http://127.0.0.1:8889/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern
```

Onyx RPC from this VM goes through the curl-transport proxy
(`~/workspace/gnome-tavern/smoke-test/rpc-proxy/proxy.py`,
listening on `127.0.0.1:26657`); `gnokey` does not honour the VM's
egress proxy, so use `-remote http://127.0.0.1:26657` for every remote
command. Faucet balance of the throwaway deployer key
(`g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m`, NOT a user wallet) was
**100 GNOT (100,000,000 ugnot)** on day 1; on day 2 (28 Nov)
**99,590,400 ugnot (99.5904 GNOT)** — re-checked on day 3 (28 Nov),
unchanged; the unexplained 409,600 ugnot gap from day 1 is unchanged,
it did not grow. After the day-4 `tavernrules` deploy: **95,182,400
ugnot (95.1824 GNOT)** — deploy cost 4,408,000 ugnot (see "Day 4"
below). Still far more than enough for the day-8 deploys.

## Pure rules package (`tavernrules`)

- **Types** (all fields private; only move methods mutate):
  `Severity` (Low/Medium/High/Critical), `BountyStatus`
  (Open/Closed/Cancelled), `FindingStatus` (Committed → Revealed →
  Accepted/Duplicate/Rejected → Disputed → Disclosed),
  `Bounty`, `Finding`, `HunterStats`, `ArbiterStats`, `Payout`.
- **Commitment**: `MakeCommitment(bountyID, severity, title, pocURL,
  salt)` = `sha256_hex(bountyID|severity|title|pocURL|salt)`.
  The salt is never stored on-chain.
- **Invariants** (design §4.2, checked by `Bounty.CheckInvariant` /
  `Finding.CheckInvariant` and asserted in tests):
  `poolLeft + paidOut + refunded == poolTotal`; `poolLeft >= 0`;
  payout only when `poolLeft >= amount`; `deadline >= createdAt`;
  `revealDeadline > committedAt`.
- **Money**: checked math only (`CheckedAdd`/`CheckedSub` — Gno
  integers wrap silently). One finding pays at most once: a non-zero
  `Payout` is returned only together with a move to a final state.
- **Moves** (`transitions.gno`, pure — actor address + height in,
  `Payout` out, realm executes the coins on day 5): `TopUp`,
  `CancelBounty` / `CloseBounty` (refund `poolLeft`), `MarkFixedBounty`
  (Accepted → Disclosed), `CommitFinding` / `Reveal` / `ExpireCommit`,
  `ApplyVerdict` / `SponsorVerdict` (Accept / Duplicate / Reject),
  `Dispute`, `ClaimPayout`, `MarkDisclosed` / `AutoDisclose`.
  Every move validates actor + state first (wrong state/actor panics),
  mutates (CEI: final state before the payout is built), then checks
  the §4.2 invariant — a violation panics instead of returning corrupt
  state.
- **Timeouts** (`transitions.gno` deadline helpers, all checked-add):
  reveal 24,600, review 72,000, sponsor 72,000, dispute 36,000, fix
  345,600 blocks. Boundaries are strict where the design says so:
  commit/reveal/verdict/dispute allowed *at* the deadline height,
  `CloseBounty` only *past* the bounty deadline, `ClaimPayout` only
  *past* reviewDeadline + SponsorWindow, `AutoDisclose` only *past*
  verdictAt + FixWindow. The same ladder applies to Disputed
  findings (day 3, deviation 17): arbiter re-verdict allowed *at*
  disputedAt + ReviewWindow, sponsor verdict *past* that and *at*
  disputedAt + ReviewWindow + SponsorWindow, hunter claim only
  *past* that.
- **Tier-once rule** (design §5.6): each severity tier pays at most
  once per bounty, first valid finding wins. Enforced by the
  `paidTiers` bitmask on `Bounty` itself: `RecordPayout` takes the
  severity, panics on an already-paid tier, and sets the flag at the
  single choke point where hunter money moves — so a verdict pays a
  tier twice only if the flag says it is unpaid, no matter what the
  caller passes as `others`. `TierAlreadyPaid(others)` remains as
  defence-in-depth, and `doAccept` / `ClaimPayout` check
  `TierPaid` BEFORE mutating, so a failed move leaves the finding
  untouched. `TopUp` never re-opens a paid tier. (Day 3, deviation
  13: day-2 code enforced tier-once only via the caller-supplied
  `others` slice — a second Low accept with `others=nil` paid twice.)
- **Tests**: 67 in `tavernrules` (18 day-1 + 35 day-2 + 14 day-3
  adversarial), all green: happy path per move, wrong-state/wrong-actor
  panics per illegal transition, boundary values (MaxInt64 deadline
  overflow, 0, minimum tier, title 100 vs 101, PoC URL 300 vs 301,
  `http://`), and `TestMixedRunInvariant` — 3 seeds x 1000
  pseudo-random moves (LCG) with the §4.2 invariant asserted after
  every step, success or panic (seed 9e3779b97f4a7c15: 76 findings,
  389 successful moves, pool left 46,338,269 / paid 4,500,000;
  seed 123456789abcdef0: 73 findings, 391 successes, pool left
  52,499,943 / paid 4,500,000; seed deadbeefcafebabe: 91 findings,
  407 successes, pool left 42,683,626 / paid 9,500,000 ugnot).
  The day-3 adversarial file pins the hardened properties: tier-once
  without `others`, same-hash squat after Accept/Reject/Duplicate,
  same-block duplicate tie-break, arbiter/sponsor self-accept bar,
  the Disputed timeout ladder, cross-path double payout, duplicate
  originals that must be live, reveal mismatch variants, TopUp at
  exactly MaxInt64, negative heights, and `Payout.Due` on a
  zero-amount literal.
- **Limits** (design §3.4): title ≤ 100, scope ≤ 1,000, PoC URL ≤ 300
  (`https://` only), reason ≤ 300, min bounty 1 GNOT, min tier 0.1 GNOT.
- **Windows** (design §6.3, block heights): reveal 24,600 (~24h),
  review 72,000 (~3d), sponsor 72,000, dispute 36,000 (~36h),
  fix 345,600 (~14d).

## Day-4 freeze checklist — final public API of `tavernrules`

Frozen on day 3 (28 Nov 2026). **No further API change is planned
before the day-4 deploy.** If a day-5 glue need forces a change,
it must be recorded here as a new numbered deviation first.

### Types and constants

```go
type Severity uint8    // SevLow=1, SevMedium=2, SevHigh=3, SevCritical=4
type BountyStatus uint8 // BountyOpen=1, BountyClosed=2, BountyCancelled=3
type FindingStatus uint8 // Committed=1, Revealed=2, Accepted=3, Duplicate=4,
    // Rejected=5, Disputed=6, Disclosed=7, Expired=8
type Verdict uint8     // VerdictAccept=1, VerdictDuplicate=2, VerdictReject=3
type PayoutKind uint8  // PayoutNone=0, PayoutPayHunter=1, PayoutRefundSponsor=2
type Bounty struct{}   // all fields private; see TierPaid/PriceFor/getters
type Finding struct{}  // all fields private; see getters incl. DisputedAt()
type HunterStats struct{}
type ArbiterStats struct{}
type Payout struct { Kind PayoutKind; To address; Amount int64 }

const MaxTitleLen = 100; MaxScopeLen = 1000; MaxPocURLLen = 300
const MaxReasonLen = 300; MinSaltLen = 16; CommitHashLen = 64
const MinBountyReward int64 = 1000000; MinTierPrice int64 = 100000
const RevealWindow int64 = 24600; ReviewWindow int64 = 72000
const SponsorWindow int64 = 72000; DisputeWindow int64 = 36000
const FixWindow int64 = 345600
const MaxInt64 int64 = 9223372036854775807
```

### Constructors, validation, commitment

```go
func NewBounty(id uint64, sponsor, arbiter address, title, scope string,
    priceCrit, priceHigh, priceMed, priceLow, createdAt, deadline int64) Bounty
func NewFinding(id, bountyID uint64, hunter address, severity Severity,
    commitHash string, committedAt, revealDeadline int64) Finding
func NewHunterStats(addr address) HunterStats
func NewArbiterStats(addr address) ArbiterStats
func NewPayout(kind PayoutKind, to address, amount int64) Payout
func ValidateNewBounty(sponsor, arbiter address, title, scope string,
    priceCrit, priceHigh, priceMed, priceLow, createdAt, deadline int64) string
func ValidateNewFinding(hunter address, severity Severity, commitHash string,
    committedAt, revealDeadline int64) string
func ValidateReveal(title, pocURL, salt string) string
func ValidateCommitHash(h string) string
func ValidateSalt(salt string) string
func MakeCommitment(bountyID uint64, severity Severity, title, pocURL, salt string) string
func CheckedAdd(a, b int64) (int64, bool)
func CheckedSub(a, b int64) (int64, bool)
```

### Moves (pure: actor + height in, `Payout` out)

```go
func CommitFinding(b *Bounty, others []Finding, id uint64, hunter address,
    severity Severity, commitHash string, height int64) Finding
func CancelBounty(b *Bounty, actor address, height int64, findings []Finding) Payout
func CloseBounty(b *Bounty, actor address, height int64, findings []Finding) Payout
func MarkFixedBounty(b *Bounty, actor address, height int64, findings []*Finding) int
func (f *Finding) Reveal(b *Bounty, actor address, title, pocURL, salt string, height int64)
func (f *Finding) ExpireCommit(height int64)
func (f *Finding) ApplyVerdict(b *Bounty, by address, v Verdict, finalSeverity Severity,
    reason string, duplicateOf uint64, original *Finding, others []Finding, height int64) Payout
func (f *Finding) SponsorVerdict(b *Bounty, by address, v Verdict, finalSeverity Severity,
    reason string, duplicateOf uint64, original *Finding, others []Finding, height int64) Payout
func (f *Finding) Dispute(actor address, reason string, height int64)
func (f *Finding) ClaimPayout(b *Bounty, actor address, others []Finding, height int64) Payout
func (f *Finding) MarkDisclosed(height int64)
func (f *Finding) AutoDisclose(height int64)
func (b *Bounty) TopUp(amount int64)
```

### Deadline helpers, predicates, invariants

```go
func RevealDeadlineAt(committedAt int64) int64
func ReviewDeadlineAt(revealedAt int64) int64
func SponsorDeadlineAt(reviewDeadline int64) int64
func ClaimableAfter(reviewDeadline int64) int64
func DisputeDeadlineAt(verdictAt int64) int64
func DisputeReviewDeadlineAt(disputedAt int64) int64
func DisputeClaimableAfter(disputedAt int64) int64
func DisclosureDeadlineAt(verdictAt int64) int64
func IsInFlight(s FindingStatus) bool
func AnyInFlight(findings []Finding) bool
func AnyDisputable(findings []Finding, height int64) bool
func TierAlreadyPaid(findings []Finding, bountyID uint64, sev Severity) bool
func (b Bounty) CheckInvariant() string
func (f Finding) CheckInvariant() string
```

### Low-level money primitives and getters (realm glue must NOT call the
primitives directly — only via the moves above)

```go
func (b *Bounty) RecordPayout(to address, sev Severity, amount int64) Payout
func (b *Bounty) RecordRefund(to address, amount int64) Payout
func (b *Bounty) RecordDuplicate()
func (b *Bounty) RecordRejected()
func (b *Bounty) Close()
func (b *Bounty) Cancel()
func (b Bounty) TierPaid(sev Severity) bool
func (b Bounty) PriceFor(sev Severity) int64
// + value-copy getters: Bounty ID/Sponsor/Arbiter/Title/Scope/PoolTotal/
//   PoolLeft/PaidOut/Refunded/PriceCrit/PriceHigh/PriceMed/PriceLow/
//   CreatedAt/Deadline/Status/AcceptedCount/DuplicateCount/RejectedCount;
//   Finding ID/BountyID/Hunter/Severity/SeverityFinal/CommitHash/
//   CommittedAt/RevealDeadline/Title/PocURL/RevealedAt/ReviewDeadline/
//   Status/VerdictBy/VerdictAt/VerdictReason/DuplicateOf/PaidAmount/
//   DisclosedAt/DisputedBefore/DisputeReason/DisputedAt;
//   HunterStats + ArbiterStats Record*/getters; Payout.Due() bool;
//   Severity/BountyStatus/FindingStatus/Verdict Valid() + String();
//   FindingStatus.IsFinal() bool
```

### Glue obligations for the day-5 realm (not in this package)

1. Actor identity ALWAYS from `cur.Previous().Address()`, height
   ALWAYS from `runtime.ChainHeight()` — never from a tx parameter.
2. Pass ALL other findings of the bounty as `others` to verdict /
   claim / commit calls (the `paidTiers` flag is authoritative, but
   `others` is the defence-in-depth layer — pass it correctly).
3. Execute a `Payout` ONLY when `Due()` is true, with `SendCoins`,
   after the move has returned (state is already final by then).
4. Bounty/finding ids are unique and sequential per realm — the
   duplicate tie-break and `duplicateOf` rely on id order.
5. Unknown bounty/finding id is the realm's "not found" — the pure
   package has no store and cannot check existence.
6. Persist the WHOLE `Bounty` struct (avl), including `paidTiers` —
   losing the flag re-opens paid tiers.
7. Payment guards are realm-side: `CreateBounty`/`TopUp` check
   `OriginSend == amount` in `ugnot` only; `requireNoCoins` on every
   other mutator. No sweep / admin-withdraw function, ever (T1).
8. `FindingStatus.IsFinal()` is false for Rejected — the realm must
   check the dispute window (`DisputeDeadlineAt`) before treating a
   Rejected finding as final.

**Day-4 deploy verdict: GO.** No blocker remains in `tavernrules`:
all 67 tests green, fuzz 3 seeds × 1000 steps green, API frozen
above.

## Day 4 — deploy `tavernrules` + glue part 1 (28 Nov 2026, 07:56–09:05 WIB)

### Deploy `tavernrules` to Onyx ✅ LIVE

- **TX hash:** `8UPnpSlhcuHFOF65PB118hSfHQfcao41OOHgUCULiz0=`
- **Height:** 1463536, submitted ≈ 00:56:15 UTC (07:56 WIB).
- **`qpkgmeta_json`:** `{"path": "gno.land/p/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/tavernrules", "status": "live", "creator": "g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m", "height": 1463536, "max_deposit": "6000000ugnot"}` — confirmed live **00:57:41 UTC**, ≤ ~90 detik setelah submit. Tidak ada gate gpao (sama seperti counter).
- **Percobaan 1 (gagal):** perintah tugas apa adanya (`-gas-fee 12000ugnot -gas-wanted 12000000 -max-deposit 5000000ugnot`) → `out of gas error`: gas used **167.342.049** saat simulasi, melebihi gas wanted 12.000.000; saran chain: gas-wanted 175.709.152. Pelajaran: gas addpkg skala dengan ukuran source — `tavernrules` (~53 KB source) butuh ~31× gas counter (~1 KB, 5,4 juta gas).
- **Percobaan 2 (sukses):** `-gas-fee 200000ugnot -gas-wanted 180000000 -max-deposit 6000000ugnot` → `OK!`, **GAS USED 167.342.059**. Max-deposit ikut dinaikkan 5.000.000 → 6.000.000 karena deposit paket 53.235 byte × 100 ugnot = 5.323.500 ugnot sudah melewati batas perintah awal.
- **Biaya:** saldo 99.590.400 → **95.182.400 ugnot**, total **4.408.000 ugnot (4,408 GNOT)**. Gas fee ≈ 167.343 ugnot (167.342.059 gas × 1 ugnot/1000 gas); deposit ≈ 4.240.657 ugnot (selisih). Jauh di bawah saldo; deploy ulang realm/vault hari 8 aman berkali-kali.
- **API `tavernrules` TIDAK berubah** — freeze day 3 dipatuhi, nol deviasi baru.

### Glue realm part 1 (uang masuk) ✅

`bugtavern.gno` v0.2.0-day4: state `avl.Tree` untuk bounty + finding
(kunci `"bounty/<id 20 digit>"` — zero-padded supaya urutan
leksikografis = urutan numerik, tie-break duplikat mengandalkan
urutan id), counter sekuensial `nextBountyID`/`nextFindingID`
(dimulai 1), `CreateBounty` + `TopUpBounty` (crossing, guard
`cur.Previous().IsUserCall()` → `unsafe.OriginSend() == poolTotal`
persis), `GetBounty`/`GetTotals`/`NextBountyID`/`NextFindingID`,
event `BountyCreated`/`BountyToppedUp` via `chain.Emit`, `Render`
sekarang membaca totals live. **Tidak ada** fungsi uang-keluar —
itu hari 5. Seluruh `Bounty` (termasuk `paidTiers`) disimpan di avl
(kewajiban freeze 6); identitas dari `cur.Previous().Address()`,
height dari `runtime.ChainHeight()` (kewajiban 1); `deadlineBlocks`
dibatasi 24.600–2.214.000 blok (~1–90 hari, design §5.1).

Koreksi atas rantai guard di penugasan hari 4: `cur.IsCurrent()`
**tidak** dipakai — di crossing function nilainya selalu true
(deviasi 3 + AGENTS.md upstream gnolang/gno; guard itu hanya untuk
realm yang diterima sebagai argumen biasa). Guard efektif tetap
`IsUserCall()` + `OriginSend` persis (pola kanonis atomicswap).

### Verifikasi glue — `gnodev` lokal ✅ (saldo terkunci terbukti)

Node `gnodev local` (chain `dev`, RPC 127.0.0.1:26658, web 8889),
key `smoke-test` di-premine 100.000.000 ugnot via `-add-account`:

| Langkah | Hasil |
|---|---|
| `CreateBounty` + `-send 9500000ugnot` (tier 5/3/1/0,5 GNOT, arbiter `g1jg8mtutu9khhfwc07njy9r6ny5riv5p96j5pvwg`, deadline 24.600 blok) | `(1 uint64)`, `OK!`, height 3, gas 7.663.435, total cost 259.200 ugnot, tx `Cd8+f1NLExqbob+hKnHIw04POxvGGkRbF3eOMyI7ahA=`; event `BountyCreated` (pool 9.500.000) |
| Saldo bank realm `g1mk6rln78256mq2n0j6spfcp6qluymvskgqzadr` | **9.500.000 ugnot == poolTotal** ✅ |
| `GetTotals()` (qeval) | `(1, 0, 9500000, 0, 0)` — 1 bounty, locked 9.500.000 ✅ |
| `GetBounty(1).PoolTotal()` | 9.500.000 ✅ |
| Sponsor sesudah | 90.240.800 = 100.000.000 − 9.500.000 − 259.200 (akuntansi persis) ✅ |
| `TopUpBounty(1)` + `-send 500000ugnot` | `OK!`, height 5, tx `B5bYC5g2B3HLLTVwFyk/l7QlOCyLkgWaCYUAZGhBMk0=`; event `BountyToppedUp` (pool 10.000.000) |
| Saldo bank realm + `GetTotals()` sesudah top-up | **10.000.000 ugnot**; Locked 10.000.000; Render menampilkan 10000000 ✅ |
| Negatif: `CreateBounty` + `-send 1000000ugnot` (salah) | Panic `must send exactly the pool total in ugnot`, tx abort (height 0, tanpa tx hash); state tetap 1 bounty / locked 10.000.000 / saldo realm 10.000.000 ✅ |

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok, bugtavern
ok, tavernrules ok (67 test)**. Baru di hari 4: 5 unit test glue
(`TestPadIDOrdering`, `TestGetTotalsSumsPools`,
`TestMustGetBountyUnknownPanics`, `TestCheckedPoolTotalOverflow`,
`TestRenderShowsBugTavern` diperbarui ke v0.2.0-day4) + filetest
`filetests/z_0_create_bounty_filetest.gno` (`// SEND: 9500000ugnot`,
`testing.SetRealm(NewUserRealm)` + `SetOriginSend` untuk top-up;
golden Output + Events ter-pin: `BountyCreated` lalu
`BountyToppedUp`).

Dua temuan tooling (bukan blocker, dicatat untuk hari 5–8):

1. **Mesin filetest tidak memindahkan dana bank** pada crossing call
   — `SEND:` hanya menjadi konteks `OriginSend`; `GetCoin(realm)`
   membaca 0 di filetest padahal `GetTotals` benar. Bukti saldo
   bank nyata HANYA dari uji `gnodev` di atas (realm 10.000.000
   ugnot). Jangan jadikan `GetCoin` golden di filetest.
2. **Direktif `// Events:` kosong di akhir file diabaikan parser**
   — `-update-golden-tests` tidak mengisinya. Perlu satu baris isi
   placeholder (`// []`) agar direktif dikenali dan golden terisi.

## Day 5 — glue uang-keluar + alur dana penuh (28 Nov 2026, 08:06–09:30 WIB)

### Glue realm part 2 (uang keluar) ✅

`bugtavern.gno` v0.3.0-day5: sembilan fungsi glue baru, semua mengikuti
pola yang sama — `requireUserCall` + `requireNoCoins` dulu, lalu SATU
move publik `tavernrules` (yang memvalidasi state/aktor/jendela,
memutasi ke state final, dan mengembalikan `Payout`), persist SELURUH
`Bounty` (termasuk `paidTiers`) + finding, eksekusi payout dengan
`SendCoins` HANYA bila `Due()`, lalu event. Primitif rendah
`Record*`/`Close()`/`Cancel()` rules TIDAK PERNAH dipanggil langsung
dari realm. `requireNoCoins` memakai `OriginSend().IsZero()` — semua
denom, bukan hanya `ugnot`.

| Fungsi | Peran | Aturan kunci |
|---|---|---|
| `CommitFinding(bountyID, commitHash, severity)` → `findingID` | hunter | Bounty Open, `height <= deadline`; hash 64-hex; hash belum dipakai finding lain di bounty itu |
| `RevealFinding(findingID, title, pocURL, salt)` | hunter | Hanya pemberi commit; `height <= revealDeadline`; hash dihitung ulang di rules |
| `Verdict(findingID, verdict, finalSeverity, reason, duplicateOf)` | arbiter bounty itu | Revealed/Disputed, dalam review window; Accept membayar tier FINAL — arbiter boleh koreksi tier klaim naik/turun, harga ikut tier final (deviasi 20 diselesaikan hari 6); Duplicate/Reject tanpa payout |
| `SponsorVerdict(...)` | sponsor bounty itu | Sama, dalam jendela sponsor setelah arbiter diam |
| `DisputeFinding(findingID, reason)` | hunter | Hanya atas Rejected, 1x, dalam DisputeWindow |
| `ClaimPayout(findingID)` | hunter | Hanya Revealed/Disputed setelah arbiter + sponsor diam (`height > reviewDeadline + SponsorWindow`) |
| `CancelBounty(bountyID)` | sponsor | Tanpa finding in-flight / disputable; refund `poolLeft` |
| `CloseBounty(bountyID)` | sponsor | Seperti Cancel, ditambah `height > deadline` |
| `MarkFixed(bountyID)` | sponsor | Accepted → Disclosed; event `BountyFixed` |

Helper baru: `GetFinding(id)`, `mustGetFinding`, `findingsOf` /
`othersOf` (semua finding bounty, `others` = tanpa finding yang
diputus — defence-in-depth tier-once), `executePayout` (CEI:
`SendCoins` hanya setelah state final, hanya bila `Due()`),
`saveBounty` / `saveFinding`, `requireUserCall` (pesan panic per
fungsi dipertahankan: `"CreateBounty must be a direct user call"`).

Event baru: `FindingCommitted`, `FindingRevealed`, `VerdictGiven`,
`FindingPaid{how: "accepted" | "timeout"}`, `FindingDisputed`,
`BountyCancelled`, `BountyClosed`, `BountyFixed`.

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok, bugtavern
ok (10 unit test + 8 filetest), tavernrules ok (67 test)**. Baru di
hari 5: 4 unit test glue (`TestGlueHappyPath` — happy path §6.4 penuh
lewat fungsi crossing dengan realm yang didanai `IssueCoins`, assert
state + totals + **saldo bank nyata** hunter 5.000.000 / realm
4.500.000; `TestMustGetFindingUnknownPanics`;
`TestFindingsOfFiltersByBounty`; `TestRequireNoCoinsPassesWhenEmpty`)
+ 7 filetest baru (`z_1` happy path, `z_2` Duplicate, `z_3`
Reject→Dispute→Accept, `z_4` timeout arbiter→SponsorVerdict dan
sponsor→ClaimPayout, `z_5` Cancel/Close refund, `z_6`
TestNoDoublePayout via `// Error:`, `z_7` requireNoCoins via
`// Error:`). Golden Output + Events ter-pin untuk `z_1`–`z_5`
(6/8/7/9/4 event); `z_6`/`z_7` adalah filetest error tanpa golden
Output/Events. Filetest mendanai realm dengan
`testing.IssueCoins` (pola disperse) supaya `SendCoins` punya dana —
tetap TANPA assert saldo bank di golden, sesuai temuan hari 4; bukti
saldo nyata hanya dari `gnodev` di bawah.

### Verifikasi glue — `gnodev` lokal ✅ (uang sungguhan bergerak)

Node `gnodev local` segar (chain `dev`, RPC 127.0.0.1:26658, web
8889), tiga peran dengan tiga key lokal throwaway: sponsor
`smoke-test` (`g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m`), hunter
`bt-hunter` (`g1kjwrzqeqzxh3y8csev48pkvjttvy3pulf6vr2f`), arbiter
`bt-arbiter` (`g1pkgfnxrsvrdnmgsxej0psuy6m20hze3jyf6wxz`) — dua key
terakhir dibuat hari ini (`gnokey add`, password kosong) dan didanai
5 GNOT dari sponsor via `maketx send` (tx `VJHKm5KP…` dan
`X6DLZo6G…`). Catatan: `gnodev local` ternyata juga mem-premine
**semua** key di keybase lokal (10.000 GNOT per key) — jadi pendanaan
eksplisit itu redundan tapi tetap tercatat dan terverifikasi.

Skenario §6.4 lengkap, angka saldo nyata (ugnot):

| Langkah | Hasil |
|---|---|
| Saldo awal (height 6) | sponsor 9.999.989.980.000; hunter 10.000.005.000.000; arbiter 10.000.005.000.000; realm 0 |
| `CreateBounty` 9,5 GNOT (arbiter `g1pkgf…`, deadline 24.600) | `OK!`, height 7, gas 7.877.933, biaya 269.200, tx `5BHhUcku3pRhqDHWfKnIpBr2MHnvaVDwm4zWLS++7dM=`; event `BountyCreated` |
| Saldo sesudah create | sponsor 9.999.980.210.800 (= awal − 9.500.000 − 269.200, persis); **realm 9.500.000 == poolTotal** ✅ |
| Hunter `CommitFinding(1, ceba4aa5…c2c, Critical)` | `OK!`, height 9, biaya 280.700, tx `jy8PV9klGhHupihO3Zd6X8Y/abUjfgXojby7UxbHHAs=` |
| Hunter `RevealFinding(1, "Missing access control…", "https://example.com/poc", salt)` | `OK!`, height 11, biaya 30.500, tx `8UbXUkDI2C8e3HmqVaHHn6UXvaxAie4HN3HZLmfNRl4=`; hunter 10.000.004.688.800 (hanya biaya gas, tanpa koin terkirim) |
| `qeval` pra-verdict | `GetFinding(1).Status()` = `"Revealed"`; `GetTotals()` = (1, 1, 9.500.000, 0, 0); `PoolLeft()` = 9.500.000 ✅ |
| Arbiter `Verdict(1, Accept, "confirmed, drains vault", 0)` | `OK!`, height 13, gas 10.526.919, biaya 31.100, tx `ma8ReyBGUeXa3AO/kdiiW9Qf9wDPqu/Au39gslGH3HE=` |
| Saldo sesudah verdict | **hunter 10.000.009.688.800 (+5.000.000 persis)**; **realm 4.500.000 (−5.000.000 persis)**; arbiter 10.000.004.968.900 (−31.100 biaya tx); `GetTotals()` = (1, 1, 4.500.000, 5.000.000, 0); status `Accepted` ✅ |
| Sponsor `MarkFixed(1)` | `OK!`, height 15, tx `XQSefGJ/D9AWEPC92E2SE09HOVx8xlJZmQVB5Gv7+PU=`; status `Disclosed` ✅ |
| Negatif: `Verdict` Accept ke-2 | Tx ABORT, `"verdict requires a Revealed or Disputed finding"`; hunter + realm **tidak berubah** ✅ (TestNoDoublePayout live) |
| Negatif: hunter memanggil `Verdict` (simulate) | `"only the bounty arbiter can give a verdict"` ✅ |
| Negatif: `CommitFinding` dengan `-send 1000ugnot` (simulate) | `"this function does not accept coins"` ✅ |
| Bounty 2: create 9,5 GNOT lalu `CancelBounty(2)` | Create height 17, biaya 361.600, tx `ed1WkpZD…`; realm 4.500.000 → 14.000.000; Cancel height 19, tx `t4eterkEuBApqn0G2ur0iqbdVo1WiveKcHN3AF6puPE=`; **sponsor kembali +9.500.000 penuh** (9.999.980.190.800 → 9.999.979.809.200 setelah dikurangi biaya kedua tx 361.600 + 20.000); realm kembali 4.500.000; `GetTotals()` = (2, 1, 4.500.000, 5.000.000, 9.500.000); status `Cancelled` ✅ |
| Render board (`:8889`) | HTTP 200, menampilkan `0.3.0-day5` ✅ |

Yang TIDAK diuji live di `gnodev` (dicatat jujur, bukan disembunyikan):
`SponsorVerdict` / `ClaimPayout` timeout dan `CloseBounty` butuh
height maju 72.000–217.000 blok, sementara blok `gnodev local`
hanya maju per transaksi — memajukannya live tidak praktis. Ketiga
jalur itu terverifikasi lewat filetest `z_4` (arbiter→sponsor→klaim,
`SetHeight` melewati tiap jendela) dan `z_5` (Close setelah
deadline) + unit test rules hari 2–3. `DisputeFinding` juga hanya
terverifikasi lewat filetest `z_3` (bukan live).

**Tidak ada deploy ke Onyx hari ini** — realm `bugtavern` + `vault`
tetap dijadwalkan hari 8. Semua tx di atas hanya di chain `dev`
lokal dengan key throwaway; tidak ada uang sungguhan, tidak ada
wallet Pejuang yang tersentuh.

## Day 6 — Render + sanitization + deviation-20 fix (28 Nov 2026, ~08:14–08:30 WIB)

### Deviation 20 — RESOLVED ✅ (commit `014e68b`)

`Verdict` / `SponsorVerdict` gain a `finalSeverity uint8` parameter.
The arbiter (or sponsor as backup) may now correct the hunter's
claimed severity up or down, and the payout follows the FINAL tier
(design §5.3) via the frozen rules `ApplyVerdict` / `SponsorVerdict`
parameter — the `tavernrules` API is unchanged. New
`TestVerdictSeverityCorrection`: claim Critical corrected down to
High pays **3,000,000 ugnot** (High price, not 5,000,000); claim Low
corrected up to Medium via `SponsorVerdict` pays **1,000,000 ugnot**
(Medium price, not 500,000). Filetests `z_1`/`z_2`/`z_3`/`z_4`/`z_6`
updated to the new signature (same payouts, goldens unchanged).
`ClaimPayout` still pays the claimed tier — nobody corrected it
there, by design.

### Sanitization — `escape.gno` ✅ (commit `406b122`)

One centralized place (design §7 T9): every caller-supplied string
reaches Render through `escInline` (`sanitize.InlineText`), `escCell`
(`sanitize.TableCell`), `escBlock` (`sanitize.Block`), `escURL`
(`sanitize.URL`, scheme allowlist) or `escAddr` (`sanitize.BechString`),
plus `shortAddr` / `fmtGNOT` display helpers. `TestEveryCallerSuppliedStringIsEscaped`
pushes a hostile payload (`#`, `[x](y)`, `|`, newline, `---`,
`<script>`) through every helper AND every Render page: no live
heading, link, table break or script tag survives. Findings from
probing the sanitize package (see deviations 21–23 for the
consequences):
- `InlineText` escapes `<` and `&` as well as `# [ ] ( )`, and folds
  newlines to spaces — but it does **not** escape `|` (a table cell
  must use `escCell`, never `escInline`).
- `Block` **preserves inline links by design**, so the bounty scope
  is rendered through `escCell`, not `escBlock` (deviation 23).
- `BechString` takes the HRP `"g"`, not `"g1"`.

### Ledger + read getters ✅ (commit `0ab2105`)

Append-only money trail in avl state (deviation 22): `LedgerEntry`
(`Height`, `BountyID`, `FindingID`, `Kind` `"lock"|"payout"|"refund"`,
`To`, `Amount`, `Note`); one entry per money move — lock on
`CreateBounty`/`TopUpBounty`, payout on `Verdict`/`SponsorVerdict`/
`ClaimPayout`, refund on `Cancel`/`Close` — recorded only after the
coins moved. New non-crossing getters (value copies, newest-first,
paginated, free via `qeval`): `ListBounties`, `FindingsByBounty`,
`FindingsByHunter`, `HunterStats`, `TopHunters` (accepted desc →
earned desc → address asc), `TopArbiters` (verdicts desc; a timeout
is counted when a bounty the arbiter was appointed to was decided by
someone else), `GetLedger(offset, limit)`, `LedgerCount`. Tests:
`TestGettersAndLedger` (happy path: ledger `[lock 9.5M, payout 5M]`
newest-first + a top-up lock) and `TestLedgerRefund`.

### Render — `render.gno` ✅ (commit `387f01a`, version `0.4.0-day6`)

`Render(path)` routes `""` (board: live totals, open bounties,
recently disclosed, how-it-works), `"bounty/<id>"` (detail + findings
+ "what can happen next" — ONLY the moves valid right now, with
`$help` txlinks prefilled with safe values only, boards pattern
`/r/<realm>$help&func=<F>&<param>=<value>`, plus copy-pasteable
`gnokey maketx call` commands), `"finding/<id>"` (claim vs final
severity, PoC link via `escURL` — plain text when the scheme is
rejected — Dispute link inside the window), `"hunter/<addr>"`
(reputation + findings), `"leaderboard"` (top 25 hunters + top
arbiters), `"ledger"` (money trail), `"help"` (per-role steps,
off-chain hash computation, costs, limits). Pagination 20/page
(`?page=N`); leaderboard capped at 25. Render never panics: bad
paths/ids/addresses render "not found" (deferred `recover()` as a
backstop; `TestRenderShowsBugTavern` pins nine bad inputs).
`ui.Podium` is **not** in the gno v1.8.0 package set (grep over the
toolchain + downloaded packages finds no `Podium`), so the top 3
use the same table (deviation 21).

### Golden Render filetest ✅ (commit `5353840`)

`filetests/z_8_render_filetest.gno` pins the full rendered output
(Output + Events golden): empty board, board with 1 bounty, bounty
detail, finding detail (Disclosed after the §6.4 flow + `MarkFixed`),
hunter profile, leaderboard, ledger, help, and the not-found page
for an unknown bounty id.

### Verifikasi Render — `gnodev` lokal `:8888` ✅

Node `gnodev local` segar (chain `dev`, RPC 127.0.0.1:26658, web
8888), same three throwaway keys as day 5. Full §6.4 flow, all five
transactions `OK!` (`--gas-fee 50000ugnot --gas-wanted 20000000`;
learning: `CreateBounty` simulates at ~9.2M gas, so the day-5
`--gas-wanted 2000000` now fails out-of-gas and `--gas-fee 10000ugnot`
fails `InsufficientFeeError` at 20M wanted — fee scales with gas
wanted, ~1 ugnot / 1000 gas):

| Langkah | Hasil |
|---|---|
| `CreateBounty` 9,5 GNOT (arbiter `g1pkgf…`, deadline 24.600) | `OK!` (ledger lock entry, height 3) |
| Hunter `CommitFinding(1, ceba4aa5…c2c, Critical)` | `OK!` |
| Hunter `RevealFinding(1, "Missing access control…", "https://example.com/poc", salt)` | `OK!` |
| Arbiter `Verdict(1, Accept, finalSeverity=4, "confirmed, drains vault", 0)` | `OK!` (ledger payout entry, height 9) |
| Sponsor `MarkFixed(1)` | `OK!` |
| `qeval GetTotals()` | `(1, 1, 4500000, 5000000, 0)` — 1 bounty, 1 finding, locked 4,5 GNOT, paid 5 GNOT ✅ |
| `qeval GetFinding(1).Status()` | `7` = `FindingDisclosed` ✅ |
| `qeval GetLedger(0, 20)` | `[payout 5000000 to hunter "verdict accepted", lock 9500000 from sponsor "bounty created"]` newest-first ✅ |

Rendered pages (all HTTP 200 via `curl`, content grepped in the
returned HTML):

| URL (`:8888/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern…`) | Cuplikan isi |
|---|---|
| `` (board) | `TavernVault audit`, `4.5`, `Open bounties`, `Recently disclosed`, `Missing access control on Withdraw`, `5 GNOT`, `0.4.0-day6` |
| `:bounty/1` | `Bounty #1`, `Pool left 4.5 GNOT`, `What can happen next`, `CommitFinding`, `Disclosed` |
| `:finding/1` | `Finding #1`, `Severity final Critical`, `Disclosed`, `5 GNOT`, `confirmed, drains vault` |
| `:hunter/g1kjwrzqeqzxh3y8csev48pkvjttvy3pulf6vr2f` | `Hunter`, `Accepted`, `5 GNOT`, finding title |
| `:leaderboard` | `Top hunters`, rank 1 `g1kjwr…vr2f` 1 accepted / 5 GNOT; `Top arbiters` `g1pkgf…6wxz` 1 verdict |
| `:ledger` | `money trail`, `payout`, `verdict accepted`, `9.5 GNOT`, `lock` |
| `:help` | `how to use BugTavern`, `sha256sum`, `CommitFinding`, `Costs and limits` |
| `:bounty/999` | `Not found` (HTTP 200, not a panic) |

Passwords used (throwaway local keys only): `smoke-test` =
passphrase from the `SPONSOR_PASS` env var (never committed to the
repo — day-10 scrub); `bt-hunter` / `bt-arbiter` = empty (stdin). Tx hashes were not
captured — `gnokey` printed only `OK!`; the ledger entry heights
(lock h3, payout h9, final chain height 12) are the evidence.
The txlink `$help` URLs were verified to render in the pages, but
not click-tested (no browser in this run). **No deploy to Onyx,
no on-chain tx, no Pejuang wallet touched.**

### Checking Render locally

```sh
export PATH="$HOME/.local/bin:$HOME/.foundry/bin:$HOME/sdk/go/bin:$HOME/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT=$HOME/workspace/gnome-tavern/gno-src
cd bugtavern
gnodev local --node-rpc-listener 127.0.0.1:26658 --web-listener 127.0.0.1:8888
# board:     http://127.0.0.1:8888/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern
# subpages:  .../bugtavern:bounty/1, :finding/1, :hunter/<addr>, :leaderboard, :ledger, :help
# qeval:     gnokey query vm/qeval --remote http://127.0.0.1:26658 \
#              --data "gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern.GetTotals()"
```

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok,
bugtavern ok (16 unit tests + 9 filetests incl. z_8 Render),
tavernrules ok (67 tests)**.

## Day 7 — Demo vault PoC + local-flow end-to-end §9.2 (28 Nov 2026, ~08:30–09:00 WIB)

### Vault PoC unit tests ✅ (commit `97711ba`)

`vault.gno` / `vault_fixed.gno` needed no code change — both already
matched design §9.1 exactly (verified by reading, then by test).
New tests, all green:

| Test | Result |
|---|---|
| `TestWithdrawDrainsVictim` (vault, vulnerable) — attacker `Withdraw(victim, 5.000.000)` via `cross(cur)` with the realm funded by `testing.IssueCoins` | victim `BalanceOf` 0, attacker bank **+5.000.000**, vault bank 0 ✅ |
| `TestWithdrawByNonVictimPanics` (vaultfixed) — same call, direct (non-`cross`) so the panic stays catchable by `recover()` | panic `"not your deposit"`, victim balance stays 5.000.000, attacker bank 0, vault bank 5.000.000 ✅ |
| `TestWithdrawByVictimSucceeds` (vaultfixed, positive control) — victim withdraws own deposit via `cross(cur)` | victim bank +5.000.000, vault bank 0 ✅ |

### `scripts/local-flow.sh` — full §9.2 on a fresh `gnodev` ✅ (commit `69f8bb4`)

Starts its own `gnodev local` (RPC 127.0.0.1:26658, web :8888),
waits for web + RPC, runs the whole demo with the three throwaway
local keys (sponsor `smoke-test`, hunter `bt-hunter`, arbiter
`bt-arbiter`), asserts real bank balances and `qeval` state at every
step, prints `step / expectation / actual / OK-FAIL` per assertion,
exits non-zero if any assertion fails, and always kills its node
(`trap` on EXIT). Run 2x fresh: **68/68 assertions, exit 0, both
times** (tx hashes identical across runs — same keys, same heights,
deterministic dev chain). Gnodev is confirmed stopped afterwards.

```sh
./scripts/local-flow.sh
# LOCAL-FLOW OK — all 68 assertions passed.
```

Real balances per step (ugnot; run 3, tx hashes in the script output):

| Langkah | Hasil |
|---|---|
| gnodev ready; sponsor premine | 10.000.000.000.000 (10.000 GNOT/key, all keybase keys) ✅ |
| Sponsor `Deposit` 5 GNOT to vault (tx `gi/FEUm2sqBRyRus4W8fTYzqGYMIQUc9EKnLLqjjyiw=`, cost 66.900) | `BalanceOf(sponsor)` 0 → **5.000.000**; vault bank **5.000.000**; vault pkgpath in gnodev log + realm page HTTP 200 ✅ |
| **PoC: hunter `Withdraw(sponsor, 5.000.000)`** (tx `1MoYG859wgBI0PvDveA89P6edJVptB0qpsu790Xb/aw=`, gas used 2.015.192) | `BalanceOf(sponsor)` **0**; vault bank **0** (bank query returns empty `data: ""` at zero — script treats it as 0); hunter 10.000.000.000.000 → 10.000.004.950.000 (**net +4.950.000** = 5.000.000 loot − 50.000 gas, the `-gas-fee` value) ✅ |
| Sponsor `CreateBounty("TavernVault audit", scope=vault, tiers 5/3/1/0,5 GNOT, arbiter, 24.600)` + 9,5 GNOT (tx `y/vToVa34kzJazG8T2Hxyd6KZ9HDjkh0b5JuQsuGEeA=`, cost 481.700) | realm bank **9.500.000**; `GetTotals` locked 9.500.000, 1 bounty ✅ |
| Hunter commit (hash `6ec589fd…57743` = sha256 of `1\|4\|Missing access control on Withdraw\|https://example.com/poc-vault-withdraw\|tavern-vault-salt-2026`, tx `BIZwGI5fJBUCxrPpUKqtITs/udkslOA02X1Fi8tb50s=`) → reveal (tx `lQ5SaZa98zymIbr22oGJJ+y6XHvWKsi8NQDFZvAnzbI=`) | status Committed (1) → **Revealed (2)** ✅ |
| Arbiter `Verdict(1, Accept, finalSeverity=4, "Confirmed: drains vault", 0)` (tx `oidzAjAJvrLt/ACrNs73Kfz/jqSqpwnFQ9beHw/Geuk=`, cost 340.200) | **hunter +5.000.000 persis** (10.000.004.576.400 → 10.000.009.576.400 — hunter pays no gas, the arbiter's tx does); **realm −5.000.000 persis** (9.500.000 → 4.500.000); status **Accepted (3)**; totals locked 4.500.000 / paidOut 5.000.000; `HunterStats` accepted 1 / earned 5.000.000; ledger `[payout 5.000.000, lock 9.500.000]` newest-first ✅ |
| Sponsor `MarkFixed(1)` (tx `fNQgnv0CpJQMiwXKe1F3d4RHQ6OGy/jGA8auQ1FJUcE=`, cost 50.300) | status **Disclosed (7)**; board shows the finding + 5 GNOT; leaderboard shows hunter + 5 GNOT; `vaultfixed` realm page HTTP 200, its `BalanceOf(sponsor)` 0 (nothing was ever deposited there) ✅ |
| Closing pages (all HTTP 200 + content) | board (`TavernVault audit`, finding title, `4.5`, `Recently disclosed`), bounty/1 (`Bounty #1`, `Pool left`, `4.5 GNOT`, `Disclosed`), finding/1 (`Finding #1`, `Disclosed`, `5 GNOT`, verdict reason), hunter profile (`Accepted`, `5 GNOT`, title), leaderboard (`Top hunters`, `Top arbiters`, `5 GNOT`), ledger (`payout`, `verdict accepted`, `9.5 GNOT`, `lock`), help (`sha256sum`, `CommitFinding`, `Costs and limits`) ✅ |

Two script bugs found by the first run (65/68) and fixed before the
green runs: `totals_field`/`hunterstat_field` counted the `64` inside
the type name `int64` as a value (paidOut read 64 instead of
5.000.000 — type suffixes are now stripped before extracting
numbers), and the bounty page renders `| Pool left | 4.5 GNOT |` as
separate HTML table cells, so the contiguous string `Pool left 4.5
GNOT` never appears (see deviation 24 — the check now greps label
and value separately).

Notes for day 8/9: the PoC URL is the placeholder
`https://example.com/poc-vault-withdraw` (no public repo yet — the
local git repo has no remote; use the real blob URL once
`lusiana27/bugtavern` is public). Realm addresses are
`sha256("pkgPath:"+path)[:20]` bech32 (verified: the derived
bugtavern address matches the day-4 live value
`g1mk6rln78256mq2n0j6spfcp6qluymvskgqzadr`); vault
`g142t5gfpz4mh92qgmmgj9p7x8tercxhn89vf34m`, vaultfixed
`g1gnr90nd5nkka9quul9gf0kf3cy6p8g5kdwnfjz`.

### `scripts/demo.sh` — DRAFT for Onyx day 9 (commit `484409b`, NOT RUN)

Same §9.2 scenario against Onyx (RPC proxy 127.0.0.1:26657,
chainid `onyx-1`, web `onyx.testnets.gno.land`): preflight checks the
three keys exist, faucet balances (sponsor ≥ 15 GNOT, hunter/arbiter
≥ 1 GNOT), and `qpkgmeta_json == "live"` for all four packages
(syntax verified read-only today: tavernrules is `live`; sponsor
Onyx balance **95.182.400 ugnot**); bounty/finding ids are read live
via `NextBountyID()`/`NextFindingID()` instead of assuming 1.
**Status: DRAFT, guarded — the script exits 2 immediately with a
"not run on Onyx" message until the guard is removed on day 9.**
The two extra testnet keys (`bt-hunter-onyx`, `bt-arbiter-onyx`) were
NOT created today, per the day-7 task; their passwords are expected
via `HUNTER_KEY_PASS` / `ARBITER_KEY_PASS` env vars. No tx was sent
to Onyx today; no deploy, no faucet spend, no Pejuang wallet touched.
`scripts/deploy.sh` is still pending (day 8).

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok (3 tests),
vaultfixed ok (2 tests), bugtavern ok (16 unit tests + 9 filetests
incl. z_8 Render), tavernrules ok (67 tests)** — 97 tests total.

## Day 8 — deploy ke Onyx: SEMUA LIVE — `bugtavern` + `vault` + `vaultfixed` (28 Nov 2026, ~08:40–09:40 WIB)

### `scripts/deploy.sh` ✅ (commit `1ac574c`, diperbaiki `fcb0ec8`)

Deploy berurutan + cek `qpkgmeta_json` sampai `live`, idempotent
(paket `live` dilewati). Max-deposit dihitung dari ukuran source
(`.gno` non-test + `gnomod.toml`, × 100 ugnot, + margin 10%
dibulatkan ke 100.000 terdekat, min 1.000.000); gas-wanted awal
250.000.000 untuk `bugtavern` (64 KB source, di atas 167M gas
`tavernrules` yang 53 KB), 20.000.000 untuk vault/vaultfixed; fee =
gas-wanted/1000 + 50.000 ugnot. Perbaikan `fcb0ec8`: status
`inert` setelah timeout 600 detik dibedakan dari gagal-addpkg —
keluar 2 (`[PENDING]`, menunggu gpao) bukan `[FAIL]`, dan pesan
menegaskan JANGAN deploy ulang.

### `bugtavern` — LIVE ✅ (setelah 2x tertahan gpao, deviasi 26 + 28)

- **Percobaan 1:** TX `d1/985waPjZytzSZW9JvP31g34LmTGte6SD6U2HliXU=`,
  height 1464299, submit ≈ 01:41:02 UTC (08:41 WIB), `OK!` —
  **gas used 189.784.900** (gas-wanted 250.000.000, fee 300.000
  ugnot), source 64.150 byte, max-deposit 7.100.000 ugnot. Hasil:
  `qpkgmeta_json` = `{"status":"inert","reason":"waiting for a
  package approver to enable it","pending":true}` — masih inert
  **14+ menit** (cek terakhir 01:54:41 UTC), padahal `tavernrules`
  (day 4) dan counter (smoke test) live ≤90 detik, dan `vault` /
  `vaultfixed` yang disubmit SESUDAHNYA live dalam ~50 detik.
  Saldo saat itu 94.882.400 ugnot: hanya fee 300.000 ugnot yang
  terpotong — **deposit storage belum terpotong selama paket
  inert** (deposit baru ditarik saat `MsgEnablePackage`; konsisten
  dengan angka day 4 yang diukur setelah live).
- **Diagnosis (bukan tebak-tebakan):** ketiga import chain
  `bugtavern` (`tavernrules`, `gno.land/p/nt/avl/v0`,
  `gno.land/p/nt/markdown/sanitize/v0`) semuanya `live`; `gpao
  verify-one` lokal (binary di-build dari `gno-src/contribs/gpao`,
  import dari Onyx) terhadap paket produksi → **EXIT 0 dalam
  ~8 detik** — verifikasi lolos; papan status publik gpao
  (`https://gpas.onyx.testnets.gno.land/`, baru ditemukan hari
  ini — endpoint `/status/...` yang lama menjawab 404, tapi root
  menyajikan tabel HTML) mencatat `bugtavern ... passed
  2026-11-28T02:21:29Z` setelah percobaan 2. **Tapi:** pemindaian
  blok mentah 1464299–1464450 dan 1464989–1465140 (decode tx,
  cari `m_enable_pkg`) membuktikan **gpao TIDAK PERNAH
  mengirim `MsgEnablePackage` untuk `bugtavern`** — sementara
  paket lain di-enable ~11 blok setelah submit (vault: addpkg
  1464491 → enable 1464502; vaultfixed: 1464505 → 1464516;
  approver `g1yaee4f2qt8yyzse54wq7r897ndupnvxcyl6adz`). Jadi
  gpao memverifikasi (passed) tapi menahan enable-nya.
- **Penyebab (terbukti oleh percobaan 3): deposit.** Isi tx
  addpkg (147.500 byte) membuktikan `gnokey maketx addpkg`
  mengunggah SEMUA file di pkgdir — termasuk 9 filetest dan 2
  `_test.gno` — bukan hanya 64.150 byte produksi. Deposit saat
  enable = selisih storage realm × 100 ugnot (deviasi 27);
  tagihan akhir percobaan 3 adalah **8.640.600 ugnot**
  (86.406 byte storage) — **melewati plafon max-deposit
  7.100.000** pada percobaan 1–2. Enable gagal di simulasi
  gpao (deposit tidak cukup) dan gpao versi baru ini TIDAK
  mengirim enable bila simulasi gagal (berbeda dengan README
  gpao v1.8.0 yang menyebut fallback tetap kirim) — sehingga
  tidak ada tx enable sama sekali di blok. Lihat deviasi 28.
- **Percobaan 2 (re-submit, gagal):** TX
  `IPXRaSip5aO5FFyQGENIK8PylxMXqjDsMvmvDzS3cyA=`, height
  1464989, submit 02:21:15 UTC, **gas used 192.732.620**, fee
  300.000 ugnot, max-deposit tetap 7.100.000. Papan gpao:
  `passed 02:21:29Z` (4 detik setelah submit). Tetap inert
  setelah 600 detik polling (`[PENDING]`, exit 2) dan cek
  02:03/02:13/02:27/02:30 UTC — re-submit byte-identik tidak
  membantu karena plafon depositnya sama.
- **Percobaan 3 (SUKSES):** deploy dari staging bersih (hanya
  3 file `.gno` produksi + `gnomod.toml`, 64.150 byte —
  `scripts/deploy.sh` kini selalu staging bersih, deviasi 28)
  dengan `MAX_DEPOSIT_FLOOR=20000000`. TX
  `MBSynSy8O0QFpGatcWXrd8vtz/JvIaouOoAM5DKak5s=`, height
  1465282, submit 02:38:30 UTC; **gas used 87.297.260** (hampir
  setengah dari 192,7M — bukti gas preprocess skala dengan byte
  yang diunggah, 1.250 gas/byte); fee 300.000 ugnot;
  max-deposit 20.000.000 ugnot.
- **`qpkgmeta_json`:** `{"status":"live","creator":"g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m","height":1465282,"max_deposit":"20000000ugnot"}`
  — terkonfirmasi **02:39:07 UTC, deploy→live 36 detik**.
  Deposit yang ditarik saat enable: **8.640.600 ugnot**
  (93.209.600 → 84.569.000).
- **Verifikasi live (02:39:25 UTC):** `qeval GetTotals()` =
  `(0, 0, 0, 0, 0)` ✅; `qrender` board me-render
  (`# BugTavern — Bug Bounty Keamanan untuk Realm Gno`,
  `Version 0.4.0-day6`, tabel totals 0/0/0/0, `No open bounties
  yet`) ✅; gnoweb
  `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/bugtavern`
  → **HTTP 200**, 62.752 byte, memuat `BugTavern — Bug Bounty
  Keamanan untuk Realm Gno`, `0.4.0-day6`, `How it works`,
  `Open bounties` ✅.

### `vault` LIVE ✅

- **TX hash:** `h78alYHuPN/pl8Wj82piwuvPWzNAl7NcZfRxFeisYVE=`,
  height 1464491, submit 01:52:12 UTC; **gas used 8.966.066**
  (gas-wanted 20.000.000, fee 70.000 ugnot), source 2.275 byte,
  max-deposit 1.000.000 ugnot.
- **`qpkgmeta_json`:** `live`, terkonfirmasi 01:53:02 UTC —
  **deploy→live 50 detik**.
- Verifikasi live: `qeval vault.BalanceOf(sponsor)` = `(0 int64)`
  (belum ada deposit — benar); `qrender` menjawab
  `NoRenderDeclError` (vault memang tidak punya fungsi `Render`,
  sesuai desain); gnoweb
  `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault`
  → **HTTP 200**, judul `vault · realm by g1ss...793m - gno.land`.

### `vaultfixed` LIVE ✅

- **TX hash:** `0/CS34lHxntGgHcNMkJSkf2KciPspJvDhQkVNteKVyE=`,
  height 1464505, submit 01:53:03 UTC; **gas used 8.918.134**
  (gas-wanted 20.000.000, fee 70.000 ugnot), source 1.810 byte,
  max-deposit 1.000.000 ugnot.
- **`qpkgmeta_json`:** `live`, terkonfirmasi 01:53:51 UTC —
  **deploy→live 48 detik**.
- Verifikasi live: `qrender` sama `NoRenderDeclError` (tidak ada
  `Render`, sesuai desain); gnoweb `.../vaultfixed` → **HTTP 200**,
  judul `vaultfixed · realm by g1ss...793m - gno.land`.

### Biaya hari 8 (saldo sponsor `smoke-test`)

| Titik | Saldo (ugnot) |
|---|---|
| Awal hari 8 | 95.182.400 |
| Setelah addpkg `bugtavern` #1 (fee 300.000; deposit belum ditarik — inert) | 94.882.400 |
| Setelah addpkg `vault` (fee 70.000) | 94.812.400 |
| Setelah `vault` + `vaultfixed` live (deposit enable 932.800) | 93.809.600 |
| Setelah addpkg `bugtavern` #2 (fee 300.000 — inert lagi) | 93.509.600 |
| Setelah addpkg `bugtavern` #3 (fee 300.000) | 93.209.600 |
| Akhir — `bugtavern` live (deposit enable 8.640.600) | **84.569.000** |

Total terpakai hari 8: **10.613.400 ugnot (10,6134 GNOT)** —
fee 5 × (300.000 + 300.000 + 300.000 + 70.000 + 70.000) =
1.040.000 (fee yang ditarik = seluruh `-gas-fee` yang diminta,
bukan `gas-used/1000` — lihat deviasi 27) + deposit enable
`vault` + `vaultfixed` = 932.800 + deposit enable `bugtavern` =
8.640.600 (deposit = selisih storage realm × `StoragePrice`,
ditarik saat enable — bukan byte source × 100; deviasi 27).
Angka saldo di atas adalah hasil ukur langsung
`bank/balances`, bukan hitungan rumus. Saldo tersisa 84,569
GNOT — jauh lebih dari cukup untuk demo hari 9 (butuh ~15 GNOT)
plus deploy ulang bila perlu.

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok,
vaultfixed ok, bugtavern ok, tavernrules ok (67 tests)** — 97
tests total, tanpa perubahan kode hari ini (hanya
`scripts/deploy.sh` baru + README).

## Day 9 — full live demo on Onyx + video + final docs (28 Nov 2026, ~09:40–10:05 WIB)

### Two extra testnet keys ✅

`bt-hunter-onyx` → `g1xsclvl0cs870wz2ke842h8jqav07t7yx8uaq9a`,
`bt-arbiter-onyx` → `g12fqnh9rnas905yulatpup9m57cc5tswam8uz8z`
(throwaway keys; passwords via env only, never in the repo).
Each funded 2,000,000 ugnot from the sponsor: hunter tx
`e4uJ03yRm6HZ5+5JEUXEG0pLF/uOECeM3nyq3A1zU1w=` (height
1465342), arbiter tx
`d1ax7+r7t6in6PC5Uhqt8DrPZtON58zo+TUtlIqDiVE=` (height
1465343). Pre-demo balances: sponsor 80,469,000 · hunter
2,000,000 · arbiter 2,000,000 ugnot.

### `scripts/demo.sh` — DEMO OK, 65/65 on Onyx, first run ✅

Guard removed only after the preflight passed (three keys +
balances + all four packages `live` + `NextBountyID` /
`NextFindingID == 1`). Full log: `docs/demo-onyx-day9.log`.
No step failed; nothing was retried.

| Step | Result (ugnot unless noted) |
|---|---|
| Sponsor `Deposit` 5 GNOT to vault — tx `M1PPYKQFD8rts16OZFjZtKuubswajk0DbLxsi1ohSQA=`, h1465351, fee 66,900 | `BalanceOf(sponsor)` 0 → **5,000,000**; vault bank **5,000,000** ✅ |
| **PoC: hunter `Withdraw(sponsor, 5,000,000)`** — tx `WGr64XAzjHSBJ4gYr6ctxjTAPq01Jc+4SjBMdGVxmEg=`, h1465353, fee 50,000 | `BalanceOf(sponsor)` **0**; vault bank **0**; hunter 2,000,000 → 6,950,000 (**+4,950,000 net**) ✅ |
| Sponsor `CreateBounty("TavernVault audit", tiers 5/3/1/0.5 GNOT, arbiter)` + 9.5 GNOT — tx `BrlWmH9TdNM0SkCGLsiApcmR4BK93TVLoIHD3jZ8ozQ=`, h1465355, fee 481,700 | bounty **#1**; realm bank **9,500,000**; `GetTotals` locked 9,500,000 ✅ |
| Hunter commit — hash `7a752cbd818a139f131344cd02cdeab7d9c8b339ab3b8f363ddbd60e47837bc1` = sha256 of `1\|4\|Missing access control on Withdraw\|https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault\|tavern-vault-salt-2026` — tx `Ya8+zsjjDj1Odok3QieGbvCuUAuD6B51yDavWS2m5vs=`, h1465357, fee 311,600 → reveal tx `LKUBSbNa7yOBMoCxjRbZ0cJVa5ZooxVI3UW4VJ06Vx8=`, h1465358, fee 66,200 | status Committed (1) → **Revealed (2)** ✅ |
| Arbiter `Verdict(1, Accept, finalSeverity=4, "Confirmed: drains vault", 0)` — tx `3VqdH6mjbg6lh8zKvugP9hYkQHVA2jSr8myPWJrFM3Q=`, h1465360, fee 340,200 | **hunter +5,000,000 exactly**; **realm −5,000,000 exactly** (9,500,000 → 4,500,000); status **Accepted (3)**; totals locked 4,500,000 / paidOut 5,000,000; ledger `[payout 5,000,000, lock 9,500,000]` ✅ |
| Sponsor `MarkFixed(1)` — tx `U7zz3A6I/bl05IiGKWZziASwv2oeet53C8DJMIPWELw=`, h1465362, fee 50,300 | status **Disclosed (7)**; board + leaderboard show the finding + 5 GNOT ✅ |
| Closing pages (all HTTP 200 + content) | board, bounty/1, finding/1, hunter profile, leaderboard, ledger, help ✅ |

Balances after the demo: sponsor **65,370,100**; hunter
**11,572,200**; arbiter **1,659,800**; realm **4,500,000**;
vault **0**; `GetTotals() == (1, 1, 4500000, 5000000, 0)`.
Demo tx fees total 1,366,900 ugnot (1.3669 GNOT) + 100,000
funding fees. Full per-step table + narration script:
`docs/DEMO-SCRIPT.md`.

### Video ✅ (with honest limits)

`docs/bugtavern-demo-day9.mp4` — **212 s (3:32), 1280×720,
H.264, 2.4 MB**, all 6 shots of §9.3 covered. What it is:
13 stills (live page content re-typeset from `qrender`,
verbatim terminal slides, verbatim vault code, architecture
diagram, closing card) with English caption bars carrying the
narration. What it is **not**: there is **no voice-over** (no
TTS reachable from this VM — `edge-tts` fails SSL through the
egress proxy; `espeak-ng` install needed an approval that
timed out and was not retried) and **no browser recording**
(Playwright cannot navigate externally here; saved gnoweb HTML
renders only an unstyled shell offline). Day-10 polish item:
re-record with a human voice-over. Working files:
`~/workspace/gnome-tavern/video/` (`build_slides.py`,
`shot.mjs`, `slides-manifest.json`, `raw/`, `shots/`).

### Final docs ✅

- `docs/THREAT-MODEL.md` — design §7 in full, as a repo
  document, plus what the live demo proved (and what it did
  not — timeouts, dispute, duplicate, double-payout refusal
  are filetest/unit-test verified, not Onyx transactions).
- `docs/DEMO-SCRIPT.md` — §9.3/§9.4 narration script with the
  real tx hashes, heights and live URLs, plus production notes.
- This README — day-9 results, costs, deviations 29–31.

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok,
vaultfixed ok, bugtavern ok, tavernrules ok (67 tests)** — 97
tests total, tanpa perubahan kode hari ini (hanya
`scripts/demo.sh` + `docs/` + video).

## Day 10 — final security re-review + bounty #2 for judges + submit package (29 Nov 2026, ~10:04–10:30 WIB)

### Final security re-review — design §7 checklist T1–T15 ✅

Re-checked against the FINAL code + live Onyx state (height
~1465785). Result per threat:

| # | Verdict | Evidence |
|---|---|---|
| T1 escrow theft | ✅ HANDLED | `SendCoins` appears exactly once in the realm (`executePayout`, `bugtavern.gno:190`); public mutators enumerated (Create/TopUp/Commit/Reveal/Verdict/SponsorVerdict/Dispute/Claim/Cancel/Close/MarkFixed) — only doVerdict, ClaimPayout, Cancel, Close call it, always after a final-state move. `tavernrules` never touches a banker. `vault`/`vaultfixed` have their own `SendCoins` by design (demo realms). |
| T2 double payout | ✅ HANDLED, live-proven | `paidTiers` bitmask on bounty #1 is **8** live (= Critical bit) after exactly one Critical payout; `RecordPayout` is the single choke point (panics on a paid tier); `doAccept`/`ClaimPayout` check `TierPaid` before mutating. Second Accept refused (filetest `z_6` + gnodev negative day 5). |
| T3 front-running | ✅ HANDLED | Commit-reveal live day 9 (hash `7a752cbd…37bc1`, h1465357 → reveal h1465358); hash-squat blocked incl. after Accept/Reject (deviations 11/14). |
| T4 corrupt arbiter | ✅ HANDLED + residual | Non-arbiter verdict panics; verdicts + reasons public; `ArbiterStats` live. Arbiter–sponsor collusion remains unpreventable on-chain — documented residual. |
| T5 silent arbiter/sponsor | ✅ HANDLED (filetest) | Timeout ladder verified by filetest `z_4`/`z_5` + rules tests, not by a live Onyx tx (blocks advance per tx; honest limit, unchanged). |
| T6 corrupt sponsor | ✅ HANDLED + residual | Dispute 1x + public track record + timeout claim; final defence is reputation (documented). |
| T7 duplicate farming | ✅ HANDLED | First-valid-wins by `committedAt` + id tie-break (deviation 15); filetest `z_2`. |
| T8 storage griefing | ✅ HANDLED | Length/minimum limits tested (title 101, PoC 301/`http://` panic). |
| T9 Render injection | ✅ HANDLED + 2 new minor issues fixed (below) | `TestEveryCallerSuppliedStringIsEscaped` + golden `z_8`; live qrender probes: `bounty/999`, `finding/abc`, `hunter/xyz`, `hunter/g1AB`, `bounty/0`, `finding/0`, 500-char path → all "Not found", no panic. `hunter/g1invalid` renders an empty profile — `sanitize.BechString` is syntactic-only by design (no checksum check); harmless, same as any unknown valid-shaped address. |
| T10 reentrancy | ✅ HANDLED | No cross-realm call on the money path; CEI (final state before `SendCoins`). |
| T11 overflow | ✅ HANDLED | Checked math everywhere (`TopUp` checked-add incl.); boundary tests incl. MaxInt64. |
| T12 wrong denom / stray coins | ✅ HANDLED + noted residual | Exact-amount `==` check; `requireNoCoins` on all non-payment mutators; filetest `z_7`. Residual (unchanged, documented): a non-ugnot denom attached to `CreateBounty`/`TopUpBounty` alongside the exact ugnot amount would land untracked in the realm (self-harm only — the sender loses their own coins; same class as the documented stray-coin loss). |
| T13 identity spoofing | ✅ HANDLED | Identity only from `cur.Previous().Address()`; no address parameter is used for auth. |
| T14 coins in wrong function | ✅ HANDLED | `requireNoCoins` everywhere except Create/TopUp; filetest `z_7`. |
| T15 cannot upgrade | ✅ HANDLED (process) | Migration plan in README + help page; no upgrade attempted. |

**New issues found in this re-review: two, both Render-only,
both fixed + tested (no money path, no `tavernrules` API change):**

- **Deviation 32 — `parseUint` overflow (LOW, display-only).**
  `bounty/18446744073709551617` (2⁶⁴+1) wrapped silently to 1 and
  rendered Bounty #1 live (verified via qrender before the fix).
  `parseUint` now rejects overflow. Tests:
  `TestParseUintRejectsOverflow`, `TestRenderOverflowIDIsNotFound`
  (both fail on pre-fix code, pass after).
- **Deviation 33 — hunter pagination total capped at 50 (LOW,
  display-only).** `renderHunter` counted its total via
  `FindingsByHunter(addr, 0, 50)`, whose limit caps at 50 — a hunter
  with 61+ findings lost the "Next" link on page 3. Total is now
  counted over all findings. Test:
  `TestRenderHunterPaginationBeyond60` (fails pre-fix, passes after).
- **Live-vs-repo note:** the Onyx realm was deployed day 8 and runs
  the pre-fix Render; the fixes live in the repo source. Neither
  issue touches money and neither is visible in the demo (1 finding).
  A redeploy would need a new realm path (T15) and is NOT done for
  this submission — the live demo realm stays stable for judges.

### Bounty #2 — open for judges ✅ (live, verified)

Bounty #1 expires ~24 h after creation (deadline height 1489955),
so bounty #2 was created for judges: `CreateBounty("TavernVault
audit — open for judges", scope=vault, tiers 5/3/1/0.5 GNOT,
arbiter=bt-arbiter-onyx, deadlineBlocks=740000 ≈ 30 days)` +
9.5 GNOT. **TX `F1M7bqVeDa7iVpnaaQXa9qPgylAkUWUQrUOilgCry7A=`**,
height 1465785, cost 680,500 ugnot. Verified live:
`NextBountyID()` = 3; `GetBounty(2)` Open, poolLeft 9,500,000,
deadline 2205785; `GetTotals()` = (2, 1, 14,000,000, 5,000,000, 0);
realm bank 14,000,000 == locked; sponsor 55,189,600; gnoweb
`.../bugtavern:bounty/2` HTTP 200. Record:
`docs/bounty2-day10.log`. Bounty #1 left untouched until its own
deadline.

### Secret scrub ✅ (deviation 34)

Grep over the whole repo (tracked + untracked): the sponsor
passphrase appeared in 5 working-tree places (`scripts/demo.sh`,
`scripts/deploy.sh`, `scripts/local-flow.sh`, `README.md`) — all
redacted; passphrases now come ONLY from env vars
(`SPONSOR_PASS` / `KEY_PASS` / `HUNTER_KEY_PASS` /
`ARBITER_KEY_PASS`), and all three scripts abort (exit 1) when the
var is unset (verified); `local-flow.sh` still passes **68/68**
with `SPONSOR_PASS` set via env. Zero hits for the hunter/arbiter
passphrases, zero `gpub1`/mnemonic/private-key patterns, zero key
files (`*.key`, `keybase`, `.gnokey`, `*.pem`). `.gitignore`
covers `scripts/deploy-*.log` + video working files (`video/`,
`shots/`, `raw/`, `*.mov`, `*.wav`, `*.aup3`).
**Known limit (deviation 34): the passphrase still exists in git
history (committed days 4–7).** The key is throwaway testnet-only
(no real funds); history was NOT rewritten here — that decision
belongs to the submitter before the first GitHub push.

### Submit package ✅

`SUBMIT-CHECKLIST.md` (repo root, English): project description,
repo placeholder URL `https://github.com/lusiana27/bugtavern`
(parent creates it — not claimed live), video path, all four live
package URLs + all 8 realm pages, key demo tx hashes, 5-step judge
try-it guide, video notes (no voice-over), KYC note (winner =
Pejuang, KTP, 22 Dec). **All 11 Onyx URLs verified HTTP 200 via
curl on 29 Nov 2026.** The DoraHacks submission itself is done by
the owner, not the builder.

### Test — semua hijau ✅

`gno fmt -w && gno lint && gno test ./...` — **vault ok,
vaultfixed ok, bugtavern ok, tavernrules ok (67 tests)** — **100
tests total** (97 + 3 new day-10 tests), no failures.

## Demo vault (intentionally vulnerable)

`vault.Withdraw` checks the **victim's** balance but sends the coins
to the **caller** without checking `caller == victim` — anyone can
drain anyone's deposit. Severity: Critical. The fixed version
(`vaultfixed`) adds `if caller != victim { panic("not your deposit") }`
and pays the victim. The drain is proven twice: by the unit test
`TestWithdrawDrainsVictim` (attacker bank +5.000.000, victim
`BalanceOf` 0, vault bank 0 — real bank moves via
`testing.IssueCoins`) and end to end in `scripts/local-flow.sh`
(day 7) with real `gnodev` balances. The fixed vault refuses the
same call (`TestWithdrawByNonVictimPanics`: panic, victim balance
stays 5.000.000, attacker bank stays 0) and still lets the victim
withdraw their own deposit (`TestWithdrawByVictimSucceeds`).

## Deviations from the design doc (with reasons)

1. `runtime.CurrentRealm()` does not exist in gno v1.8.0 — use
   `unsafe.CurrentRealm()`, or better `cur.Address()` on the threaded
   realm parameter. (Design §5 assumed the `runtime` spelling.)
2. `banker.NewBanker` takes **two** arguments
   `(BankerType, realm)`, not one. (Design/research showed one arg.)
3. No `cur.IsCurrent()` guard at the top of crossing functions: the
   upstream gno `AGENTS.md` states it is always true there; the guard
   belongs on realm values passed as ordinary arguments. (Design §5
   asked for it on every mutator — corrected per upstream.)
4. `Bounty` gained `paidOut`, `refunded` and outcome counters, and
   `Finding` gained `reviewDeadline` and `severityFinal`: the design
   §4 structs omit them, but invariant §4.2 and §5.2/§5.3 need them.
5. `vault_fixed.gno` lives in its own directory/package
   (`vaultfixed`), not beside `vault.gno`: two `Deposit` definitions
   cannot compile in one package. It deploys as its own realm path.
6. `gnowork.toml` (empty) added at the repo root — required for
   `gno test ./...` to resolve local cross-package imports.
7. `Payout.Due()` follows the design (`Kind != PayoutNone`) and
   additionally requires a positive amount (day 3: a hand-built
   struct literal with a kind and a zero amount must never read as
   due); the constructor additionally requires a positive amount.
8. `FindingExpired` status added (value 8, after `FindingDisclosed`):
   design §4 lists 7 finding statuses with no expired state, but §6.2
   says a lapsed commit is "hangus (tetap tercatat, tidak bisa
   reveal)" and Cancel/Close must not be blocked forever by a lapsed
   commit. An explicit final `Expired` status makes expiry a real
   transition (`ExpireCommit`) and keeps the in-flight check purely
   status-based. `FindingStatus.Valid()` upper bound updated to match.
9. `Finding` gained `reviewDeadline`, `disputed`, `disputeReason`
   and `disputedAt` fields (design §4 struct omits them, but §5.2/§6.3 need
   `reviewDeadline` for the arbiter → sponsor → claim handoff, and
   the one-dispute rule needs a durable `disputed` flag — status
   alone cannot distinguish "Rejected, never disputed" from
   "Rejected after a spent dispute"; `disputedAt` starts the
   dispute timeout ladder, deviation 17).
10. `CancelBounty` / `CloseBounty` also refuse while a Rejected
    finding is still disputable at the current height (new
    `AnyDisputable` helper): cancelling first would strand the
    hunter's one dispute, since a re-verdict needs an Open bounty.
    Design §5.1 says "tanpa finding in-flight" — a disputable
    Rejected finding is treated as blocking for the same reason.
11. `CommitFinding` rejects a commit whose hash is already carried by
    a finding on the same bounty — any finding except an Expired one
    (design §7 T3 test row: copying another hunter's visible commit
    hash must not squat the finding). An Expired finding does not
    block a fresh commit of the same hash (the hunter re-commits,
    with a new salt in practice). Day-3 extension (deviation 14):
    day-2 code blocked only IN-FLIGHT findings, so a hash could be
    re-committed after Accept/Reject, when the salt is public.
12. The insufficient-pool check at Verdict level is defence-in-depth
    and unreachable while the tier-once rule (§5.6) holds: the pool
    always equals exactly the sum of the unpaid tiers, so `poolLeft
    >= tier price` always holds for an unpaid tier. It is tested
    directly on `RecordPayout` instead (`TestRecordPayoutInsufficientPoolPanics`).
13. **Tier-once is enforced by state, not by a caller-supplied list
    (day 3, HIGH).** Day-2 code enforced §5.6 only via
    `TierAlreadyPaid(others)`: a realm passing `nil`/empty `others`
    could pay the same tier twice — proven by a second Low accept
    (500k against a 9M pool; the pool check does not catch cheap
    tiers). `Bounty` now carries a `paidTiers` bitmask
    (`TierPaid(sev)`), and `RecordPayout(to, sev, amount)` — new
    signature — panics on an already-paid tier and sets the flag at
    the single choke point where hunter money moves. `doAccept` /
    `ClaimPayout` check `TierPaid` before mutating (a failed move
    must leave the finding untouched — the flag check inside
    `RecordPayout` alone fired after the finding was already marked
    Accepted). `TierAlreadyPaid(others)` stays as defence-in-depth.
14. **Commit-hash block extended to decided findings (day 3,
    MEDIUM).** Same root cause family as 13: the day-2 live-hash
    check let anyone re-commit an identical hash after the original
    was Accepted/Rejected, when the reveal made the salt public —
    and, if the arbiter corrected the tier, the copycat could be
    paid for the same bug a second time at a different tier. Only
    `FindingExpired` no longer blocks a hash.
15. **Duplicate same-block tie-break (day 3, LOW).** Two commits in
    the same block have equal `committedAt`, so the day-2
    strict-earlier check made a same-block duplicate unmarkable
    (neither Duplicate — panic — nor Accept — tier already paid).
    An original with equal `committedAt` but a LOWER id is now a
    valid duplicate target (ids are assigned in commit order);
    equal height with a HIGHER id still panics.
16. **Self-payment barred (day 3, MEDIUM).** Nothing stopped an
    arbiter who is also the hunter (or a sponsor who is also the
    hunter) from verdicting Accept on their own finding and paying
    themselves from the sponsor's pool. `doAccept` now panics when
    the decider == the hunter. The money path only: Duplicate/Reject
    pay nothing. `ClaimPayout` is unaffected — the hunter claiming
    their own finding after double silence is the designed backstop.
17. **Disputed findings get the timeout ladder (day 3, HIGH — design
    gap).** The design (§6.3) gives NO window for a dispute
    re-verdict: `SponsorVerdict` / `ClaimPayout` required Revealed,
    so a silent arbiter after a dispute stuck the finding — and the
    bounty, since Close/Cancel are blocked by in-flight Disputed
    findings — forever, pool locked forever. The Revealed ladder now
    mirrors from the dispute height (`disputedAt`): arbiter
    re-verdict by disputedAt + ReviewWindow, sponsor verdict by a
    further SponsorWindow, hunter claim after that
    (`DisputeReviewDeadlineAt` / `DisputeClaimableAfter`).
    `SponsorVerdict` / `ClaimPayout` accept Disputed findings in
    their windows; the rest of the design is unchanged.
18. `Payout.Due()` requires `Amount > 0` (day 3, LOW): a hand-built
    `Payout{Kind: PayHunter, Amount: 0}` literal previously read as
    due. `NewPayout` already refused non-positive amounts.
19. Negative heights rejected at construction (day 3, LOW):
    `ValidateNewBounty` / `ValidateNewFinding` refuse
    `createdAt` / `committedAt < 0` (chain heights never go below 0).
20. **Glue Verdict/SponsorVerdict tidak mengekspos koreksi severity
    arbiter (day 5) — RESOLVED day 6, commit `014e68b`.** Rules
    `ApplyVerdict`/`SponsorVerdict` menerima `finalSeverity` (desain
    §5.3), dan glue hari 6 menambah parameter `finalSeverity uint8`
    ke `Verdict`/`SponsorVerdict` — harga ikut tier final.
    `TestVerdictSeverityCorrection`: Critical→High dibayar 3.000.000
    ugnot, Low→Medium (via `SponsorVerdict`) dibayar 1.000.000 ugnot.
    `ClaimPayout` tetap membayar tier klaim (tidak ada yang
    mengoreksi di sana).
21. **`ui.Podium` tidak tersedia di toolchain gno v1.8.0 (day 6).**
    Desain §8.5 meminta `ui.Podium` untuk 3 besar leaderboard (pola
    kingofdice), tapi grep atas checkout `gnolang/gno` v1.8.0 +
    paket yang terunduh tidak menemukan `Podium` di mana pun — tidak
    ada paket `ui` yang bisa diimpor. Leaderboard memakai tabel
    biasa untuk semua peringkat; bukan blocker, dan tidak mengubah
    data atau peringkat.
22. **Struktur ledger tidak dirinci desain (day 6).** Desain §5.5/§8.6
    hanya menyebut `GetLedger()` dan kolom yang ditampilkan
    (height/bounty/finding/jenis/penerima/jumlah/catatan). Dipilih
    struktur sederhana: `LedgerEntry{Height, BountyID, FindingID,
    Kind ("lock"|"payout"|"refund"), To, Amount, Note}` di avl state
    (`ledger/<id>`), append-only, satu entri per move uang, dicatat
    setelah koin bergerak; `GetLedger(offset, limit int)` paginasi
    seperti getter lain (desain tidak menetapkan signature-nya).
23. **Scope bounty dirender via `escCell`, bukan `escBlock` (day 6).**
    `sanitize.Block` sengaja mempertahankan inline link `[x](y)`
    (terdokumentasi di paketnya) — scope yang lewat `Block` akan
    membiarkan link hidup dari payload pengguna, dan uji
    `TestEveryCallerSuppliedStringIsEscaped` menuntut tidak ada
    markup hidup di output Render. Jadi semua string pengguna di
    Render memakai slot inline/sel (`escInline`/`escCell`); `escBlock`
    tetap tersedia untuk prosa bila suatu saat dibutuhkan, dengan
    catatan ini.
24. **Halaman bounty me-render label dan nilai sebagai sel tabel
    HTML terpisah (day 7).** `renderBounty` menulis
    `| Pool left | 4.5 GNOT |`; gnoweb mengubahnya menjadi dua sel
    `<td>` — string utuh `Pool left 4.5 GNOT` tidak pernah muncul di
    HTML. Tabel verifikasi day 6 yang mengklaim cuplikan itu
    (bounty/1) dikoreksi: `local-flow.sh` kini memeriksa label dan
    nilai sebagai dua grep terpisah. Bukan perubahan kode Render.
25. **`gnokey maketx call` mencetak receipt lengkap, bukan hanya
    `OK!` (day 7).** Catatan day 5/6 ("gnokey hanya mencetak `OK!`,
    hash tidak tertangkap") tidak terulang di run day 7: output
    lengkap memuat `GAS USED`, `TOTAL TX COST`, dan `TX HASH`
    (kecuali `Withdraw`, yang tidak menampilkan baris biaya —
    totalnya = `-gas-fee` 50.000 ugnot). Semua hash tx kini tercatat
    di output `local-flow.sh`. Penyebab perbedaan day 5/6 tidak
    diketahui (kemungkinan output terpotong saat itu) — dicatat
    sebagai koreksi, bukan sebagai kepastian.
26. **gpao bisa menahan SATU paket sementara paket lain yang
    disubmit sesudahnya langsung disetujui (day 8).** `bugtavern`
    (tx 01:41 UTC) masih `inert` 14+ menit, sementara `vault` dan
    `vaultfixed` (tx 01:52–01:53 UTC) live dalam ~50 detik —
    padahal ketiganya dari key yang sama dan `bugtavern` tidak
    punya import yang belum live. Asumsi lama "gpao menyetujui
    semua paket ≤90 detik" (smoke test + day 4) SALAH untuk paket
    besar: kemungkinan besar verifikasi `bugtavern` (64 KB +
    3 import chain) melebihi budget gpao dan masuk antrean
    tawar-ulang 10-menitan (maks 3x), atau daemon gpao sempat
    restart dengan `--start-height` di atas blok submit. Tidak ada
    sinyal dari luar (status API gpao menjawab 404) — satu-satunya
    bukti adalah `qpkgmeta_json`. Rencana: pantau tiap jendela
    tawar-ulang; bila mentok > 48 jam, tanya di Discord Gno
    (design §10 R2). Deploy ulang tidak membantu dan tidak
    dilakukan.
27. **Deposit storage yang ditarik saat enable TIDAK sama dengan
    rumus `bytes × 100` (day 8) — dan alasannya kini diketahui dari
    kode chain.** Fakta ukur: `vault` + `vaultfixed` gabungan
    932.800 ugnot; day 4: `tavernrules` 4.408.000 − fee 200.000 =
    4.208.000. Penjelasan dari `gno-src/gno.land/pkg/sdk/vm/
    keeper.go` (v1.8.0): (a) di bawah policy `inert`, `AddPackage`
    hanya memarkir paket (`inert_pkg:<path>`) dan RETURN AWAL —
    `processStorageDeposit` tidak berjalan saat submit; deposit
    baru ditarik di `MsgEnablePackage` gpao, dari akun creator;
    (b) deposit = **selisih storage realm (byte objek di store) ×
    `StoragePrice`** (param chain), BUKAN byte file source —
    jadi rumus `bytes-source × 100` memang tidak berlaku;
    (c) fee gas yang ditarik = **SELURUH `-gas-fee` yang diminta**
    (70.000/70.000/300.000 persis di saldo pasca-tx), BUKAN
    `gas-used/1000` seperti diasumsikan day 4/7. Koreksi atas
    catatan day 4: fee `tavernrules` adalah 200.000 penuh (bukan
    ~167.343), depositnya 4.208.000. `scripts/deploy.sh` tetap
    memakai rumus lama hanya untuk `-max-deposit` (batas atas,
    bukan tagihan) — aman, tapi estimasi biaya deploy berikutnya
    harus memakai ukur langsung, bukan rumus.
28. **`gnokey maketx addpkg` mengunggah SEMUA file di pkgdir,
    termasuk `*_test.gno` dan `filetests/` — dan plafon
    max-deposit yang terlalu kecil membuat gpao menahan enable
    tanpa pernah mengirim tx (day 8).** Bukti: tx addpkg
    `bugtavern` 147.500 byte untuk 64.150 byte source produksi
    (nama file test + filetest ada di byte tx); gas addpkg
    189,7M vs 87,3M setelah staging bersih (gas preprocess
    1.250/byte yang diunggah). Tagihan deposit enable paket
    bersih: 8.640.600 ugnot (86.406 byte storage) — di atas
    plafon 7.100.000 percobaan 1–2, sehingga simulasi enable
    gpao gagal dan (di versi gpao Onyx ini) enable tidak
    dikirim sama sekali: nol tx `m_enable_pkg` untuk bugtavern
    di blok 1464299–1464450 dan 1464989–1465140, padahal papan
    gpao mencatat `passed` dan paket lain di-enable ~11 blok
    setelah submit. Perbaikan permanen: `scripts/deploy.sh`
    kini deploy dari staging bersih (hanya `.gno` produksi +
    `gnomod.toml`) dan menerima `MAX_DEPOSIT_FLOOR` (dipakai
    20.000.000 untuk bugtavern). Pelajaran umum: max-deposit
    harus di atas deposit storage AKTUAL (storage realm ×
    100 ugnot, bukan byte source) — untuk paket realm sebesar
    ini, siapkan plafon ≥ 3× heuristik byte-source. **Tidak ada
    perubahan kode realm** — hanya cara deploy; API
    `tavernrules` tetap freeze.
29. **PoC URL demo live adalah halaman vault Onyx (day 9).**
    Desain §9.2 / `demo.sh` awal memakai placeholder
    `https://example.com/poc-vault-withdraw`; repo GitHub
    `lusiana27/bugtavern` belum publik saat demo (404 pada
    28 Nov), jadi tidak ada blob URL. Dipakai URL asli
    `https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault`
    (89 karakter, dalam batas 300). Bila repo sudah publik
    sebelum submit, PoC URL bounty berikutnya bisa memakai
    blob README/THREAT-MODEL — bounty #1 ini tetap memakai
    URL vault.
30. **Video hari 9 tanpa voice-over dan tanpa rekaman browser
    (day 9).** Tidak ada TTS yang bisa dijangkau dari VM ini
    (`edge-tts` gagal SSL lewat egress proxy; instalasi
    `espeak-ng` lewat apt butuh approval yang timed out dan
    tidak dicoba ulang) dan Playwright tidak bisa navigasi
    eksternal (halaman gnoweb tersimpan pun hanya me-render
    shell tanpa gaya secara offline). Slide halaman adalah
    re-typeset dari markdown live (`gnokey query vm/qrender`,
    nilai/angka/hash sama persis — hanya chrome/gaya halaman
    yang dibuat ulang); slide terminal verbatim dari log demo;
    narasi Inggris tampil sebagai caption bar. Bukan rekaman
    layar — dan tidak diklaim sebagai rekaman layar.
    Re-record dengan voice-over manusia adalah item poles
    hari 10.
31. **Biaya demo live terukur (day 9, bukan estimasi).**
    Fee tx demo 1.366.900 ugnot + fee funding 100.000 ugnot;
    rincian per tx di "Day 9" di atas. Fee yang ditarik =
    seluruh `-gas-fee` yang diminta (deviasi 27), jadi biaya
    demo = jumlah `-gas-fee` semua tx demo, bukan
    `gas-used/1000`.
32. **`parseUint` membungkus id yang overflow (day 10, LOW,
    display-only — diperbaiki).** `Render("bounty/18446744073709551617")`
    (2⁶⁴+1) me-render Bounty #1 di Onyx karena `n = n*10 + digit`
    membungkus diam-diam di uint64. `parseUint` kini menolak
    overflow (cek `n > (maxUint64-d)/10`); `splitPath` memakai
    `parseUint` yang sama, jadi `?page=` overflow ikut tertutup.
    Test `TestParseUintRejectsOverflow` +
    `TestRenderOverflowIDIsNotFound` (gagal di kode lama, lolos
    sesudah perbaikan). Tidak ada jalur uang yang tersentuh;
    realm live (deploy day 8) masih memakai Render lama — lihat
    catatan live-vs-repo di "Day 10".
33. **Total paginasi hunter terpotong di 50 (day 10, LOW,
    display-only — diperbaiki).** `renderHunter` menghitung total
    lewat `FindingsByHunter(addr, 0, 50)` yang limit-nya di-clamp
    ke 50 — hunter dengan 61+ finding kehilangan link "Next" di
    halaman 3 (finding 61+ tidak terjangkau). Total kini dihitung
    langsung atas semua finding. Test
    `TestRenderHunterPaginationBeyond60` (gagal di kode lama,
    lolos sesudah perbaikan). Sama seperti 32: hanya repo yang
    diperbaiki, realm live tetap versi day 8.
34. **Passphrase sponsor pernah ter-commit di working tree
    (day 10 — scrub).** Lima kemunculan di `scripts/*.sh` + README
    (hari 4–7) sudah di-redact; passphrase kini HANYA dari env var
    (`SPONSOR_PASS`/`KEY_PASS`/`HUNTER_KEY_PASS`/`ARBITER_KEY_PASS`)
    dan ketiga skrip abort (exit 1) bila var tidak di-set.
    **Tapi passphrase itu masih ada di git history** (commit hari
    4–7). Key-nya throwaway testnet-only (tanpa dana sungguhan);
    history TIDAK di-rewrite di sini — keputusan rewrite sebelum
    push pertama ke GitHub ada di tangan submitter. Grep day 10:
    0 hit passphrase hunter/arbiter, 0 pola `gpub1`/mnemonic/
    private-key, 0 file key di repo.

## What is NOT guaranteed

- Arbiter–sponsor collusion cannot be prevented on-chain (public
  verdicts + track records are the defence).
- Finding contents become public at reveal — commit-reveal protects
  **attribution and ordering**, not eternal secrecy.
- Severity judgement is human; the code only enforces the money.

## Build plan (design §10)

| Day | Work |
|---|---|
| 1 | Gates + repo skeleton + `tavernrules` types ✅ (this README) |
| 2 | `tavernrules`: bounty/finding state machine + tests ✅ |
| 3 | Payout math, tier pricing, invariants, duplicate logic, deadlines — **done as part of day 2** (see deviations 8–12); day 3 is buffer for hardening/review before the day-4 freeze — **done: adversarial review, 7 fixes (deviations 13–19), 14 new tests, fuzz 3 seeds × 1000 steps** ✅ |
| 4 | **Freeze rules API → deploy `tavernrules` to Onyx** (gpao watch); realm glue: state, `CreateBounty`/`TopUpBounty` — **done 28 Nov (see "Day 4" below)** ✅ |
| 5 | Realm glue: Commit/Reveal, Verdict, SponsorVerdict, Dispute, ClaimPayout, Cancel/Close; filetests | **done 28 Nov (see "Day 5" below)** ✅ |
| 6 | `render.gno` + `escape.gno`: all pages, txlinks, pagination, sanitisation | **done 28 Nov (see "Day 6" below)** ✅ |
| 7 | Demo vault + `local-flow.sh` end to end in `gnodev` |
| 8 | Deploy to Onyx: `bugtavern` → `vault`; verify live | **done 28 Nov (see "Day 8" below)** — `bugtavern` + `vault` + `vaultfixed` SEMUA LIVE, verifikasi live lengkap (qeval/qrender/gnoweb); `bugtavern` butuh 3 percobaan (plafon max-deposit, deviasi 28) ✅ |
| 9 | Full live demo on Onyx + record video; README + threat model final | **done 28 Nov (see "Day 9" above)** — demo 65/65 on Onyx first run, video 212 s (no voice-over, caption bars), THREAT-MODEL.md + DEMO-SCRIPT.md + README final ✅ |
| 10 | Edit video + security re-review + **early submit to DoraHacks** | **done 29 Nov (see "Day 10" above)** — re-review T1–T15 (2 minor Render issues fixed + tested, deviations 32–33), bounty #2 live for judges (tx `F1M7bqVe…`), secret scrub (deviation 34), `SUBMIT-CHECKLIST.md` ready (11 URLs HTTP 200), 100 tests green. Submit DoraHacks-nya sendiri oleh owner (Pejuang). Video re-record dengan voice-over manusia tetap item poles (tidak blocker). |
| 11–18 | Buffer: gpao delays, fixes, re-deploy, re-record |

## License

MIT — see `LICENSE`.
