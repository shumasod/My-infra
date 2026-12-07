#!/bin/bash
set -euo pipefail

#
# 弱いパスワード保存検出ツール
# 作成日: 2026-12-07
# バージョン: 1.0
#
# 脆弱性対応: 弱いパスワードハッシュ・保存方式の検出
# CWE-916: Use of Password Hash With Insufficient Computational Effort
# CWE-759: Use of a One-Way Hash without a Salt
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

弱いパスワード保存方式を検出します。

コマンド:
  scan <パス>      弱いパスワード保存スキャン (デフォルト)
  hash-compare     ハッシュアルゴリズム安全性比較
  fix-guide        修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-916: 計算コストが不十分なパスワードハッシュ
  CWE-759: ソルトなしの一方向ハッシュ
  危険: MD5, SHA1, SHA256(単純), 平文保存
  安全: bcrypt, argon2, scrypt, PBKDF2(10000回以上)
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "弱いパスワード保存スキャン: $path"
    echo ""

    local total=0 issues=0
    while IFS= read -r file; do
        (( total++ ))
        local result
        result=$(python3 - "$file" <<'PYEOF'
import sys, re

filepath = sys.argv[1]
try:
    with open(filepath, errors='replace') as f:
        lines = f.readlines()
except:
    sys.exit(0)

RED    = "\033[1;31m"
YELLOW = "\033[1;33m"
CYAN   = "\033[1;36m"
RESET  = "\033[0m"
BOLD   = "\033[1m"

patterns = [
    # 平文保存
    (r'password\s*=\s*["\'](?!.*hash|.*bcrypt|.*argon)',
     "パスワードを平文で変数に格納", "CRITICAL"),
    (r'INSERT.*password.*VALUES.*["\'][^"\']{4,}["\']',
     "SQLでパスワードを平文でINSERT", "CRITICAL"),
    # 弱いハッシュ
    (r'md5\s*\(\s*\$(?:password|passwd)',
     "MD5でパスワードをハッシュ (脆弱)", "CRITICAL"),
    (r'sha1\s*\(\s*\$(?:password|passwd)',
     "SHA1でパスワードをハッシュ (脆弱)", "CRITICAL"),
    (r'hashlib\.md5\(.*(?:password|passwd)',
     "Python hashlib.md5でパスワードハッシュ", "CRITICAL"),
    (r'hashlib\.sha1\(.*(?:password|passwd)',
     "Python hashlib.sha1でパスワードハッシュ", "CRITICAL"),
    (r'hashlib\.sha256\(.*(?:password|passwd)(?!.*salt|.*pepper)',
     "SHA256でパスワードハッシュ (ソルトなし)", "HIGH"),
    # crypt/DES
    (r'crypt\s*\(.*password',
     "crypt()でパスワードハッシュ (DES: 脆弱)", "HIGH"),
    # 設定ファイルへの平文保存
    (r'(?:DB_PASS|MYSQL_PASS|POSTGRES_PASS)\s*=\s*["\'][^"\']+["\']',
     "設定ファイルにDBパスワードを平文保存", "HIGH"),
    # ソルトなし
    (r'bcrypt\.hash(?:pw)?\(.*\)(?!.*salt|.*rounds)',
     "bcryptでソルトまたはラウンド数が未設定", "MEDIUM"),
    # PBKDF2 低反復
    (r'pbkdf2.*iterations\s*=\s*([0-9]+)',
     "PBKDF2の反復回数を確認 (100000以上推奨)", "LOW"),
]

findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'):
        continue
    for pat, desc, sev in patterns:
        if re.search(pat, s, re.IGNORECASE):
            findings.append((i, s.strip(), desc, sev))
            break

for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL", "HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ bcrypt/argon2/scryptを使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.sh" -o -name "*.sql" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件に弱いパスワード保存\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "強力なパスワードハッシュに移行してください" || log_success "問題なし"
    echo ""
}

cmd_hash_compare() {
    log_info "パスワードハッシュアルゴリズム比較"
    echo ""

    python3 <<'PYEOF'
import hashlib, time

RED    = "\033[1;31m"
YELLOW = "\033[1;33m"
GREEN  = "\033[1;32m"
RESET  = "\033[0m"
BOLD   = "\033[1m"

password = b"MyPassword123!"

algorithms = [
    ("MD5",          lambda p: hashlib.md5(p).hexdigest(),          "CRITICAL - 衝突・レインボーテーブル攻撃"),
    ("SHA-1",        lambda p: hashlib.sha1(p).hexdigest(),         "CRITICAL - 衝突攻撃可能"),
    ("SHA-256",      lambda p: hashlib.sha256(p).hexdigest(),       "HIGH     - ソルトなし: レインボーテーブル攻撃"),
    ("SHA-256+salt", lambda p: hashlib.sha256(p + b"random_salt").hexdigest(), "MEDIUM   - ソルトあり: まだ高速すぎる"),
]

print(f"  {'アルゴリズム':<20} {'時間':>12}  リスク")
print("  " + "-" * 65)
for name, fn, risk in algorithms:
    start = time.perf_counter()
    for _ in range(10000):
        fn(password)
    elapsed = (time.perf_counter() - start) / 10000 * 1000
    color = RED if "CRITICAL" in risk else (YELLOW if "HIGH" in risk or "MEDIUM" in risk else GREEN)
    print(f"  {color}{name:<20}{RESET} {elapsed:>10.4f}ms  {color}{risk}{RESET}")

print()
print(f"  {GREEN}推奨: bcrypt (work_factor=12) / argon2id / scrypt{RESET}")
print(f"  {GREEN}      → 攻撃者がGPUを使っても1パスワードに数秒かかる{RESET}")
PYEOF
    echo ""
}

cmd_fix_guide() {
    log_info "パスワード保存修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【安全なパスワードハッシュ】

  Python - bcrypt (推奨):
    import bcrypt
    # ハッシュ生成 (12 rounds推奨)
    hashed = bcrypt.hashpw(password.encode(), bcrypt.gensalt(rounds=12))
    # 検証
    bcrypt.checkpw(password.encode(), hashed)

  Python - argon2 (最推奨):
    from argon2 import PasswordHasher
    ph = PasswordHasher()
    hashed = ph.hash(password)
    ph.verify(hashed, password)

  Python - PBKDF2 (標準ライブラリ):
    import hashlib, os
    salt = os.urandom(32)
    key = hashlib.pbkdf2_hmac('sha256', password.encode(), salt, 480000)

  シェルスクリプト - openssl:
    # SHA-512 crypt (DES cryptより安全)
    hashed=$(openssl passwd -6 "$password")

  【絶対に使用しない】
    MD5, SHA1, SHA256(単純), DES crypt, 平文

  【設定ファイルのパスワード保護】
    # .envファイルは.gitignoreに追加
    echo ".env" >> .gitignore
    # 環境変数として渡す (コードに書かない)
    export DB_PASSWORD="$(vault kv get -field=password secret/db)"

GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in
        scan|hash-compare|fix-guide) command_name="$1"; shift ;;
    esac
    local positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)    show_usage; exit 0 ;;
            -v|--version) echo "$PROG_NAME version $VERSION"; exit 0 ;;
            -*) error_exit "不明なオプション: $1" ;;
            *)  positional+=("$1"); shift ;;
        esac
    done
    POSITIONAL=("${positional[@]+"${positional[@]}"}")
}

declare -a POSITIONAL=()

main() {
    parse_arguments "$@"
    case "$command_name" in
        scan)         cmd_scan         "${POSITIONAL[0]:-.}" ;;
        hash-compare) cmd_hash_compare ;;
        fix-guide)    cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}

main "$@"
