#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
XPathインジェクションの脆弱性を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-643 XPathインジェクション
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "XPathインジェクションスキャン: $path"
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
    (r'xpath\s*\(.*["\'].*\+', "XPathクエリに文字列連結", "CRITICAL"),
    (r'xpath\s*\(.*%\s*\(', "XPathクエリに%フォーマット", "CRITICAL"),
    (r'xpath\s*\(.*f["\'].*\{', "XPathクエリにf-string展開", "CRITICAL"),
    (r'etree\.xpath\s*\(.*\$\{?\w', "lxml XPathにユーザー入力を含む可能性", "HIGH"),
    (r'//\w+\[@\w+=\'\s*\+', "XPath属性フィルターに文字列連結", "CRITICAL"),
    (r'XPath\(.*request\.|XPath\(.*user_', "XPathにリクエストパラメータを直接使用", "HIGH"),
    (r'selectNodes\s*\(.*\+', "selectNodesに文字列連結", "HIGH"),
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
    print(f"    {CYAN}→ パラメータ化XPathまたはホワイトリスト検証を使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.java" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にXPathインジェクションリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "XPathクエリを修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "XPathインジェクション修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【XPathインジェクション対策】
  危険: 文字列連結でXPathクエリを構築
    xpath_query = "//user[@name='" + user_input + "']"
    tree.xpath(xpath_query)
  安全: パラメータ化XPathを使用 (lxml)
    tree.xpath("//user[@name=$name]", name=user_input)
  安全: 入力値のエスケープ
    def escape_xpath(value):
        if "'" not in value:
            return f"'{value}'"
        elif '"' not in value:
            return f'"{value}"'
        else:
            parts = value.split("'")
            return "concat('" + "', \"'\", '".join(parts) + "')"
  安全: ホワイトリスト検証
    import re
    if not re.match(r'^[a-zA-Z0-9_]+$', user_input):
        raise ValueError("無効な入力値")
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
