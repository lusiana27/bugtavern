#!/usr/bin/env bash
# BugTavern — deploy berurutan ke Onyx (day 8).
#
# Urutan (design §3.2): tavernrules (sudah live, dilewati) ->
# bugtavern -> vault -> vaultfixed. Idempotent: paket yang sudah
# "live" di qpkgmeta_json dilewati tanpa addpkg ulang.
#
# Pelajaran fee (day 4, README): gas addpkg skala dengan ukuran
# source — tavernrules ~53 KB butuh gas-wanted 180.000.000 (gas used
# 167.342.059); fee minimal = gas-wanted / 1000 ugnot. Perhatian
# (deviasi 27): fee yang DITARIK adalah seluruh -gas-fee yang
# diminta, bukan gas-used/1000; dan max-deposit di bawah HANYA
# batas atas — deposit sebenarnya (= selisih storage realm x
# StoragePrice) ditarik dari creator saat gpao meng-enable paket,
# bukan saat addpkg. Rumus bytes x 100 di bawah hanya heuristik
# plafon, bukan tagihan.
#
# Pemakaian:
#   ./scripts/deploy.sh            # deploy semua yang belum live
#   ./scripts/deploy.sh bugtavern  # deploy satu paket saja
#
# Env: KEY_PASS (required — export it; the throwaway testnet key
# `smoke-test`, BUKAN wallet Pejuang). The passphrase is NEVER
# committed to this repo (day-10 scrub). RPC proxy lokal
# 127.0.0.1:26657 harus hidup (lihat smoke-test/rpc-proxy/proxy.py).
set -u
cd "$(dirname "$0")/.." || exit 1

export PATH="$HOME/.local/bin:$HOME/.foundry/bin:$HOME/sdk/go/bin:$HOME/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="${GNOROOT:-$HOME/workspace/gnome-tavern/gno-src}"

RPC="${RPC:-http://127.0.0.1:26657}"
CHAINID="${CHAINID:-onyx-1}"
ADDR="g1ssyj4q3mlj4z8v0hfyauvkj6m97m7n2vem793m"
KEYNAME="${KEYNAME:-smoke-test}"
KEY_PASS="${KEY_PASS:?KEY_PASS env var is required (throwaway testnet key only; never commit the value)}"
LOG="scripts/deploy-$(date +%Y%m%d-%H%M%S).log"
POLL_TIMEOUT="${POLL_TIMEOUT:-600}"   # detik per paket
POLL_INTERVAL=10
# Paling kecil max-deposit yang dipakai (env override: day 8,
# bugtavern butuh plafon lebih besar — lihat deviasi 28).
MAX_DEPOSIT_FLOOR="${MAX_DEPOSIT_FLOOR:-1000000}"

# stage_clean_pkg $1 = pkgdir repo -> staging dir berisi HANYA file
# produksi (.gno non-test + gnomod.toml). Alasan (deviasi 28):
# `gnokey maketx addpkg` mengunggah SEMUA file di pkgdir, termasuk
# *_test.gno dan filetests/ (terbukti dari isi tx bugtavern di
# Onyx: 147.500 byte untuk 64.150 byte source produksi) — file itu
# tidak pernah dipakai chain, tapi ikut dihitung di gas preprocess
# (1.250 gas/byte) dan deposit storage saat enable. Deploy dari
# staging bersih memangkas keduanya ~setengah.
stage_clean_pkg() {
  local src="$1" stage
  stage="$(mktemp -d "${TMPDIR:-/tmp}/bugtavern-deploy-XXXXXX")"
  for f in "$src"/*.gno; do
    case "$f" in *_test.gno) continue ;; esac
    cp "$f" "$stage/"
  done
  cp "$src/gnomod.toml" "$stage/"
  printf '%s' "$stage"
}

# gas-wanted awal per paket (disesuaikan dari error out-of-gas bila
# terjadi; bugtavern ~64 KB source -> mulai 250M, di atas 167M
# tavernrules yang 53 KB).
declare -A GAS_WANTED=( [bugtavern]=250000000 [vault]=20000000 [vaultfixed]=20000000 )

say() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$LOG"; }

pkg_status() { # $1 = pkgpath -> absent|live|...
  gnokey query vm/qpkgmeta_json -data "$1" -remote "$RPC" 2>/dev/null \
    | sed -n 's/.*"status":"\([a-z]*\)".*/\1/p'
}

balance() {
  gnokey query bank/balances/"$ADDR" -remote "$RPC" 2>/dev/null \
    | sed -n 's/.*data: *"\([0-9]*\)ugnot".*/\1/p'
}

# source_bytes $1 = pkgdir -> byte .gno non-test + gnomod.toml
# (inilah yang dihitung depositnya, terbukti di tavernrules day 4).
source_bytes() {
  local dir="$1" total=0 f
  for f in "$dir"/*.gno; do
    case "$f" in *_test.gno) continue ;; esac
    total=$((total + $(wc -c < "$f")))
  done
  total=$((total + $(wc -c < "$dir/gnomod.toml")))
  printf '%s' "$total"
}

deploy_one() { # $1 = nama paket (bugtavern|vault|vaultfixed)
  local name="$1"
  local pkgpath="gno.land/r/$ADDR/$name"
  local pkgdir="gno.land/r/$ADDR/$name"
  local status bytes deposit maxdep gaswanted fee out txhash t0 t1
  local waited=0

  status="$(pkg_status "$pkgpath")"
  if [ "$status" = "live" ]; then
    say "SKIP $name — sudah live ($pkgpath)"
    return 0
  fi
  say "== deploy $name ($pkgpath), status sekarang: ${status:-?}"

  bytes="$(source_bytes "$pkgdir")"
  deposit=$((bytes * 100))
  # max-deposit = deposit + margin 10%, dibulatkan ke atas ke 100.000
  # terdekat, minimal MAX_DEPOSIT_FLOOR ugnot. Ini PLAFON, bukan
  # tagihan: deposit sebenarnya (= selisih storage realm x
  # StoragePrice) ditarik saat enable (deviasi 27).
  maxdep=$(( (deposit * 11 / 10 + 99999) / 100000 * 100000 ))
  [ "$maxdep" -lt "$MAX_DEPOSIT_FLOOR" ] && maxdep="$MAX_DEPOSIT_FLOOR"
  gaswanted="${GAS_WANTED[$name]}"
  fee=$((gaswanted / 1000 + 50000))  # di atas minimum gas/1000
  say "  source $bytes byte -> deposit(heuristik) $deposit ugnot, max-deposit $maxdep, gas-wanted $gaswanted, fee ${fee}ugnot"

  # Deploy dari staging bersih (deviasi 28) — JANGAN dari pkgdir
  # repo langsung, supaya *_test.gno dan filetests/ tidak terunggah.
  local staged
  staged="$(stage_clean_pkg "$pkgdir")"
  say "  staging bersih: $staged ($(du -sb "$staged" | cut -f1) byte)"

  t0="$(date +%s)"
  out="$(printf '%s\n' "$KEY_PASS" | gnokey maketx addpkg \
    -pkgpath "$pkgpath" -pkgdir "$staged" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gaswanted" \
    -max-deposit "${maxdep}ugnot" \
    -remote "$RPC" -chainid "$CHAINID" \
    -insecure-password-stdin "$KEYNAME" 2>&1)"
  rm -rf "$staged"
  printf '%s\n' "$out" | tee -a "$LOG"
  if ! printf '%s\n' "$out" | grep -q '^OK!$'; then
    say "[FAIL] addpkg $name gagal — baca error di atas, sesuaikan SATU parameter, coba lagi"
    return 1
  fi
  txhash="$(printf '%s\n' "$out" | sed -n 's/^TX HASH: *//p')"
  say "  tx $txhash — saldo sesudah: $(balance) ugnot"

  # Tunggu live. Status "inert" berarti addpkg sukses tapi gpao
  # (package-approver oracle milik operator chain) belum meng-enable
  # paket — itu antrean eksternal, BUKAN kegagalan deploy. tavernrules
  # dan counter disetujui <=90 detik; design §10 R2 mencatat gpao
  # bisa menahan paket 1-2 hari (QuestMaster ~32 jam). Bila timeout
  # habis dalam status inert, keluar 2 (pending approval) supaya
  # pemanggil bisa membedakan dari gagal-addpkg (1).
  while [ "$waited" -lt "$POLL_TIMEOUT" ]; do
    status="$(pkg_status "$pkgpath")"
    if [ "$status" = "live" ]; then
      t1="$(date +%s)"
      say "  LIVE $name setelah $((t1 - t0)) detik (tx $txhash)"
      return 0
    fi
    sleep "$POLL_INTERVAL"
    waited=$((waited + POLL_INTERVAL))
  done
  if [ "$status" = "inert" ]; then
    say "[PENDING] $name masih inert setelah ${POLL_TIMEOUT}s — addpkg sukses (tx $txhash), menunggu gpao enable; JANGAN deploy ulang, pantau qpkgmeta_json"
    return 2
  fi
  say "[FAIL] $name tidak live setelah ${POLL_TIMEOUT}s (status: $status)"
  return 1
}

say "BugTavern deploy — Onyx ($CHAINID), key $KEYNAME ($ADDR)"
say "saldo awal: $(balance) ugnot"
say "tavernrules: $(pkg_status "gno.land/p/$ADDR/tavernrules") (dilewati, sudah live)"
say "log: $LOG"

targets=("$@")
[ "${#targets[@]}" -eq 0 ] && targets=(bugtavern vault vaultfixed)
for t in "${targets[@]}"; do
  deploy_one "$t" || exit 1
done

say "saldo akhir: $(balance) ugnot"
say "DEPLOY OK — semua target live"
