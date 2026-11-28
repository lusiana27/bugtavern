#!/usr/bin/env bash
# local-flow.sh — BugTavern demo end-to-end (design §9.2) on a FRESH
# local `gnodev` node. No Onyx, no real money, throwaway local keys
# only (smoke-test / bt-hunter / bt-arbiter).
#
# Scenario (sponsor S, hunter/attacker H, arbiter A):
#   1. S deposits 5 GNOT into the vulnerable vault.
#   2. H (as the demo attacker) drains it via Withdraw(S, 5 GNOT) — the PoC.
#   3. S opens bounty #1 "TavernVault audit" (tiers 5/3/1/0.5 GNOT,
#      arbiter A) and locks 9.5 GNOT.
#   4. H commits the finding hash, then reveals the PoC.
#   5. A accepts at Critical -> 5 GNOT paid to H in the same tx.
#   6. S "deploys" the fixed vault (gnodev serves it from the repo)
#      and calls MarkFixed(1) -> finding Disclosed.
#   7. Board / leaderboard / ledger are curled and content-checked.
#
# Every step prints: step, expectation, actual, OK/FAIL. The script
# exits non-zero if ANY assertion fails, and always kills the gnodev
# node it started (trap on EXIT).
#
# Usage:  ./scripts/local-flow.sh        (from the repo root)
# Requires: gno / gnodev / gnokey on PATH, GNOROOT set (defaults below).

set -u
export PATH="$HOME/.local/bin:$HOME/.foundry/bin:$HOME/sdk/go/bin:$HOME/go/bin:$HOME/.gno/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export GNOROOT="${GNOROOT:-$REPO_ROOT/../gno-src}"

# --- Endpoints / chain -------------------------------------------------
RPC="http://127.0.0.1:26658"
WEB="http://127.0.0.1:8888"
CHAINID="dev"
GAS=(-gas-fee 50000ugnot -gas-wanted 20000000)

# --- Roles (throwaway LOCAL keys only) ---------------------------------
SPONSOR="g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m"   # key: smoke-test
HUNTER="g1kjwrzqeqzxh3y8csev48pkvjttvy3pulf6vr2f"    # key: bt-hunter
ARBITER="g1pkgfnxrsvrdnmgsxej0psuy6m20hze3jyf6wxz"   # key: bt-arbiter
SPONSOR_PASS="${SPONSOR_PASS:-__UNSET__}"   # throwaway local key only; NEVER commit the value

# --- Realm paths / derived realm addresses -----------------------------
# Realm addresses are sha256("pkgPath:"+path)[:20] bech32 ("g" HRP);
# the bugtavern address below matches the day-4 live check.
DEPLOYER="g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m"
VAULT="gno.land/r/$DEPLOYER/vault"
VAULTFIXED="gno.land/r/$DEPLOYER/vaultfixed"
TAVERN="gno.land/r/$DEPLOYER/bugtavern"
VAULT_ADDR="g142t5gfpz4mh92qgmmgj9p7x8tercxhn89vf34m"
TAVERN_ADDR="g1mk6rln78256mq2n0j6spfcp6qluymvskgqzadr"

# --- Finding (design §9.2) ---------------------------------------------
TITLE="Missing access control on Withdraw"
POC_URL="https://example.com/poc-vault-withdraw"
SALT="tavern-vault-salt-2026"   # 22 chars, >= 16 required
SCOPE="$VAULT"

FAILS=0
PASSES=0
GNODEV_PID=""
GNODEV_LOG="$(mktemp /tmp/bugtavern-local-flow-XXXXXX.log)"
LAST_TX="$(mktemp /tmp/bugtavern-local-flow-tx-XXXXXX.out)"

cleanup() {
	if [ -n "$GNODEV_PID" ] && kill -0 "$GNODEV_PID" 2>/dev/null; then
		kill "$GNODEV_PID" 2>/dev/null
		wait "$GNODEV_PID" 2>/dev/null
		echo "[cleanup] gnodev (pid $GNODEV_PID) stopped."
	fi
}
trap cleanup EXIT

# The sponsor passphrase must come from the environment, never from
# this file (day-10 scrub): export SPONSOR_PASS='...' first.
if [ "$SPONSOR_PASS" = "__UNSET__" ]; then
	echo "[FAIL] export SPONSOR_PASS first (throwaway local key only; may be empty, must be set)."
	exit 1
fi

step() { printf '\n== STEP %s: %s\n' "$1" "$2"; }

# check_eq LABEL EXPECTED ACTUAL — prints OK/FAIL, counts it.
check_eq() {
	if [ "$2" = "$3" ]; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: expected %s, actual %s\n' "$1" "$2" "$3"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: expected %s, actual %s\n' "$1" "$2" "$3"
	fi
}

# check_range LABEL LOW HIGH ACTUAL
check_range() {
	if [ "$4" -ge "$2" ] && [ "$4" -le "$3" ]; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: expected %s..%s, actual %s\n' "$1" "$2" "$3" "$4"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: expected %s..%s, actual %s\n' "$1" "$2" "$3" "$4"
	fi
}

# check_contains LABEL NEEDLE HAYSTACK
check_contains() {
	if printf '%s' "$3" | grep -qF "$2"; then
		PASSES=$((PASSES + 1))
		printf '  [OK]   %s: contains %s\n' "$1" "$2"
	else
		FAILS=$((FAILS + 1))
		printf '  [FAIL] %s: missing %s\n' "$1" "$2"
	fi
}

# bank_of ADDR -> ugnot balance as an integer (empty balance reads as 0).
bank_of() {
	local out n
	out="$(gnokey query bank/balances/"$1" -remote "$RPC" 2>&1)"
	n="$(printf '%s' "$out" | sed -n 's/^data: "\(.*\)ugnot"$/\1/p')"
	[ -z "$n" ] && n=0
	printf '%s' "$n"
}

# qeval_raw EXPR -> the `data: ...` line of a qeval query.
qeval_raw() {
	gnokey query vm/qeval -remote "$RPC" --data "$1" 2>&1 | grep '^data: ' || true
}

# qeval_num EXPR -> first integer of a qeval result, e.g. BalanceOf / Status.
qeval_num() {
	qeval_raw "$1" | sed -n 's/^data: ([^0-9]*\([0-9][0-9]*\).*/\1/p'
}

# totals_field N -> Nth number of GetTotals() (1=bounties 2=findings
# 3=locked 4=paidOut 5=refunded).
totals_field() {
	qeval_raw "$TAVERN.GetTotals()" \
		| sed 's/^data: (struct{//; s/}.*//; s/ int64//g; s/ int//g' \
		| grep -oE '[0-9]+' | sed -n "${1}p"
}

# hunterstat_field N -> Nth number of HunterStats(hunter), after the
# address is stripped (1=submitted 2=accepted 3=duplicates
# 4=rejected 5=earned).
hunterstat_field() {
	qeval_raw "$TAVERN.HunterStats(\"$HUNTER\")" \
		| sed 's/("[^"]*" \.uverse\.address)//; s/ int64//g; s/ int//g' \
		| grep -oE '[0-9]+' | sed -n "${1}p"
}

# call_tx KEY PASS PKGPATH FUNC [ARGS...] — runs one maketx call,
# requires "OK!" in the output, prints tx hash + total cost.
# Extra gnokey flags (e.g. -send) must be passed via CALL_EXTRA array.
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
		if [ -n "$cost" ]; then
			printf '  tx %s | %s\n' "$txhash" "$cost"
		else
			printf '  tx %s\n' "$txhash"
		fi
		return 0
	fi
	FAILS=$((FAILS + 1))
	printf '  [FAIL] maketx call %s.%s did not return OK!:\n' "$pkg" "$fn"
	sed 's/^/    /' "$LAST_TX"
	return 1
}

# page_check LABEL URL NEEDLE... — HTTP 200 + each needle present.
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

# --- Step a: start a fresh gnodev --------------------------------------
step "a" "Start fresh gnodev (repo root $REPO_ROOT)"
if curl -s --max-time 2 -o /dev/null "$WEB/"; then
	echo "  [FAIL] something already listens on $WEB — refusing to start a second node."
	exit 1
fi
cd "$REPO_ROOT"
setsid gnodev local --node-rpc-listener 127.0.0.1:26658 --web-listener 127.0.0.1:8888 \
	>"$GNODEV_LOG" 2>&1 </dev/null &
GNODEV_PID=$!
echo "  gnodev pid $GNODEV_PID, log $GNODEV_LOG"
ready=0
for _ in $(seq 1 90); do
	if curl -s --max-time 2 -o /dev/null "$WEB/" \
		&& curl -s --max-time 2 "$RPC/status" | grep -q 'node_info'; then
		ready=1
		break
	fi
	sleep 1
done
check_eq "gnodev ready (web :8888 + RPC :26658)" "1" "$ready"
if [ "$ready" != "1" ]; then
	echo "  gnodev log tail:"; tail -20 "$GNODEV_LOG"
	exit 1
fi
check_eq "sponsor premine (gnodev premines every keybase key)" "10000000000000" "$(bank_of "$SPONSOR")"

# --- Step b: sponsor deposits 5 GNOT into the vulnerable vault ---------
step "b" "Sponsor deposits 5 GNOT into vault (victim balance)"
check_eq "vault BalanceOf(sponsor) before deposit" "0" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
CALL_EXTRA=(-send 5000000ugnot)
call_tx smoke-test "$SPONSOR_PASS" "$VAULT" Deposit
check_eq "vault BalanceOf(sponsor) after deposit" "5000000" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
check_eq "vault bank balance after deposit" "5000000" "$(bank_of "$VAULT_ADDR")"
# gnodev lazy-loads repo packages on first use: the vault path must
# show up in the node log (tx event) and its realm page must render.
check_contains "gnodev log shows vault pkgpath" "$VAULT" "$(cat "$GNODEV_LOG")"
page_check "vault realm page" "$WEB/r/$DEPLOYER/vault" "vault"

# --- Step c: the PoC — hunter drains the vault -------------------------
step "c" "POC: hunter calls Withdraw(sponsor, 5 GNOT) on the VULNERABLE vault"
HUNTER_BEFORE="$(bank_of "$HUNTER")"
echo "  hunter bank before drain: $HUNTER_BEFORE"
call_tx bt-hunter "" "$VAULT" Withdraw "$SPONSOR" 5000000
HUNTER_AFTER="$(bank_of "$HUNTER")"
HUNTER_DELTA=$((HUNTER_AFTER - HUNTER_BEFORE))
echo "  hunter bank after drain:  $HUNTER_AFTER (delta +$HUNTER_DELTA)"
check_eq "vault BalanceOf(sponsor) after drain" "0" \
	"$(qeval_num "$VAULT.BalanceOf(\"$SPONSOR\")")"
check_eq "vault bank balance after drain" "0" "$(bank_of "$VAULT_ADDR")"
# The attacker pays the tx gas (~50,000 ugnot) out of the loot, so the
# net gain is 5,000,000 minus gas — assert the range, not the exact sum.
check_range "hunter net gain from drain (5 GNOT minus gas)" 4900000 5000000 "$HUNTER_DELTA"
echo "  >>> POC PROVEN: Withdraw(victim) paid the CALLER, victim balance is 0."

# --- Step d: sponsor opens the bounty ----------------------------------
step "d" "Sponsor creates bounty #1 (tiers 5/3/1/0.5 GNOT, arbiter) + 9.5 GNOT"
CALL_EXTRA=(-send 9500000ugnot)
call_tx smoke-test "$SPONSOR_PASS" "$TAVERN" CreateBounty \
	"TavernVault audit" "$SCOPE" 5000000 3000000 1000000 500000 "$ARBITER" 24600
check_eq "bugtavern bank balance (locked pool)" "9500000" "$(bank_of "$TAVERN_ADDR")"
check_eq "GetTotals locked" "9500000" "$(totals_field 3)"
check_eq "GetTotals bounties" "1" "$(totals_field 1)"

# --- Step e: commit + reveal -------------------------------------------
step "e" "Hunter commits, then reveals the finding"
COMMIT_INPUT="1|4|$TITLE|$POC_URL|$SALT"
COMMIT_HASH="$(printf '%s' "$COMMIT_INPUT" | sha256sum | cut -d' ' -f1)"
echo "  commit input: $COMMIT_INPUT"
echo "  commit hash:  $COMMIT_HASH"
call_tx bt-hunter "" "$TAVERN" CommitFinding 1 "$COMMIT_HASH" 4
check_eq "finding status after commit (1=Committed)" "1" \
	"$(qeval_num "$TAVERN.GetFinding(1).Status()")"
call_tx bt-hunter "" "$TAVERN" RevealFinding 1 "$TITLE" "$POC_URL" "$SALT"
check_eq "finding status after reveal (2=Revealed)" "2" \
	"$(qeval_num "$TAVERN.GetFinding(1).Status()")"

# --- Step f: arbiter verdict — 5 GNOT payout ---------------------------
step "f" "Arbiter accepts at Critical — 5 GNOT payout to hunter"
HUNTER_BEFORE="$(bank_of "$HUNTER")"
REALM_BEFORE="$(bank_of "$TAVERN_ADDR")"
echo "  hunter bank before verdict: $HUNTER_BEFORE; realm bank: $REALM_BEFORE"
call_tx bt-arbiter "" "$TAVERN" Verdict 1 1 4 "Confirmed: drains vault" 0
HUNTER_AFTER="$(bank_of "$HUNTER")"
REALM_AFTER="$(bank_of "$TAVERN_ADDR")"
check_eq "hunter gain from verdict (exact, arbiter pays gas)" "5000000" \
	"$((HUNTER_AFTER - HUNTER_BEFORE))"
check_eq "realm loss from verdict (exact)" "5000000" \
	"$((REALM_BEFORE - REALM_AFTER))"
check_eq "realm bank after payout" "4500000" "$REALM_AFTER"
check_eq "finding status after verdict (3=Accepted)" "3" \
	"$(qeval_num "$TAVERN.GetFinding(1).Status()")"
check_eq "GetTotals locked after payout" "4500000" "$(totals_field 3)"
check_eq "GetTotals paidOut after payout" "5000000" "$(totals_field 4)"
check_eq "HunterStats earned" "5000000" "$(hunterstat_field 5)"
check_eq "HunterStats accepted" "1" "$(hunterstat_field 2)"
LEDGER_RAW="$(qeval_raw "$TAVERN.GetLedger(0, 20)")"
check_contains "ledger has payout 5,000,000" "(5000000 int64)" "$LEDGER_RAW"
check_contains "ledger has lock 9,500,000" "(9500000 int64)" "$LEDGER_RAW"

# --- Step g: fixed vault + MarkFixed -----------------------------------
step "g" "Sponsor 'deploys' vault_fixed (served from repo) + MarkFixed(1)"
# In gnodev there is no addpkg step: the fixed realm is served from
# the workspace like the other packages. Its page + empty balance
# prove it loaded.
page_check "vaultfixed realm page" "$WEB/r/$DEPLOYER/vaultfixed" "vaultfixed"
check_eq "vaultfixed BalanceOf(sponsor) (never deposited there)" "0" \
	"$(qeval_num "$VAULTFIXED.BalanceOf(\"$SPONSOR\")")"
call_tx smoke-test "$SPONSOR_PASS" "$TAVERN" MarkFixed 1
check_eq "finding status after MarkFixed (7=Disclosed)" "7" \
	"$(qeval_num "$TAVERN.GetFinding(1).Status()")"
page_check "board shows disclosed finding" "$WEB/r/$DEPLOYER/bugtavern" \
	"$TITLE" "5 GNOT"
page_check "leaderboard shows hunter + 5 GNOT" "$WEB/r/$DEPLOYER/bugtavern:leaderboard" \
	"Top hunters" "5 GNOT"

# --- Step h: closing pages ---------------------------------------------
step "h" "Closing checks: board, bounty, finding, hunter, leaderboard, ledger, help"
page_check "board" "$WEB/r/$DEPLOYER/bugtavern" \
	"TavernVault audit" "$TITLE" "4.5" "Recently disclosed"
page_check "bounty detail" "$WEB/r/$DEPLOYER/bugtavern:bounty/1" \
	"Bounty #1" "Pool left" "4.5 GNOT" "Disclosed"
page_check "finding detail" "$WEB/r/$DEPLOYER/bugtavern:finding/1" \
	"Finding #1" "Disclosed" "5 GNOT" "Confirmed: drains vault"
page_check "hunter profile" "$WEB/r/$DEPLOYER/bugtavern:hunter/$HUNTER" \
	"Accepted" "5 GNOT" "$TITLE"
page_check "leaderboard" "$WEB/r/$DEPLOYER/bugtavern:leaderboard" \
	"Top hunters" "Top arbiters" "5 GNOT"
page_check "ledger" "$WEB/r/$DEPLOYER/bugtavern:ledger" \
	"payout" "verdict accepted" "9.5 GNOT" "lock"
page_check "help" "$WEB/r/$DEPLOYER/bugtavern:help" \
	"sha256sum" "CommitFinding" "Costs and limits"

# --- Summary ------------------------------------------------------------
printf '\n================ LOCAL-FLOW SUMMARY ================\n'
printf 'Steps passed (assertions): %s\n' "$PASSES"
printf 'Steps failed (assertions): %s\n' "$FAILS"
printf 'Key numbers: vault drained 5,000,000 ugnot by the attacker;\n'
printf '  bounty locked 9,500,000; payout 5,000,000 to hunter;\n'
printf '  realm left 4,500,000; finding Disclosed; hunter earned 5,000,000.\n'
printf '====================================================\n'
if [ "$FAILS" -gt 0 ]; then
	echo "LOCAL-FLOW FAILED ($FAILS assertion(s))."
	exit 1
fi
echo "LOCAL-FLOW OK — all $PASSES assertions passed."
exit 0
