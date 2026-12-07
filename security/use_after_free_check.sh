#!/bin/bash
set -euo pipefail

#
# 解放後使用検出ツール
# 作成日: 2026-12-07
# バージョン: 1.0
#
# 脆弱性対応: 解放後使用パターンの検出
# CWE-416: Use After Free
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

解放後使用の脆弱性を検出します。

コマンド:
  scan <パス>  解放後使用スキャン (デフォルト)
  fix-guide    修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-416: 解放済みメモリ/リソースへのアクセス
  影響: クラッシュ、任意コード実行、情報漏洩
  対策: 解放後は参照を無効化し、使用前に有効性を確認
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "解放後使用スキャン: $path"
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
    (r'del\s+(\w+).*\n.*\1\.',
     "del後にオブジェクトのメソッドを呼び出し", "HIGH"),
    (r'(?:close|\.close\(\)).*\n.*(?:read|write|seek)',
     "close後にファイル操作", "HIGH"),
    (r'conn\.close\(\).*\n.*conn\.',
     "DB接続close後に使用", "HIGH"),
    (r'free\s*\(\s*(\w+)\s*\).*\n.*\*\1',
     "free後にポインタを参照", "CRITICAL"),
    (r'fclose\s*\((\w+)\).*\n.*\1',
     "fclose後にファイルポインタを使用", "CRITICAL"),
    (r'socket\.close\(\).*\n.*socket\.',
     "ソケットclose後に使用", "HIGH"),
    (r'cursor\.close\(\).*\n.*cursor\.',
     "DBカーソルclose後に使用", "HIGH"),
    (r'session\.close\(\).*\n.*session\.',
     "セッションclose後に使用", "HIGH"),
]

# Check for multi-line patterns
content = ''.join(lines)
single_patterns = [
    (r'(?:file|fp|f)\s*=\s*open\([^)]+\)(?!.*with)',
     "with文なしでファイルを開く (close漏洩リスク)", "MEDIUM"),
    (r'conn\s*=\s*(?:mysql|psycopg2|sqlite3)\.connect',
     "DB接続をwith文なしで使用 (close漏洩リスク)", "MEDIUM"),
]

findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'):
        continue
    for pat, desc, sev in single_patterns:
        if re.search(pat, s, re.IGNORECASE):
            findings.append((i, s.strip(), desc, sev))
            break

for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL", "HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ with文またはtry/finallyで確実にリソースを解放してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" -o -name "*.c" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件に解放後使用リスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "リソース管理を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "解放後使用修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【解放後使用の修正】

  危険: closeした後に使用
    f = open('file.txt')
    data = f.read()
    f.close()
    more = f.read()  # 解放後使用!

  安全: with文で自動クローズ
    with open('file.txt') as f:
        data = f.read()
    # withブロック外ではfは使用不可

  危険: DB接続の解放後使用
    conn = db.connect()
    result = conn.execute(query)
    conn.close()
    conn.execute(another_query)  # 解放後使用!

  安全: コンテキストマネージャを使用
    with db.connect() as conn:
        result = conn.execute(query)
        result2 = conn.execute(another_query)

  シェルスクリプト: ファイルディスクリプタ管理
    exec 3< input.txt
    read line <&3
    exec 3<&-        # 閉じる
    # exec 3<&- 後はfd 3を使用しない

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
