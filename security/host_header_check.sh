#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
ホストヘッダーインジェクションを検出します。
コマンド:
  scan <パス>  ホストヘッダー脆弱性スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-644 ホストヘッダーインジェクション, CWE-93 CRLFインジェクション
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ホストヘッダーインジェクションスキャン: $path"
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
    (r'\$HTTP_HOST.*(?:href|url|link|redirect)', "HTTP_HOSTをリンク生成に使用 (ホストヘッダーインジェクション)", "HIGH"),
    (r'request\.host.*(?:reset|password|confirm)', "パスワードリセットURLにHostヘッダーを使用", "CRITICAL"),
    (r'HOST.*header.*(?:url|link|redirect)', "Hostヘッダーをリダイレクト先に使用", "HIGH"),
    (r'(?:SERVER_NAME|HTTP_HOST).*email.*(?:reset|confirm|verify)', "Hostヘッダーをメール本文に挿入", "CRITICAL"),
    (r'headers\[.host.\].*url', "Hostヘッダー値をURLに直接使用", "HIGH"),
    (r'get_host\(\).*(?:href|redirect|link)', "get_host()の値を検証なしでURL生成", "HIGH"),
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
    print(f"    {CYAN}-> ホスト名をホワイトリストで検証してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にホストヘッダー脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "ホストヘッダーの検証を実装してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "ホストヘッダーインジェクション修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【ホストヘッダーインジェクション対策】

  危険: Hostヘッダーを無検証でURL生成
    reset_url = f"https://{request.host}/reset?token={token}"

  安全: 設定ファイルからの固定ホスト名使用
    ALLOWED_HOSTS = ["app.example.com", "admin.example.com"]
    host = request.host
    if host not in ALLOWED_HOSTS:
        raise SecurityError("不正なHostヘッダー")
    reset_url = f"https://{SITE_URL}/reset?token={token}"

  Nginxでの対策:
    server {
        if ($host !~* ^(app\.example\.com|admin\.example\.com)$) {
            return 444;
        }
    }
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
