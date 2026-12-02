#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
安全でないCookie設定を検出します。
コマンド:
  scan <パス>  Cookie脆弱性スキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-614 Secure属性なし, CWE-315 平文Cookieへの機密情報保存
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "安全でないCookieスキャン: $path"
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
    (r'cookie.*(?:password|passwd|secret|token|ssn|credit_card)', "機密情報をCookieに格納", "CRITICAL"),
    (r'document\.cookie\s*=', "JavaScriptでCookieを設定 (HttpOnly推奨)", "MEDIUM"),
    (r'response\.set_cookie\([^)]*\)(?!\s*#.*secure)', "set_cookie()呼び出し (secure/httponly/samesite確認)", "MEDIUM"),
    (r'setcookie\s*\([^)]*\)', "PHPのsetcookie() (Secure/HttpOnlyフラグ確認)", "MEDIUM"),
    (r'max_age\s*=\s*\d{7,}', "セッションCookieの有効期限が長すぎる", "LOW"),
    (r'SameSite\s*=\s*None(?!.*Secure)', "SameSite=NoneにSecureなし", "HIGH"),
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
    print(f"    {CYAN}-> Secure; HttpOnly; SameSite=Strict を設定してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.js" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にCookie脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "Cookie設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "安全なCookie設定ガイドライン"
    echo ""
    cat <<'GUIDE'
  【安全なCookie設定】

  必須属性:
    Set-Cookie: session_id=xxx; Secure; HttpOnly; SameSite=Strict; Path=/

  Python (Flask):
    response.set_cookie(
        'session', value,
        secure=True,       # HTTPS必須
        httponly=True,     # JavaScriptアクセス禁止
        samesite='Strict', # CSRF対策
        max_age=1800       # 30分で期限切れ
    )

  PHP:
    setcookie('session', $value, [
        'expires'  => time() + 1800,
        'path'     => '/',
        'secure'   => true,
        'httponly' => true,
        'samesite' => 'Strict',
    ]);

  禁止事項:
    - パスワード、トークン、個人情報をCookieに保存しない
    - 機密データはサーバーサイドセッションで管理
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
