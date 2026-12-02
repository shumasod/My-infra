#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
CORS設定ミスを検出します。
コマンド:
  scan <パス>  CORS脆弱性スキャン (デフォルト)
  test <URL>   実際のCORSヘッダー確認
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-942 ワイルドカードCORS, CWE-346 オリジン検証不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "CORS設定ミススキャン: $path"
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
    (r'Access-Control-Allow-Origin:\s*\*', "ワイルドカードCORSオリジン (全ドメイン許可)", "HIGH"),
    (r'allow_origins\s*=\s*\["\*"\]', "CORS全オリジン許可設定", "HIGH"),
    (r'cors.*origins.*\*', "CORS全オリジン許可", "HIGH"),
    (r'HTTP_ORIGIN.*Access-Control-Allow-Origin', "Originヘッダーをそのまま反映 (オリジン検証なし)", "CRITICAL"),
    (r'request\.headers\.get\(["\']Origin["\']\).*Access-Control', "Originヘッダー無検証反映", "CRITICAL"),
    (r'Access-Control-Allow-Credentials:\s*true.*\*', "credentialsとワイルドカードの組み合わせ", "CRITICAL"),
    (r'allow_credentials.*True.*allow_origins.*\*', "credentialsとワイルドカードの組み合わせ", "CRITICAL"),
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
    print(f"    {CYAN}-> 許可オリジンを明示的なホワイトリストで管理してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" -o -name "*.conf" -o -name "*.yml" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にCORS脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "CORS設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_test() {
    local url="${1:-}"
    [[ -z "$url" ]] && error_exit "URLを指定してください"
    log_info "CORSヘッダーテスト: $url"
    echo ""
    if ! command -v curl &>/dev/null; then
        error_exit "curl がインストールされていません"
    fi
    local headers
    headers=$(curl -sI -H "Origin: https://evil.example.com" --max-time 10 "$url" 2>/dev/null) || {
        log_error "接続失敗: $url"; return 1
    }
    local acao
    acao=$(echo "$headers" | grep -i "access-control-allow-origin" | head -1 | tr -d '\r')
    local acac
    acac=$(echo "$headers" | grep -i "access-control-allow-credentials" | head -1 | tr -d '\r')
    if [[ -z "$acao" ]]; then
        log_success "CORSヘッダーなし (問題なし)"
    elif echo "$acao" | grep -q '\*'; then
        log_error "ワイルドカードCORS検出: $acao"
        [[ -n "$acac" ]] && log_error "credentials と組み合わせ: $acac (危険)"
    elif echo "$acao" | grep -qi "evil.example.com"; then
        log_error "Originヘッダーをそのまま反映: $acao (危険)"
    else
        log_success "CORSオリジン制限あり: $acao"
    fi
    echo ""
}

cmd_fix_guide() {
    log_info "CORS修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【CORS設定ミスの修正】

  危険: ワイルドカード
    Access-Control-Allow-Origin: *

  安全: ホワイトリストによるオリジン制御
    ALLOWED_ORIGINS = ["https://app.example.com", "https://admin.example.com"]
    if origin in ALLOWED_ORIGINS:
        response.headers["Access-Control-Allow-Origin"] = origin

  禁止: credentialsとワイルドカードの組み合わせ
    Access-Control-Allow-Origin: *
    Access-Control-Allow-Credentials: true  # ブラウザが拒否するが設定自体が危険

  Python (FastAPI):
    app.add_middleware(CORSMiddleware,
        allow_origins=["https://app.example.com"],
        allow_credentials=True,
        allow_methods=["GET", "POST"],
    )
GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in scan|test|fix-guide) command_name="$1"; shift ;; esac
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
        test) cmd_test "${POSITIONAL[0]:-}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}
main "$@"
