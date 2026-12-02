#!/bin/bash
set -euo pipefail

#
# 未検証リダイレクト検出ツール
# 作成日: 2026-12-02
# バージョン: 1.0
#
# 脆弱性対応: 未検証リダイレクト・フォワードの検出と防止
# CWE-601: URL Redirection to Untrusted Site
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

未検証リダイレクト脆弱性を検出します。

コマンド:
  scan <パス>    未検証リダイレクトスキャン (デフォルト)
  validate <URL> URLのリダイレクト先検証
  fix-guide      修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-601: 信頼されていないサイトへのURLリダイレクト
  攻撃例: ?next=https://evil.com でフィッシングサイトへ誘導
  対策: リダイレクト先をアローリストで制限する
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

RED    = "\033[1;31m"
YELLOW = "\033[1;33m"
CYAN   = "\033[1;36m"
RESET  = "\033[0m"
BOLD   = "\033[1m"

patterns = [
    (r'header\s*\(\s*["\']Location:\s*["\'].*\$_GET', "PHPでGETパラメータを直接リダイレクトに使用", "CRITICAL"),
    (r'redirect\s*\(\s*request\.(?:args|GET|POST)\.get', "Flaskでリクエストパラメータを直接リダイレクト", "CRITICAL"),
    (r'res\.redirect\s*\(\s*req\.(?:query|body|params)', "Node.jsでリクエストパラメータを直接リダイレクト", "CRITICAL"),
    (r'window\.location\s*=\s*.*(?:getParam|URLSearchParams|location\.search)', "JavaScriptでURLパラメータを直接リダイレクト", "HIGH"),
    (r'(?:next|redirect|return_url|returnUrl)\s*=\s*request\.\w+\.get\(', "リダイレクト先をリクエストから取得 (検証なし)", "HIGH"),
    (r'HttpResponseRedirect\s*\(\s*request\.\w+\.get', "DjangoでHTTPResponseRedirectに未検証入力", "HIGH"),
    (r'sendRedirect\s*\(\s*request\.getParameter', "JavaでsendRedirectに未検証パラメータ", "CRITICAL"),
    (r'curl\s+-L\s+\$(?:url|redirect|next)', "curlに未検証のURLを渡す", "MEDIUM"),
    (r'(?:open|xdg-open)\s+\$(?:url|link|href)', "未検証URLをブラウザで開く", "MEDIUM"),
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
    print(f"    {CYAN}→ アローリストでリダイレクト先を検証してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.php" -o -name "*.js" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件に未検証リダイレクト\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "リダイレクト先の検証を実装してください" || log_success "問題なし"
    echo ""
}

cmd_validate() {
    local url="${1:-}"
    [[ -z "$url" ]] && error_exit "URLを指定してください"

    log_info "リダイレクト先検証: $url"
    echo ""

    python3 - "$url" <<'PYEOF'
import sys, re
from urllib.parse import urlparse

url = sys.argv[1]
RED   = "\033[1;31m"
GREEN = "\033[1;32m"
YELLOW = "\033[1;33m"
RESET = "\033[0m"

ALLOWED_HOSTS = ["localhost", "127.0.0.1", "example.com"]

def is_safe_redirect(url):
    if not url:
        return False, "空のURL"
    if url.startswith('/') and not url.startswith('//'):
        return True, "相対パス (安全)"
    parsed = urlparse(url)
    if parsed.scheme not in ('http', 'https'):
        return False, f"危険なスキーム: {parsed.scheme}"
    if parsed.netloc in ALLOWED_HOSTS:
        return True, f"許可ホスト: {parsed.netloc}"
    return False, f"未許可ホスト: {parsed.netloc} (アローリストにありません)"

safe, reason = is_safe_redirect(url)
color = GREEN if safe else RED
status = "安全" if safe else "危険"
print(f"  {color}[{status}]{RESET} {url}")
print(f"  理由: {reason}")
if not safe:
    print(f"  {YELLOW}→ ALLOWED_HOSTS にホストを追加するか、相対パスを使用してください{RESET}")
PYEOF
    echo ""
}

cmd_fix_guide() {
    log_info "未検証リダイレクト修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【未検証リダイレクトの修正】

  危険: リクエストパラメータを直接リダイレクト
    next_url = request.args.get('next', '/')
    return redirect(next_url)

  安全: アローリスト検証
    from urllib.parse import urlparse

    ALLOWED_HOSTS = {'example.com', 'api.example.com'}

    def safe_redirect(url, default='/'):
        if not url:
            return redirect(default)
        # 相対パスは安全
        if url.startswith('/') and not url.startswith('//'):
            return redirect(url)
        # 外部URLはホスト検証
        parsed = urlparse(url)
        if parsed.netloc in ALLOWED_HOSTS:
            return redirect(url)
        return redirect(default)

  安全: 相対パスのみ許可
    next_url = request.args.get('next', '/')
    if not next_url.startswith('/') or next_url.startswith('//'):
        next_url = '/'
    return redirect(next_url)

  シェルスクリプトでの対策:
    # URLスキームを検証
    validate_url() {
      local url="$1"
      if [[ ! "$url" =~ ^https?://trusted\.example\.com ]]; then
        echo "不正なリダイレクト先: $url" >&2
        return 1
      fi
    }

GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in
        scan|validate|fix-guide)
            command_name="$1"; shift ;;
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
        scan)      cmd_scan     "${POSITIONAL[0]:-.}" ;;
        validate)  cmd_validate "${POSITIONAL[0]:-}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}

main "$@"
