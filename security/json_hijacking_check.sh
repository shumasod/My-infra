#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
JSONハイジャックの脆弱性を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-359 JSONハイジャック, CWE-200 情報漏洩
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "JSONハイジャックスキャン: $path"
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
    (r'jsonify\s*\(\s*\[', "JSONifyでリスト(配列)を直接返す (古いブラウザでハイジャック可能)", "HIGH"),
    (r'return\s+json\.dumps\s*\(\s*\[', "JSON配列をGETで返す", "HIGH"),
    (r'Content-Type.*application/json.*GET', "GETリクエストでJSONを返すエンドポイント", "MEDIUM"),
    (r'@app\.route.*methods=\[.*GET.*\].*\n.*json', "GETエンドポイントからJSON返却", "MEDIUM"),
    (r'res\.json\s*\(\s*\[', "Express.jsでJSON配列を直接返す", "HIGH"),
    (r'response\.json\s*\(\s*\[', "Django/FlaskでJSON配列を直接返す", "HIGH"),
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
    print(f"    {CYAN}→ JSONをオブジェクトでラップし、CSRFトークンを要求してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.js" -o -name "*.ts" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にJSONハイジャックリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "JSON APIを修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "JSONハイジャック修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【JSONハイジャック対策】
  危険: JSON配列をGETで直接返す
    return jsonify([{"user": "alice"}, {"user": "bob"}])
  安全: オブジェクトでラップ
    return jsonify({"data": [{"user": "alice"}, {"user": "bob"}]})
  安全: X-Content-Type-Options: nosniff ヘッダーを設定
  安全: センシティブなAPIにはCSRFトークンを必須にする
  安全: Angularの )]}'\\n プレフィックスを使用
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
