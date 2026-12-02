#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
安全でない乱数生成の脆弱性を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-338 安全でない乱数, CWE-330 予測可能な値
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "安全でない乱数生成スキャン: $path"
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
RED="\033[1;31m"; YELLOW="\033[1;33m"; CYAN="\033[1;36m"; RESET="\033[0m"; BOLD="\033[1m"
patterns = [
    (r'random\.random\s*\(\s*\)', "random.random()を使用 (暗号用途に不適切)", "HIGH"),
    (r'random\.randint\s*\(', "random.randint()を使用 (暗号用途に不適切)", "HIGH"),
    (r'random\.choice\s*\(', "random.choice()を使用 (セキュリティ用途に不適切)", "MEDIUM"),
    (r'random\.seed\s*\(\s*(?:time|int\(time)', "time()をシードに使用 (予測可能)", "CRITICAL"),
    (r'Math\.random\s*\(\s*\)', "Math.random()を使用 (暗号用途に不適切)", "HIGH"),
    (r'\btoken\b.*=.*(?:random\.|Math\.random|rand\(\))', "tokenにCSPRNG以外の乱数を使用", "CRITICAL"),
    (r'nonce.*=.*(?:random\.|Math\.random|time\.time)', "nonceに予測可能な値を使用", "CRITICAL"),
    (r'password.*=.*(?:random\.|Math\.random)', "パスワード生成にCSPRNG以外を使用", "CRITICAL"),
    (r'\$RANDOM\b', "bashの$RANDOMを使用 (暗号用途に不適切)", "HIGH"),
]
findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'): continue
    for pat, desc, sev in patterns:
        if re.search(pat, s, re.IGNORECASE):
            findings.append((i, s.strip(), desc, sev))
            break
for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL","HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ secrets モジュールまたは os.urandom() を使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.js" -o -name "*.php" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件に乱数生成リスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "CSPRNG(暗号論的擬似乱数)に移行してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "安全な乱数生成ガイドライン"
    echo ""
    cat <<'GUIDE'
  【安全な乱数生成】
  危険: 予測可能な乱数
    import random
    token = str(random.random())
    nonce = int(time.time())
  安全: Python - secrets モジュール
    import secrets
    token = secrets.token_hex(32)        # 64文字の16進数トークン
    token_url = secrets.token_urlsafe(32) # URL安全なトークン
    pin = secrets.randbelow(1000000)     # 安全な範囲内乱数
  安全: Python - os.urandom()
    import os, hashlib
    token = hashlib.sha256(os.urandom(32)).hexdigest()
  安全: シェルスクリプト
    token=$(openssl rand -hex 32)
    token=$(python3 -c "import secrets; print(secrets.token_hex(32))")
  安全: Node.js
    const crypto = require('crypto')
    const token = crypto.randomBytes(32).toString('hex')
GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in scan|fix-guide) command_name="$1"; shift ;; esac
    local positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) show_usage; exit 0 ;;
            -v|--version) echo "$PROG_NAME version $VERSION"; exit 0 ;;
            -*) error_exit "不明なオプション: $1" ;;
            *) positional+=("$1"); shift ;;
        esac
    done
    POSITIONAL=("${positional[@]+"${positional[@]}"}")
}
declare -a POSITIONAL=()
main() {
    parse_arguments "$@"
    case "$command_name" in
        scan) cmd_scan "${POSITIONAL[0]:-.}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}
main "$@"
