#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
HTTPパラメータ汚染(HPP)の脆弱性を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-235 HTTPパラメータ汚染
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "HTTPパラメータ汚染スキャン: $path"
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
    (r'request\.args\.getlist\s*\(', "getlist()で複数パラメータ取得 (重複チェック必要)", "MEDIUM"),
    (r'request\.args\.get\(.*\[0\]', "パラメータ配列の最初の要素のみ使用 (HPP可能性)", "MEDIUM"),
    (r'\$_GET\s*\[.*\]\s*\[0\]', "PHPでGETパラメータ配列の最初の要素を使用", "MEDIUM"),
    (r'req\.query\.\w+\s*\|\|\s*req\.query\.\w+', "クエリパラメータの重複処理", "LOW"),
    (r'parse_qs\s*\(.*\)\s*\[.*\]\s*(?!\[0\])', "parse_qsで全パラメータを使用 (重複に注意)", "LOW"),
    (r'MultiDict|ImmutableMultiDict', "MultiDictを使用 (重複パラメータのセキュリティを確認)", "LOW"),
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
    print(f"    {CYAN}→ 重複パラメータを明示的に拒否するか、最初/最後の値のみ使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.js" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にHPPリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_warning "パラメータ処理を見直してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "HTTPパラメータ汚染修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【HTTPパラメータ汚染(HPP)対策】
  攻撃例: ?id=1&id=2 → バックエンドで異なる値を使用
  安全: 重複パラメータを明示的に処理
    Python (Flask):
      values = request.args.getlist('id')
      if len(values) > 1:
          abort(400, "重複パラメータは許可されていません")
      value = values[0] if values else None
  安全: 最初の値のみ使用
    value = request.args.get('id')  # Flaskは最初の値を返す
  安全: Express.js (hpp ミドルウェア)
    const hpp = require('hpp')
    app.use(hpp())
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
