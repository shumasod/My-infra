#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
フォーマット文字列脆弱性を検出します。
コマンド:
  scan <パス>  フォーマット文字列スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-134 外部制御フォーマット文字列
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "フォーマット文字列脆弱性スキャン: $path"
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
    (r'printf\s+"?\$\w+', "printfにユーザー変数を直接フォーマット文字列として使用", "CRITICAL"),
    (r'printf\s+\$\{?\w+\}?(?!\s+")', "printf フォーマット文字列にシェル変数 (書式指定子なし)", "CRITICAL"),
    (r'printf\s+%s\s+"?\$\w+', "printf %s パターン (安全だが確認推奨)", "LOW"),
    (r'(?:sprintf|fprintf|snprintf)\s*\(\s*\w+\s*,\s*\w+\s*,', "sprintf第2引数が変数 (フォーマット文字列インジェクション)", "HIGH"),
    (r'logging\.\w+\s*\(\s*["\']%s["\']\s*%\s*\w+', "Python logging %s % 変数 (古いフォーマット)", "MEDIUM"),
    (r'print\s*\(\s*["\'].*%[sd].*["\'\)]\s*%\s*(?:user|input|req)', "ユーザー入力を%演算子でフォーマット", "HIGH"),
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
    print(f"    {CYAN}-> printf '%s' \"$var\" のように明示的フォーマット指定を使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.c" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にフォーマット文字列脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "フォーマット文字列を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "フォーマット文字列修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【フォーマット文字列脆弱性の修正】

  シェルスクリプト:
    危険: printf "$user_input"
    安全: printf '%s\n' "$user_input"
    安全: echo "$user_input"  (ただし -e フラグなし)

  C言語:
    危険: printf(user_input);
    安全: printf("%s", user_input);
    安全: puts(user_input);

  Python:
    危険: print("ユーザー: " % username)
    安全: print(f"ユーザー: {username}")
    安全: logging.info("ユーザー: %s", username)  # logging は第2引数として渡す

  ログ記録:
    危険: logger.info(user_message)
    安全: logger.info("メッセージ: %s", user_message)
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
