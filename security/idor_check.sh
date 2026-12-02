#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
安全でない直接オブジェクト参照(IDOR)を検出します。
コマンド:
  scan <パス>  IDORスキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-639 Authorization Bypass Through User-Controlled Key
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "IDORスキャン: $path"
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
    (r'db\.\w+\.get\s*\(\s*request\.(args|GET|POST)\[', "DBクエリにユーザー入力IDを直接使用 (所有者確認なし)", "HIGH"),
    (r'find_by_id\s*\(\s*params\[:id\]\)', "Rails: params[:id]を認可チェックなしで使用", "HIGH"),
    (r'get_object_or_404.*pk\s*=\s*request\.(GET|POST)', "Django: 認可チェックなしのpkルックアップ", "HIGH"),
    (r'open\s*\(\s*f["\'].*\{.*id.*\}', "ユーザー制御IDでファイルパス構築", "CRITICAL"),
    (r'SELECT.*WHERE.*id\s*=\s*["\']?\s*\+\s*(?:user_id|item_id|doc_id)', "SQLでユーザー入力IDを連結 (認可なし)", "HIGH"),
    (r'/api/\w+/\$\{(?:req\.|request\.)', "APIエンドポイントでユーザー入力をIDとして使用", "MEDIUM"),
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
    print(f"    {CYAN}→ データ取得後にオーナーシップを検証してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.py" -o -name "*.rb" -o -name "*.js" -o -name "*.php" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にIDORリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "オーナーシップ検証を実装してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "IDOR修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【IDOR の修正】

  危険: IDで直接データ取得
    document = db.get(request.args['doc_id'])
    return document.content

  安全: オーナーシップ検証
    document = db.get(request.args['doc_id'])
    if document.owner_id != current_user.id:
        return 403  # Forbidden
    return document.content

  安全: クエリにユーザーIDを含める
    document = db.query(Document).filter(
        Document.id == doc_id,
        Document.owner_id == current_user.id
    ).first()
    if not document:
        return 404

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
