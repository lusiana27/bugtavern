#!/usr/bin/env bash
# demo.sh — BugTavern demo end-to-end (design §9.2) on ONYX TESTNET.
#
#   *** LIVE — first run on day 9 (28 Nov 2026). ***
#   Guard removed after preflight passed (see note at the guard site).
#   Keys bt-hunter-onyx / bt-arbiter-onyx created + funded 2 GNOT each
#   from the sponsor (tx e4uJ03yRm6HZ5+5JEUXEG0pLF/uOECeM3nyq3A1zU1w=,
#   d1ax7+r7t6in6PC5Uhqt8DrPZtON58zo+TUtlIqDiVE=).
#
# Same scenario as scripts/local-flow.sh (which is the tested local
# twin of this script: 68 assertions green on fresh gnodev), but:
#   - RPC is the Onyx proxy on 127.0.0.1:26657 (gnokey does not honour
#     the VM egress proxy, so -remote must point at the proxy),
#     chainid onyx-1, web https://onyx.testnets.gno.land.
#   - No gnodev is started: the realms must already be deployed + live
#     (preflight checks qpkgmeta_json for all four packages).
#   - Bounty/finding ids are read live (NextBountyID/NextFindingID)
#     instead of assuming 1: day-8 verification may already have
#     created a bounty on the Onyx realm.
#   - Balances are asserted as deltas where the caller pays gas
#     (drain) and exact where the caller does not (verdict payout).
#
# Keys (throwaway testnet keys only — never a Pejuang wallet):
#   - smoke-test (sponsor/deployer, exists; Onyx balance ~95.18 GNOT
#     after the day-4 tavernrules deploy)
#   - bt-hunter-onyx (hunter/attacker) — CREATE ON DAY 9, do not exist yet
#   - bt-arbiter-onyx (arbiter)        — CREATE ON DAY 9, do not exist yet
#   Create them with `gnokey add --insecure-password-stdin <name>` and
#   fund each from the Onyx faucet (needs >= 1 GNOT for gas; sponsor
#   needs >= 15 GNOT: 5 deposit + 9.5 bounty + gas). Then export the
#   two passwords before running:
#     export HUNTER_KEY_PASS='...' ARBITER_KEY_PASS='...'
#   The sponsor passphrase is likewise NEVER committed: export it too:
#     export SPONSOR_PASS='...'
#   (empty string is allowed — export the variable with an empty value —
#   but an UNSET variable aborts the preflight.)
#
# Gas (lesson from day 4: addpkg gas scales with source size, and
# CreateBounty simulates at ~9.2M gas locally): every call here uses
# --gas-wanted 20000000 --gas-fee 50000ugnot. The day-5 values
# (--gas-wanted 2000000, fee 10000ugnot) FAIL on CreateBounty
# (out-of-gas / InsufficientFeeError) — do not "optimise" them down.
#
# Usage (day 9 only):  ./scripts/demo.sh

set -u
export PATH="$HOME/.local/bin:$HOME/.foundry/bin:$HOME/sdk/go/bin:$HOME/go/bin:$HOME/.gno/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export GNOROOT="${GNOROOT:-$REPO_ROOT/../gno-src}"

# --- DRAFT guard REMOVED on day 9 (28 Nov 2026) -------------------------
# Preflight verified before removal: sponsor 80,469,000 ugnot,
# hunter 2,000,000, arbiter 2,000,000 (funded h1465342/h1465343),
# all four packages qpkgmeta_json == "live", NextBountyID/NextFindingID == 1.
# (Guard text kept as a comment so the history of the gate stays visible.)

# --- Endpoints / chain (Onyx) -------------------------------------------
RPC="http://127.0.0.1:26657"   # curl-transport proxy to Onyx RPC
WEB="https://onyx.testnets.gno.land"
CHAINID="onyx-1"
GAS=(-gas-fee 50000ugnot -gas-wanted 20000000)

# --- Roles ---------------------------------------------------------------
SPONSOR_KEY="smoke-test"
HUNTER_KEY="bt-hunter-onyx"    # CREATE ON DAY 9
ARBITER_KEY="bt-arbiter-onyx"   # CREATE ON DAY 9
SPONSOR_PASS="${SPONSOR_PASS:-__UNSET__}"   # throwaway testnet key only; NEVER commit the value
HUNTER_PASS="${HUNTER_KEY_PASS:-__UNSET__}"
ARBITER_PASS="${ARBITER_KEY_PASS:-__UNSET__}"

DEPLOYER="g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m"
VAULT="gno.land/r/$DEPLOYER/vault"
VAULTFIXED="gno.land/r/$DEPLOYER/vaultfixed"
TAVERN="gno.land/r/$DEPLOYER/bugtavern"
RULES="gno.land/p/$DEPLOYER/tavernrules"
VAULT_ADDR="g142t5gfpz4mh92qgmmgj9p7x8tercxhn89vf34m"
TAVERN_ADDR="g1mk6rln78256mq2n0j6spfcp6qluymvskgqzadr"

TITLE="Missing access control on Withdraw"
# Day 9 (live): real Onyx vault page — the GitHub repo is not public yet
# (github.com/lusiana27/bugtavern -> 404 on 28 Nov), so no blob URL exists.
POC_URL="https://onyx.testnets.gno.land/r/g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m/vault"
SALT="tavern-vault-salt-2026"
SCOPE="$VAULT"

FAILS=0
PASSES=0
LAST_TX="$(mktemp /tmp/bugtavern-demo-tx-XXXXXX.out)"

step() { printf '\n== STEP %s: %s\n' "$1" "$2"; }

check_eq() {
	if [ "$2" = "$3" ]; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: expected %s, actual %s\n' "$1" "$2" "$3"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: expected %s, actual %s\n' "$1" "$2" "$3"
	fi
}

check_range() {
	if [ "$4" -ge "$2" ] && [ "$4" -le "$3" ]; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: expected %s..%s, actual %s\n' "$1" "$2" "$3" "$4"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: expected %s..%s, actual %s\n' "$1" "$2" "$3" "$4"
	fi
}

check_contains() {
	if printf '%s' "$3" | grep -qF "$2"; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: contains %s\n' "$1" "$2"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: missing %s\n' "$1" "$2"
	fi
}

# key_addr NAME -> bech32 address from `gnokey list`, or empty.
key_addr() {
	gnokey list 2>/dev/null | grep -E "^[0-9]+\. $1 " \
		| sed 's/.*addr: \([a-z0-9]*\).*/\1/' | head -1
}

bank_of() {
	local out n
	out="$(gnokey query bank/balances/"$1" -remote "$RPC" 2>&1)"
	n="$(printf '%s' "$out" | sed -n 's/^data: "\(.*\)ugnot"$/\1/p')"
	[ -z "$n" ] && n=0
	printf '%s' "$n"
}

qeval_raw() {
	gnokey query vm/qeval -remote "$RPC" --data "$1" 2>&1 | grep '^data: ' || true
}

qeval_num() {
	qeval_raw "$1" | sed -n 's/^data: ([^0-9]*\([0-9][0-9]*\).*/\1/p'
}

totals_field() {
	qeval_raw "$TAVERN.GetTotals()" \
		| sed 's/^data: (struct{//; s/}.*//; s/ int64//g; s/ int//g' \
		| grep -oE '[0-9]+' | sed -n "${1}p"
}

CALL_EXTRA=()
call_tx() {
	local key="$1" pass="$2" pkg="$3" fn="$4"
	shift 4
	local args=()
	for a in "$@"; do args+=(-args "$a"); done
	printf '%s\n' "$pass" | gnokey maketx call \
		-pkgpath "$pkg" -func "$fn" "${args[@]}" "${CALL_EXTRA[@]}" \
		"${GAS[@]}" -chainid "$CHAINID" -remote "$RPC" \
		--insecure-password-stdin "$key" >"$LAST_TX" 2>&1
	CALL_EXTRA=()
	if grep -q '^OK!$' "$LAST_TX"; then
		local cost txhash
		txhash="$(grep '^TX HASH:' "$LAST_TX" | sed 's/^TX HASH: *//')"
		cost="$(grep '^TOTAL TX COST:' "$LAST_TX" | sed 's/^TOTAL TX COST: *//')"
		if [ -n "$cost" ]; then printf '  tx %s | %s\n' "$txhash" "$cost";
		else printf '  tx %s\n' "$txhash"; fi
		return 0
	fi
	FAILS=$((FAILS + 1))
	printf '  [FAIL] maketx call %s.%s did not return OK!:\n' "$pkg" "$fn"
	sed 's/^/    /' "$LAST_TX"
	return 1
}

page_check() {
	local label="$1" url="$2"
	shift 2
	local body code
	body="$(curl -s "$url")"
	code="$(curl -s -o /dev/null -w '%{http_code}' "$url")"
	check_eq "$label HTTP status" "200" "$code"
	for needle in "$@"; do
		check_contains "$label contains [$needle]" "$needle" "$body"
	done
}

# --- Preflight: keys, faucet, realms live -------------------------------
step "0" "Preflight (keys, faucet, realms live on Onyx)"
if [ "$SPONSOR_PASS" = "__UNSET__" ] || [ "$HUNTER_PASS" = "__UNSET__" ] || [ "$ARBITER_PASS" = "__UNSET__" ]; then
	echo "  [FAIL] export SPONSOR_PASS, HUNTER_KEY_PASS and ARBITER_KEY_PASS first (may be empty, must be set)."
	exit 1
fi
SPONSOR="$(key_addr "$SPONSOR_KEY")"
HUNTER="$(key_addr "$HUNTER_KEY")"
ARBITER="$(key_addr "$ARBITER_KEY")"
check_eq "sponsor key $SPONSOR_KEY resolves" "$DEPLOYER" "$SPONSOR"
if [ -z "$HUNTER" ]; then
	echo "  [FAIL] key $HUNTER_KEY not in keybase — create it on day 9 (gnokey add $HUNTER_KEY) and fund it."
	exit 1
fi
if [ -z "$ARBITER" ]; then
	echo "  [FAIL] key $ARBITER_KEY not in keybase — create it on day 9 (gnokey add $ARBITER_KEY) and fund it."
	exit 1
fi
echo "  hunter:  $HUNTER"
echo "  arbiter: $ARBITER"
SPONSOR_BAL="$(bank_of "$SPONSOR")"
HUNTER_BAL="$(bank_of "$HUNTER")"
ARBITER_BAL="$(bank_of "$ARBITER")"
echo "  faucet balances (ugnot): sponsor $SPONSOR_BAL, hunter $HUNTER_BAL, arbiter $ARBITER_BAL"
check_range "sponsor faucet balance (>= 15 GNOT: 5 deposit + 9.5 bounty + gas)" 15000000 100000000000 "$SPONSOR_BAL"
check_range "hunter faucet balance (>= 1 GNOT gas)" 1000000 100000000000 "$HUNTER_BAL"
check_range "arbiter faucet balance (>= 1 GNOT gas)" 1000000 100000000000 "$ARBITER_BAL"
for pkg in "$RULES" "$TAVERN" "$VAULT" "$VAULTFIXED"; do
	live="$(gnokey query vm/qpkgmeta_json --remote "$RPC" --data "$pkg" 2>&1)"
	check_contains "package live: $pkg" '"status":"live"' "$live"
done

# --- Step 1: sponsor deposits 5 GNOT into the vulnerable vault ---------
step "1" "Sponsor deposits 5 GNOT into vault (victim balance)"
check_eq "vault BalanceOf(sponsor) before deposit" "0" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
CALL_EXTRA=(-send 5000000ugnot)
call_tx "$SPONSOR_KEY" "$SPONSOR_PASS" "$VAULT" Deposit
check_eq "vault BalanceOf(sponsor) after deposit" "5000000" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
check_eq "vault bank balance after deposit" "5000000" "$(bank_of "$VAULT_ADDR")"

# --- Step 2: the PoC — hunter drains the vault --------------------------
step "2" "POC: hunter calls Withdraw(sponsor, 5 GNOT) on the VULNERABLE vault"
HUNTER_BEFORE="$(bank_of "$HUNTER")"
call_tx "$HUNTER_KEY" "$HUNTER_PASS" "$VAULT" Withdraw "$SPONSOR" 5000000
HUNTER_AFTER="$(bank_of "$HUNTER")"
HUNTER_DELTA=$((HUNTER_AFTER - HUNTER_BEFORE))
echo "  hunter bank: $HUNTER_BEFORE -> $HUNTER_AFTER (delta +$HUNTER_DELTA)"
check_eq "vault BalanceOf(sponsor) after drain" "0" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
check_eq "vault bank balance after drain" "0" "$(bank_of "$VAULT_ADDR")"
check_range "hunter net gain from drain (5 GNOT minus gas)" 4900000 5000000 "$HUNTER_DELTA"
echo "  >>> POC PROVEN ON ONYX: Withdraw(victim) paid the CALLER, victim balance is 0."

# --- Step 3: sponsor opens the bounty -----------------------------------
step "3" "Sponsor creates bounty (tiers 5/3/1/0.5 GNOT, arbiter) + 9.5 GNOT"
BOUNTY_ID="$(qeval_num "$TAVERN.NextBountyID()")"
echo "  next bounty id: $BOUNTY_ID"
CALL_EXTRA=(-send 9500000ugnot)
call_tx "$SPONSOR_KEY" "$SPONSOR_PASS" "$TAVERN" CreateBounty \
	"TavernVault audit" "$SCOPE" 5000000 3000000 1000000 500000 "$ARBITER" 24600
check_eq "bugtavern bank balance (locked pool)" "9500000" "$(bank_of "$TAVERN_ADDR")"
check_eq "GetTotals locked" "9500000" "$(totals_field 3)"

# --- Step 4: commit + reveal --------------------------------------------
step "4" "Hunter commits, then reveals the finding"
FINDING_ID="$(qeval_num "$TAVERN.NextFindingID()")"
echo "  next finding id: $FINDING_ID"
COMMIT_INPUT="$BOUNTY_ID|4|$TITLE|$POC_URL|$SALT"
COMMIT_HASH="$(printf '%s' "$COMMIT_INPUT" | sha256sum | cut -d' ' -f1)"
echo "  commit input: $COMMIT_INPUT"
echo "  commit hash:  $COMMIT_HASH"
call_tx "$HUNTER_KEY" "$HUNTER_PASS" "$TAVERN" CommitFinding "$BOUNTY_ID" "$COMMIT_HASH" 4
check_eq "finding status after commit (1=Committed)" "1" \
	"$(qeval_num "$TAVERN.GetFinding($FINDING_ID).Status()")"
call_tx "$HUNTER_KEY" "$HUNTER_PASS" "$TAVERN" RevealFinding "$FINDING_ID" "$TITLE" "$POC_URL" "$SALT"
check_eq "finding status after reveal (2=Revealed)" "2" \
	"$(qeval_num "$TAVERN.GetFinding($FINDING_ID).Status()")"

# --- Step 5: arbiter verdict — 5 GNOT payout ----------------------------
step "5" "Arbiter accepts at Critical — 5 GNOT payout to hunter"
HUNTER_BEFORE="$(bank_of "$HUNTER")"
REALM_BEFORE="$(bank_of "$TAVERN_ADDR")"
call_tx "$ARBITER_KEY" "$ARBITER_PASS" "$TAVERN" Verdict "$FINDING_ID" 1 4 "Confirmed: drains vault" 0
HUNTER_AFTER="$(bank_of "$HUNTER")"
REALM_AFTER="$(bank_of "$TAVERN_ADDR")"
check_eq "hunter gain from verdict (exact, arbiter pays gas)" "5000000" \
	"$((HUNTER_AFTER - HUNTER_BEFORE))"
check_eq "realm loss from verdict (exact)" "5000000" \
	"$((REALM_BEFORE - REALM_AFTER))"
check_eq "realm bank after payout" "4500000" "$REALM_AFTER"
check_eq "finding status after verdict (3=Accepted)" "3" \
	"$(qeval_num "$TAVERN.GetFinding($FINDING_ID).Status()")"
check_eq "GetTotals locked after payout" "4500000" "$(totals_field 3)"
check_eq "GetTotals paidOut after payout" "5000000" "$(totals_field 4)"
LEDGER_RAW="$(qeval_raw "$TAVERN.GetLedger(0, 20)")"
check_contains "ledger has payout 5,000,000" "(5000000 int64)" "$LEDGER_RAW"
check_contains "ledger has lock 9,500,000" "(9500000 int64)" "$LEDGER_RAW"

# --- Step 6: fixed vault + MarkFixed -------------------------------------
step "6" "MarkFixed($BOUNTY_ID) after the vault fix is live"
call_tx "$SPONSOR_KEY" "$SPONSOR_PASS" "$TAVERN" MarkFixed "$BOUNTY_ID"
check_eq "finding status after MarkFixed (7=Disclosed)" "7" \
	"$(qeval_num "$TAVERN.GetFinding($FINDING_ID).Status()")"
page_check "board shows disclosed finding" "$WEB/r/$DEPLOYER/bugtavern" \
	"$TITLE" "5 GNOT"
page_check "leaderboard shows hunter + 5 GNOT" "$WEB/r/$DEPLOYER/bugtavern:leaderboard" \
	"Top hunters" "5 GNOT"

# --- Step 7: closing pages ----------------------------------------------
step "7" "Closing checks: board, bounty, finding, hunter, leaderboard, ledger, help"
page_check "board" "$WEB/r/$DEPLOYER/bugtavern" \
	"TavernVault audit" "$TITLE" "4.5" "Recently disclosed"
page_check "bounty detail" "$WEB/r/$DEPLOYER/bugtavern:bounty/$BOUNTY_ID" \
	"Bounty #$BOUNTY_ID" "Pool left" "4.5 GNOT" "Disclosed"
page_check "finding detail" "$WEB/r/$DEPLOYER/bugtavern:finding/$FINDING_ID" \
	"Finding #$FINDING_ID" "Disclosed" "5 GNOT" "Confirmed: drains vault"
page_check "hunter profile" "$WEB/r/$DEPLOYER/bugtavern:hunter/$HUNTER" \
	"Accepted" "5 GNOT" "$TITLE"
page_check "leaderboard" "$WEB/r/$DEPLOYER/bugtavern:leaderboard" \
	"Top hunters" "Top arbiters" "5 GNOT"
page_check "ledger" "$WEB/r/$DEPLOYER/bugtavern:ledger" \
	"payout" "verdict accepted" "9.5 GNOT" "lock"
page_check "help" "$WEB/r/$DEPLOYER/bugtavern:help" \
	"sha256sum" "CommitFinding" "Costs and limits"

# --- Summary -------------------------------------------------------------
printf '\n================ DEMO (ONYX) SUMMARY ================\n'
printf 'Assertions passed: %s\n' "$PASSES"
printf 'Assertions failed: %s\n' "$FAILS"
printf 'Bounty #%s, finding #%s, hunter earned 5,000,000 ugnot.\n' "$BOUNTY_ID" "$FINDING_ID"
printf '=====================================================\n'
if [ "$FAILS" -gt 0 ]; then
	echo "DEMO FAILED ($FAILS assertion(s))."
	exit 1
fi
echo "DEMO OK — all $PASSES assertions passed on Onyx."
exit 0
