#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
DNSリバインディング攻撃対策を検査します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  check-binding  バインドアドレスの確認
  fix-guide    修正ガイドライン
脆弱性: CWE-350 DNSリバインディング, CWE-346 Origin検証不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "DNSリバインディングリスクスキャン: $path"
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
    (r'(?:host|bind|listen)\s*[:=]\s*["\']?0\.0\.0\.0', "全インターフェースにバインド (DNSリバインディングリスク)", "HIGH"),
    (r'app\.run\s*\(.*host\s*=\s*["\']0\.0\.0\.0', "Flaskを全インターフェースで実行", "HIGH"),
    (r'ttl\s*[:=]\s*[0-9]\b', "DNS TTLが10秒未満 (リバインディング攻撃に悪用可能)", "MEDIUM"),
    (r'ttl\s*[:=]\s*[1-9]\d\b', "DNS TTLが100秒未満 (低すぎる可能性)", "LOW"),
    (r'server\.listen\s*\(\s*\d+\s*\)', "ポートのみ指定でリッスン (全インターフェース)", "MEDIUM"),
    (r'(?:http|https)\.createServer.*\.listen\s*\(\s*\d+\s*\)', "全インターフェースでHTTPサーバー起動", "MEDIUM"),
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
    print(f"    {CYAN}→ Hostヘッダー検証とバインドアドレス制限を実装してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.js" -o -name "*.yml" -o -name "*.conf" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にDNSリバインディングリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_warning "バインド設定とHostヘッダー検証を確認してください" || log_success "問題なし"
    echo ""
}

cmd_check_binding() {
    log_info "現在のバインドアドレス確認"
    echo ""
    if command -v ss &>/dev/null; then
        printf "${C_BOLD}全インターフェースでリッスンしているサービス:${C_RESET}\n"
        ss -tlnp 2>/dev/null | grep '0\.0\.0\.0' | while read -r line; do
            printf "  ${C_YELLOW}[警告]${C_RESET} %s\n" "$line"
        done
    fi
    echo ""
}

cmd_fix_guide() {
    log_info "DNSリバインディング修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【DNSリバインディング対策】
  危険: 全インターフェースにバインド
    app.run(host='0.0.0.0', port=8080)
  安全: localhostのみにバインド (内部サービスの場合)
    app.run(host='127.0.0.1', port=8080)
  安全: Hostヘッダーを検証
    ALLOWED_HOSTS = ['example.com', 'www.example.com']
    @app.before_request
    def check_host():
        if request.host not in ALLOWED_HOSTS:
            abort(400, "無効なHostヘッダー")
  安全: DNS TTLを適切に設定 (最低300秒)
  安全: ファイアウォールで内部サービスへのアクセスを制限
GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in scan|check-binding|fix-guide) command_name="$1"; shift ;; esac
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
        check-binding) cmd_check_binding ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}
main "$@"
