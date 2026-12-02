#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
Kubernetes RBAC設定ミスを検出します。
コマンド:
  scan <パス>  Kubernetes YAMLスキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-284 アクセス制御不備, CWE-250 過剰な権限
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "Kubernetes RBACスキャン: $path"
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
        content = f.read()
        lines = content.splitlines()
except:
    sys.exit(0)
RED="\033[1;31m"; YELLOW="\033[1;33m"; CYAN="\033[1;36m"; RESET="\033[0m"; BOLD="\033[1m"
patterns = [
    (r'verbs:\s*\[.*"\*"', "RBAC verbsにワイルドカード (*) を使用", "CRITICAL"),
    (r'resources:\s*\[.*"\*"', "RBAC resourcesにワイルドカード (*) を使用", "CRITICAL"),
    (r'apiGroups:\s*\[.*"\*"', "RBAC apiGroupsにワイルドカード (*) を使用", "HIGH"),
    (r'clusterrole.*admin', "ClusterRoleにadmin権限", "HIGH"),
    (r'automountServiceAccountToken:\s*true', "ServiceAccountトークンの自動マウント有効", "MEDIUM"),
    (r'hostNetwork:\s*true', "ホストネットワーク名前空間を使用", "HIGH"),
    (r'hostPID:\s*true', "ホストPID名前空間を使用", "HIGH"),
    (r'hostIPC:\s*true', "ホストIPC名前空間を使用", "HIGH"),
    (r'privileged:\s*true', "特権コンテナで実行", "CRITICAL"),
    (r'runAsUser:\s*0\b', "rootユーザー (UID 0) で実行", "HIGH"),
    (r'allowPrivilegeEscalation:\s*true', "権限昇格を許可", "HIGH"),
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
    print(f"    {CYAN}→ 最小権限原則を適用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.yml" -o -name "*.yaml" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にRBAC問題\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "RBAC設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "Kubernetes RBAC修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【最小権限RBACの例】
  # 危険: ワイルドカード権限
  rules:
  - apiGroups: ["*"]
    resources: ["*"]
    verbs: ["*"]

  # 安全: 必要な権限のみ
  rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch"]

  【SecurityContextの設定】
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    allowPrivilegeEscalation: false
    readOnlyRootFilesystem: true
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
