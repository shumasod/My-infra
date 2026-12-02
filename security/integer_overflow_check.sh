#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
整数オーバーフロー脆弱性を検出します。
コマンド:
  scan <パス>  整数オーバーフロースキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-190 整数オーバーフロー, CWE-191 整数アンダーフロー
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "整数オーバーフロースキャン: $path"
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
    (r'(?:size|len|count|num)\s*\*\s*(?:size|len|count|num)(?!\s*[<>]=?\s*\d)', "サイズ乗算に境界チェックなし (オーバーフローリスク)", "HIGH"),
    (r'malloc\s*\(\s*\w+\s*\*\s*\w+\s*\)', "malloc()での乗算計算 (オーバーフローリスク)", "HIGH"),
    (r'(?:int|short)\s+\w+\s*=\s*\w+\s*\+\s*\w+(?!\s*;?\s*if)', "整数加算の境界チェックなし", "MEDIUM"),
    (r'(?:\$\w+)\s*\+\s*(?:\$\w+)\s*>\s*(?:2147483647|0x7fffffff|INT_MAX)', "INT_MAX超過チェック (符号付き整数)", "MEDIUM"),
    (r'declare\s+-i.*=.*\*', "bashの整数乗算 (オーバーフロー可能)", "LOW"),
    (r'(?:array|buf|buffer)\[(?:\w+\s*[\+\-\*]\s*\w+)\](?!\s*=)', "動的インデックスのバッファアクセス", "MEDIUM"),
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
    print(f"    {CYAN}-> 演算前に境界チェックを実装してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.c" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件に整数オーバーフローリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "整数演算の境界チェックを実装してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "整数オーバーフロー修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【整数オーバーフロー対策】

  Bash - 安全な整数演算:
    # 危険: 境界チェックなし
    declare -i total=$(( count * size ))

    # 安全: 事前チェック
    if (( count > 0 && size > 2147483647 / count )); then
        error_exit "整数オーバーフロー: count=$count size=$size"
    fi
    declare -i total=$(( count * size ))

  Python - オーバーフローなし (任意精度):
    # Pythonの整数は自動的に拡張されるため基本的に安全
    # ただし、外部システム(C拡張、ネットワーク)への渡し方に注意
    if size > 2**31 - 1:
        raise OverflowError("32bit整数範囲を超えています")

  一般的な対策:
    1. 乗算前に各オペランドの最大値を確認
    2. 信頼できないユーザー入力は上限を設定
    3. C言語ではchecked_integerライブラリを使用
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
