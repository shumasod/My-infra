#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
セッションタイムアウト設定の不備を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-613 セッション有効期限不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "セッションタイムアウト設定スキャン: $path"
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
    (r'session\.permanent\s*=\s*True(?!.*LIFETIME)', "session.permanentをTrueに設定しているがLIFETIME未設定", "HIGH"),
    (r'PERMANENT_SESSION_LIFETIME\s*=\s*timedelta\(days\s*=\s*(?:[3-9]\d|[1-9]\d{2,})\)', "セッション有効期限が30日以上", "MEDIUM"),
    (r'session_expiry\s*=\s*(?:86400\s*\*\s*(?:[3-9]\d|[1-9]\d{2,})|(?:[3-9]\d|[1-9]\d{2,})\s*\*\s*86400)', "セッション有効期限が30日以上(秒)", "MEDIUM"),
    (r'max_age\s*=\s*(?:86400\s*\*\s*(?:[3-9]\d|[1-9]\d{2,})|31536000)', "Cookieのmax-ageが30日以上", "MEDIUM"),
    (r'expires\s*=\s*datetime\.max|never.*expire', "セッションの有効期限なし", "HIGH"),
    (r'timeout\s*=\s*0\b', "セッションタイムアウトを0に設定 (無効化)", "HIGH"),
    (r'idle.?timeout\s*=\s*None', "アイドルタイムアウトを無効化", "HIGH"),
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
    print(f"    {CYAN}→ セッション有効期限を短く設定し、アイドルタイムアウトを実装してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.conf" -o -name "*.yml" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にセッションタイムアウト問題\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "セッション設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "セッションタイムアウト設定ガイドライン"
    echo ""
    cat <<'GUIDE'
  【セッションタイムアウト推奨設定】
  一般的なWebアプリ: 30分のアイドルタイムアウト
  金融・機密アプリ: 15分のアイドルタイムアウト
  Python (Flask):
    from datetime import timedelta
    app.config['PERMANENT_SESSION_LIFETIME'] = timedelta(minutes=30)
    app.config['SESSION_COOKIE_SECURE'] = True
    app.config['SESSION_COOKIE_HTTPONLY'] = True
    app.config['SESSION_COOKIE_SAMESITE'] = 'Strict'
    @app.before_request
    def check_session_timeout():
        last_active = session.get('last_active')
        if last_active:
            idle = datetime.utcnow() - datetime.fromisoformat(last_active)
            if idle > timedelta(minutes=30):
                session.clear()
                return redirect(url_for('login'))
        session['last_active'] = datetime.utcnow().isoformat()
  PHP:
    ini_set('session.gc_maxlifetime', 1800);  // 30分
    session_set_cookie_params(1800, '/', '', true, true);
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
