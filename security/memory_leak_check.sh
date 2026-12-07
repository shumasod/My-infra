#!/bin/bash
set -euo pipefail

#
# メモリ・リソースリーク検出ツール
# 作成日: 2026-12-07
# バージョン: 1.0
#
# 脆弱性対応: メモリ・リソースリークの検出と防止
# CWE-401: Missing Release of Memory after Effective Lifetime
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

メモリ・リソースリークを検出します。

コマンド:
  scan <パス>  リソースリークスキャン (デフォルト)
  tmpfiles     一時ファイルリークチェック
  fix-guide    修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-401: メモリの解放漏れ
  CWE-772: リソースの解放漏れ
  影響: メモリ枯渇、ファイルディスクリプタ枯渇、DoS
  対策: with文、try/finally、trapによる確実な解放
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "リソースリークスキャン: $path"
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

RED    = "\033[1;31m"
YELLOW = "\033[1;33m"
CYAN   = "\033[1;36m"
RESET  = "\033[0m"
BOLD   = "\033[1m"

findings = []
ext = filepath.rsplit('.', 1)[-1] if '.' in filepath else ''

for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'):
        continue

    # Python: open without with
    if ext == 'py':
        if re.search(r'=\s*open\(', s) and not re.search(r'with\s+open', s):
            if not re.search(r'^\s*#', s):
                findings.append((i, s.strip(), "with文なしでファイルを開く (close漏れリスク)", "MEDIUM"))

        # requests session not closed
        if re.search(r'requests\.(get|post|put|delete)\(', s):
            if not re.search(r'with\s+requests\.Session', content):
                findings.append((i, s.strip(), "requestsセッションが解放されない可能性", "LOW"))

        # Thread not joined
        if re.search(r'Thread\(.*\)\.start\(\)', s):
            findings.append((i, s.strip(), "スレッドをjoinせず開始 (リソース漏れ)", "LOW"))

    # Shell: temp files without cleanup
    if ext == 'sh' or filepath.endswith('.sh'):
        if re.search(r'mktemp\b', s) and 'trap' not in content:
            findings.append((i, s.strip(), "mktemp使用だがtrap cleanupなし (一時ファイル漏れ)", "MEDIUM"))

        if re.search(r'>\s*/tmp/\w', s):
            if 'trap' not in content and 'rm' not in content[content.find(s):content.find(s)+200]:
                findings.append((i, s.strip(), "/tmpへの書き込みだがクリーンアップなし", "MEDIUM"))

    # DB connection
    if re.search(r'(?:mysql|psycopg2|pymysql)\.connect\(', s):
        if not re.search(r'with\s+\w+\.connect', content) and not re.search(r'\.close\(\)', content):
            findings.append((i, s.strip(), "DB接続がcloseされない可能性", "HIGH"))

for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL", "HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ with文またはtry/finallyで確実に解放してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件にリソースリークリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "リソース管理を修正してください" || log_success "問題なし"
    echo ""
}

cmd_tmpfiles() {
    log_info "一時ファイルリークチェック"
    echo ""

    local leaked=0
    while IFS= read -r tmpfile; do
        local age_hours
        age_hours=$(( ( $(date +%s) - $(stat -c %Y "$tmpfile" 2>/dev/null || echo 0) ) / 3600 ))
        if [[ "$age_hours" -gt 24 ]]; then
            printf "  ${C_YELLOW}[古い一時ファイル]${C_RESET} %s (%d時間前)\n" "$tmpfile" "$age_hours"
            (( leaked++ ))
        fi
    done < <(find /tmp -maxdepth 1 -name "tmp.*" -o -name "*.tmp" 2>/dev/null | head -50)

    echo ""
    [[ "$leaked" -gt 0 ]] && log_warning "$leaked 個の古い一時ファイルが存在します" || log_success "古い一時ファイルなし"
    echo ""
}

cmd_fix_guide() {
    log_info "リソースリーク修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【Python - リソースリーク修正】

  ファイル:
    危険: f = open('file.txt'); data = f.read()  # close漏れ
    安全: with open('file.txt') as f: data = f.read()

  DB接続:
    危険: conn = db.connect(); conn.execute(query)
    安全: with db.connect() as conn: conn.execute(query)

  HTTP接続:
    危険: requests.get(url)  # 毎回新規接続
    安全:
      with requests.Session() as s:
          s.get(url)

  【シェルスクリプト - 一時ファイル管理】

  安全なパターン:
    #!/bin/bash
    TMPFILE=$(mktemp)                    # 安全な一時ファイル作成
    trap 'rm -f "$TMPFILE"' EXIT INT TERM  # 確実なクリーンアップ

    echo "data" > "$TMPFILE"
    process_file "$TMPFILE"
    # EXIT trapで自動削除

  【メモリ使用量監視】
    # プロセスのメモリ使用量確認
    ps aux --sort=-%mem | head -10

    # ファイルディスクリプタリーク確認
    ls -la /proc/$$/fd | wc -l

GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in
        scan|tmpfiles|fix-guide) command_name="$1"; shift ;;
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
        tmpfiles)  cmd_tmpfiles ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}

main "$@"
