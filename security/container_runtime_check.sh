#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
コンテナランタイムセキュリティの脆弱性を検出します。
コマンド:
  scan <パス>      設定ファイルスキャン (デフォルト)
  check-running    実行中コンテナのチェック
  fix-guide        修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-284 アクセス制御不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "コンテナランタイムセキュリティスキャン: $path"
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
    (r'--privileged', "privilegedモードで実行 (ホストへのフルアクセス)", "CRITICAL"),
    (r'--cap-add\s+SYS_ADMIN', "SYS_ADMIN権限の付与 (コンテナ脱出リスク)", "HIGH"),
    (r'-v\s+/\s*:', "ホストルートをマウント (危険)", "CRITICAL"),
    (r'-v\s+/etc\s*:', "ホスト/etcをマウント (設定漏洩)", "HIGH"),
    (r'pid_mode:\s*host', "ホストのPID名前空間を共有", "HIGH"),
    (r'network_mode:\s*host', "ホストのネットワーク名前空間を共有", "HIGH"),
    (r'user:\s*root', "コンテナをrootで実行", "HIGH"),
    (r'security_opt:.*\[\]', "セキュリティオプション未設定", "MEDIUM"),
    (r'read_only:\s*false', "コンテナのファイルシステムが書き込み可能", "MEDIUM"),
    (r'no-new-privileges.*false', "新しい権限の取得を許可", "MEDIUM"),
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
    print(f"    {CYAN}→ 最小権限原則に従ってコンテナを設定してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "docker-compose*.yml" -o -name "Dockerfile" -o -name "*.yml" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件に問題\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "コンテナ設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_check_running() {
    log_info "実行中コンテナのセキュリティチェック"
    echo ""
    if ! command -v docker &>/dev/null; then
        log_warning "docker コマンドが見つかりません"
        return 0
    fi
    local issues=0
    while IFS= read -r line; do
        local cid name
        cid=$(echo "$line" | awk '{print $1}')
        name=$(echo "$line" | awk '{print $NF}')
        local inspect
        inspect=$(docker inspect "$cid" 2>/dev/null) || continue
        if echo "$inspect" | python3 -c "
import sys,json
d=json.load(sys.stdin)[0]
hc=d.get('HostConfig',{})
issues=[]
if hc.get('Privileged'): issues.append('CRITICAL: privileged')
if '/' in str(hc.get('Binds','')): issues.append('HIGH: ホストルートマウント')
if hc.get('NetworkMode')=='host': issues.append('HIGH: network_mode=host')
if hc.get('PidMode')=='host': issues.append('HIGH: pid_mode=host')
for i in issues: print(i)
sys.exit(1 if issues else 0)
" 2>/dev/null; then
            :
        else
            (( issues++ ))
            printf "  ${C_RED}[危険]${C_RESET} コンテナ: %s\n" "$name"
        fi
    done < <(docker ps --format "{{.ID}} {{.Names}}" 2>/dev/null)
    [[ "$issues" -gt 0 ]] && log_error "$issues 件の危険なコンテナが実行中" || log_success "実行中コンテナに問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "コンテナセキュリティ修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【安全なコンテナ設定 (docker-compose.yml)】
  services:
    app:
      user: "1000:1000"          # rootで実行しない
      read_only: true            # ファイルシステムを読み取り専用
      security_opt:
        - no-new-privileges:true # 権限昇格を防止
        - seccomp:unconfined     # seccompプロファイルを適用
      cap_drop:
        - ALL                    # 全capabilityを削除
      cap_add:
        - NET_BIND_SERVICE       # 必要なものだけ追加
GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in scan|check-running|fix-guide) command_name="$1"; shift ;; esac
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
        check-running) cmd_check_running ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}
main "$@"
