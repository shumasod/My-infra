#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
メールヘッダーインジェクションの脆弱性を検出します。
コマンド:
  scan <パス>  スキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-93 メールヘッダーインジェクション, CWE-116 出力エンコード不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "メールヘッダーインジェクションスキャン: $path"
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
    (r'sendmail\s+-f\s+\$', "sendmail -f にユーザー入力を直接使用", "CRITICAL"),
    (r'mail\s*\(.*\$(?:_GET|_POST|_REQUEST|user)', "mail()関数にユーザー入力を直接渡す", "CRITICAL"),
    (r'From:\s*\$', "From:ヘッダーにユーザー入力を直接使用", "HIGH"),
    (r'(?:cc|bcc|to):\s*\$(?:_GET|_POST|user)', "CC/BCC/TOにユーザー入力を直接使用", "HIGH"),
    (r'\\r\\n|%0d%0a|%0a', "CRLFシーケンスをヘッダーに含む可能性", "HIGH"),
    (r'smtp\.sendmail\(.*\+\s*\w', "SMTPヘッダーに文字列連結", "MEDIUM"),
    (r'MIMEText\(.*\+\s*(?:user|request|input)', "MIMEボディにユーザー入力を直接結合", "MEDIUM"),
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
    print(f"    {CYAN}→ ヘッダー値から改行文字を除去し、ホワイトリスト検証を行ってください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.php" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にメールインジェクションリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "メールヘッダーを適切にサニタイズしてください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "メールヘッダーインジェクション修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【メールヘッダーインジェクション対策】
  危険: ユーザー入力をそのままヘッダーに使用
    mail($to, $subject, $body, "From: $user_email");
    sendmail -f $user_input
  安全: 改行文字を除去してから使用
    Python:
      import re
      def sanitize_header(value):
          return re.sub(r'[\r\n]', '', value)
      from_addr = sanitize_header(user_input)
    PHP:
      $email = str_replace(["\r", "\n"], '', $user_input);
  安全: smtplibを使用した安全なメール送信
    import smtplib
    from email.message import EmailMessage
    msg = EmailMessage()
    msg['From'] = sanitize_header(user_from)
    msg['To'] = sanitize_header(user_to)
    msg.set_content(body)  # コンテンツは自動エスケープ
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
