#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
マスアサインメント脆弱性を検出します。
コマンド:
  scan <パス>  マスアサインメントスキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-915 Improperly Controlled Modification of Dynamically-Determined Attributes
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "マスアサインメントスキャン: $path"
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
    (r'User\.create\s*\(\s*params\b', "Rails: params をそのままcreate (permit()なし)", "CRITICAL"),
    (r'\.update\s*\(\s*request\.POST\b', "Django: request.POST を直接update", "HIGH"),
    (r'Object\.assign\s*\(\s*\w+\s*,\s*req\.body\b', "Node: req.body を直接Object.assign", "HIGH"),
    (r'model\.update_attributes\s*\(\s*params\b', "Rails: params を直接update_attributes", "CRITICAL"),
    (r'\.fill\s*\(\s*request\.(form|json|data)\b', "Flask: フォームデータを直接fill", "HIGH"),
    (r'setattr\s*\(\s*\w+\s*,\s*key\s*,\s*value\b', "Python: setattr で動的属性設定", "MEDIUM"),
    (r'for\s+\w+\s*,\s*\w+\s+in\s+request\.(form|json|POST)\.items', "リクエストデータをループでモデルに設定", "HIGH"),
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
    print(f"    {CYAN}→ 許可フィールドのホワイトリストを使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.py" -o -name "*.rb" -o -name "*.js" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にマスアサインメントリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "フィールドをホワイトリストで制限してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "マスアサインメント修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【マスアサインメントの修正】

  危険: 全フィールドを受け入れる
    user.update(request.POST)

  安全: 許可フィールドのみ
    ALLOWED_FIELDS = ['name', 'email', 'bio']
    safe_data = {k: v for k, v in request.POST.items() if k in ALLOWED_FIELDS}
    user.update(safe_data)

  Rails の場合:
    # 危険
    @user.update(params[:user])
    # 安全
    @user.update(params.require(:user).permit(:name, :email))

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
