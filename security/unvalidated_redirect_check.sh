#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
未検証リダイレクトの脆弱性を検出します。
コマンド:
  scan <パス>  未検証リダイレクトスキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-601 URL Redirection to Untrusted Site
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "未検証リダイレクトスキャン: $path"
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
    (r'header\s*\(\s*["\']Location:.*\$_GET', "GETパラメータを直接リダイレクトに使用 (PHP)", "CRITICAL"),
    (r'header\s*\(\s*["\']Location:.*\$_REQUEST', "REQUESTをリダイレクトに使用 (PHP)", "CRITICAL"),
    (r'redirect\s*\(\s*request\.(args|form|values)\.get', "Flask: ユーザー入力を直接リダイレクト", "HIGH"),
    (r'window\.location\s*=\s*.*(?:getParam|URLSearchParams|location\.search)', "JS: URLパラメータを直接location設定", "HIGH"),
    (r'(?:next|redirect|return_to|goto|url)\s*=\s*request\.(?:args|GET|POST)', "リダイレクト先をユーザー入力から取得", "HIGH"),
    (r'HttpResponseRedirect\s*\(\s*request\.(GET|POST)\[', "Django: 未検証リダイレクト", "HIGH"),
    (r'res\.redirect\s*\(\s*req\.(?:query|body|params)', "Express: 未検証リダイレクト", "HIGH"),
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
    print(f"    {CYAN}→ 許可リストによるリダイレクト先検証を実装してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.sh" -o -name "*.py" -o -name "*.php" -o -name "*.js" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件に未検証リダイレクト\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "リダイレクト先を検証してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "未検証リダイレクト修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【未検証リダイレクトの修正】

  危険: ユーザー入力を直接使用
    redirect_url = request.args.get('next')
    return redirect(redirect_url)

  安全: 許可リストによる検証
    ALLOWED_HOSTS = ['example.com', 'trusted.com']
    redirect_url = request.args.get('next', '/')
    from urllib.parse import urlparse
    parsed = urlparse(redirect_url)
    if parsed.netloc and parsed.netloc not in ALLOWED_HOSTS:
        redirect_url = '/'  # 未知のホストは拒否
    return redirect(redirect_url)

  安全: 相対URLのみ許可
    if redirect_url.startswith('/') and not redirect_url.startswith('//'):
        return redirect(redirect_url)
    return redirect('/')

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
