#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
正規表現DoS(ReDoS)の脆弱性を検出します。
コマンド:
  scan <パス>  ReDoS脆弱性スキャン (デフォルト)
  test <正規表現>  正規表現の安全性テスト
  fix-guide    修正ガイドライン
脆弱性: CWE-1333 正規表現のカタストロフィックバックトラッキング
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ReDoS脆弱性スキャン: $path"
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
# ReDoS危険パターン
redos_patterns = [
    (r'\([^)]*\+\)[+*]', "ネスト量指定子 (a+)+ パターン (指数的バックトラッキング)", "CRITICAL"),
    (r'\([^)]*\*\)[+*]', "ネスト量指定子 (a*)* パターン", "CRITICAL"),
    (r'\([^)]*\+\)\{', "ネスト量指定子 (a+){n} パターン", "HIGH"),
    (r'\(\.\+\)\+', "(.+)+ パターン (ReDoS危険)", "CRITICAL"),
    (r'\(\.\*\)\*', "(.*)*  パターン (ReDoS危険)", "CRITICAL"),
    (r'(?:\w+\s*){10,}', "長い繰り返しグループ (パフォーマンス問題)", "MEDIUM"),
]
# 危険な正規表現の使用
usage_patterns = [
    (r're\.(?:match|search|findall)\s*\(\s*["\'][^"\']*(?:\+|\*)[^"\']*(?:\+|\*)', "潜在的ReDoSパターンの使用", "HIGH"),
    (r'=~\s*/[^/]*(?:\+|\*)[^/]*(?:\+|\*)[^/]*/', "シェルの複雑な正規表現マッチ", "MEDIUM"),
]
findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'): continue
    for pat, desc, sev in redos_patterns + usage_patterns:
        if re.search(pat, s):
            findings.append((i, s.strip(), desc, sev))
            break
for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL","HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}-> 量指定子のネストを避け、アトミックグループを使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" -o -name "*.js" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にReDoS脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "正規表現を見直してください" || log_success "問題なし"
    echo ""
}

cmd_test() {
    local pattern="${1:-}"
    [[ -z "$pattern" ]] && error_exit "正規表現パターンを指定してください"
    log_info "正規表現安全性テスト: $pattern"
    echo ""
    python3 - "$pattern" <<'PYEOF'
import sys, re, time
pattern = sys.argv[1]
RED="\033[1;31m"; GREEN="\033[1;32m"; YELLOW="\033[1;33m"; RESET="\033[0m"
test_inputs = [
    "a" * 10,
    "a" * 20,
    "a" * 30,
    "aaa" + "b" * 5,
]
print(f"  パターン: {pattern}")
print(f"  テスト中...\n")
times = []
for inp in test_inputs:
    start = time.perf_counter()
    try:
        re.match(pattern, inp, re.TIMEOUT if hasattr(re, 'TIMEOUT') else 0)
    except:
        pass
    elapsed = (time.perf_counter() - start) * 1000
    times.append(elapsed)
    print(f"  入力長{len(inp):3d}: {elapsed:.3f}ms")
if len(times) > 1 and times[-1] > times[0] * 10:
    print(f"\n  {RED}警告: 入力長に対して実行時間が指数的に増加 (ReDoS疑い){RESET}")
else:
    print(f"\n  {GREEN}問題なし: 実行時間は線形的{RESET}")
PYEOF
    echo ""
}

cmd_fix_guide() {
    log_info "ReDoS修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【ReDoS脆弱性の修正】

  危険なパターン (カタストロフィックバックトラッキング):
    (a+)+       -> 入力 "aaa...b" で指数的に遅くなる
    (a|a)+      -> 曖昧な選択肢
    (.+)*       -> 任意文字の無限ネスト

  安全な代替:
    危険: (a+)+
    安全: a+  (ネストなし)

    危険: (\w+\s*)+
    安全: \w+(\s+\w+)*  (バックトラックしにくい構造)

  対策:
    1. タイムアウトを設定する
       re.match(pattern, text, timeout=1.0)  # Python 3.11+
    2. 入力長を制限する
       if len(user_input) > 1000: raise ValueError("入力が長すぎます")
    3. safe-regex等のライブラリで検証する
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
