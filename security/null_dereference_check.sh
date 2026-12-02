#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
ヌルポインタ参照の脆弱性を検出します。
コマンド:
  scan <パス>  ヌルポインタ参照スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-476 NULL Pointer Dereference
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ヌルポインタ参照スキャン: $path"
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
    (r'result\s*=\s*\w+\.(?:find|get|fetchone|first)\(.*\)\s*\n?\s*\w+\s*=\s*result\.', "find()/get()の結果をNullチェックなしで使用", "HIGH"),
    (r'\.fetchone\(\)[^;,\n]*\.\w+', "fetchone()結果を直接プロパティアクセス", "HIGH"),
    (r'(?:find|filter|get)\(.*\)\s*\.\s*\w+\s*$', "DBクエリ結果をNullチェックなしで使用", "MEDIUM"),
    (r'os\.environ\[', "os.environ[]で直接アクセス (KeyError可能)", "MEDIUM"),
    (r'\$\{[A-Z_]+\}(?!\s*:-)', "Shell: デフォルト値なしで環境変数展開", "LOW"),
    (r'json\.loads.*\[', "JSONパース後をNullチェックなしでインデックスアクセス", "MEDIUM"),
    (r'request\.(args|form|json)\[', "リクエストデータを[]で直接アクセス (KeyError)", "HIGH"),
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
    print(f"    {CYAN}→ Noneチェックまたは .get() メソッドを使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.py" -o -name "*.sh" -o -name "*.php" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にNullポインタリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "Nullチェックを実装してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "ヌルポインタ参照修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【Python - Nullチェック】
  危険: result = db.query(...).first(); print(result.name)
  安全: result = db.query(...).first()
        if result is None:
            return 404
        print(result.name)

  安全: .get() メソッド使用
    value = request.args.get('key', 'default')
    env_val = os.environ.get('VAR', 'default')

  【Shell - デフォルト値】
  危険: echo $UNDEFINED_VAR
  安全: echo "${UNDEFINED_VAR:-default_value}"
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
