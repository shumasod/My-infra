#!/bin/bash
set -euo pipefail

#
# 型混乱脆弱性検出ツール
# 作成日: 2026-12-07
# バージョン: 1.0
#
# 脆弱性対応: 型混乱・型強制による脆弱性の検出
# CWE-843: Access of Resource Using Incompatible Type
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

型混乱の脆弱性を検出します。

コマンド:
  scan <パス>  型混乱脆弱性スキャン (デフォルト)
  fix-guide    修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-843: 互換性のない型によるリソースアクセス
  影響: セキュリティ検証のバイパス、論理バグ
  例: PHP loose comparison (0 == "admin"), シェルの数値/文字列比較
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "型混乱脆弱性スキャン: $path"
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

RED    = "\033[1;31m"
YELLOW = "\033[1;33m"
CYAN   = "\033[1;36m"
RESET  = "\033[0m"
BOLD   = "\033[1m"

patterns = [
    # シェル: 数値比較と文字列比較の混在
    (r'if\s+\[\s+"\$\w+"\s*==\s*[0-9]', "文字列演算子で数値を比較 (== は文字列比較)", "MEDIUM"),
    (r'if\s+\[\s+\$\w+\s+-eq\s+["\']', "数値演算子で文字列と比較", "MEDIUM"),
    (r'if\s+\[\[\s+\$\w+\s*==\s*[0-9]+\s*\]\]', "[[ ]] で数値を文字列として比較", "LOW"),
    # Python: is vs == の混用
    (r'\bif\s+\w+\s+is\s+["\']', "Python: is で文字列と比較 (== を使用すべき)", "HIGH"),
    (r'\bif\s+\w+\s+is\s+[0-9]', "Python: is で数値と比較 (== を使用すべき)", "HIGH"),
    # PHP loose comparison
    (r'if\s*\(\s*\$\w+\s*==\s*(?:0|false|null|"")', "PHP loose comparison (=== を使用すべき)", "HIGH"),
    (r'if\s*\(\s*\$\w+\s*!=\s*(?:0|false|null|"")', "PHP loose comparison with != (!=== を使用すべき)", "HIGH"),
    # JSON type coercion
    (r'json_decode.*==\s*true', "JSONデコード結果をboolとloose比較", "MEDIUM"),
    (r'json\s*\[\s*["\w]+\s*\]\s*==\s*(?:true|false|0|1|null)', "JSON値をloose比較", "MEDIUM"),
    # シェル: 未クォートの変数展開
    (r'if\s+\[\s+\$[A-Za-z_]\w*\s+', "変数がクォートなし (空文字や特殊値で型混乱)", "LOW"),
]

findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'):
        continue
    for pat, desc, sev in patterns:
        if re.search(pat, s, re.IGNORECASE):
            findings.append((i, s.strip(), desc, sev))
            break

for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL", "HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ 厳密な型比較を使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.php" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件に型混乱リスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "厳密な型比較に修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "型混乱修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【シェルスクリプト - 型比較の修正】

  数値比較: -eq, -ne, -lt, -gt, -le, -ge
    危険: if [ "$count" == "0" ]   # 文字列として比較
    安全: if [ "$count" -eq 0 ]    # 数値として比較

  文字列比較: ==, !=
    危険: if [ $name -eq "admin" ]  # 数値演算子
    安全: if [ "$name" = "admin" ]  # 文字列演算子(クォートあり)

  変数は常にクォート:
    危険: if [ $var = "value" ]
    安全: if [ "$var" = "value" ]

  【Python - 型比較の修正】

  is は同一オブジェクトの確認用 (None, True, False のみ使用可):
    危険: if result is "success"
    安全: if result == "success"

    安全: if result is None    # Noneとの比較はisを使用
    安全: if result is True    # bool定数との比較

  【PHP - 型比較の修正】

  === は型と値の両方を比較:
    危険: if ($input == 0)    # "admin" == 0 → true!
    安全: if ($input === 0)   # 型も一致する必要あり

    危険: if ($result == false)
    安全: if ($result === false)

GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in
        scan|fix-guide) command_name="$1"; shift ;;
    esac
    local positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)    show_usage; exit 0 ;;
            -v|--version) echo "$PROG_NAME version $VERSION"; exit 0 ;;
            -*) error_exit "不明なオプション: $1" ;;
            *)  positional+=("$1"); shift ;;
        esac
    done
    POSITIONAL=("${positional[@]+"${positional[@]}"}")
}

declare -a POSITIONAL=()

main() {
    parse_arguments "$@"
    case "$command_name" in
        scan)      cmd_scan "${POSITIONAL[0]:-.}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}

main "$@"
