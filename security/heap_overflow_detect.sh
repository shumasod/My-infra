#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
ヒープオーバーフロー脆弱性を検出します。
コマンド:
  scan <パス>  ヒープオーバーフロースキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-122 Heap-based Buffer Overflow, CWE-787 Out-of-bounds Write
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ヒープオーバーフロースキャン: $path"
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
    (r'\bmalloc\s*\(\s*\w*size\w*\s*\)', "malloc()でサイズ検証なし", "HIGH"),
    (r'\bstrcpy\s*\(', "strcpy() - バッファオーバーフロー可能 (strncpy使用を推奨)", "CRITICAL"),
    (r'\bsprintf\s*\(', "sprintf() - バッファオーバーフロー可能 (snprintf使用を推奨)", "HIGH"),
    (r'\bgets\s*\(', "gets() - 廃止関数 (fgets使用を推奨)", "CRITICAL"),
    (r'\bstrcat\s*\(', "strcat() - バッファオーバーフロー可能 (strncat使用を推奨)", "HIGH"),
    (r'read\s+\w+\s*$', "Shell read: -n オプションなし (入力長制限なし)", "MEDIUM"),
    (r'malloc\s*\(\s*atoi\b', "atoi()結果でmalloc (負数・オーバーフロー)", "HIGH"),
    (r'malloc\s*\(\s*strlen\b', "strlen()結果のみでmalloc (NUL終端+1が必要)", "MEDIUM"),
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
    print(f"    {CYAN}→ バッファサイズを検証し安全な代替関数を使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.c" -o -name "*.h" -o -name "*.sh" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にヒープオーバーフローリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "安全な関数に置き換えてください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "ヒープオーバーフロー修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【危険な関数から安全な代替へ】
    strcpy(dst, src)    → strncpy(dst, src, sizeof(dst)-1)
    strcat(dst, src)    → strncat(dst, src, sizeof(dst)-strlen(dst)-1)
    sprintf(buf, fmt)   → snprintf(buf, sizeof(buf), fmt)
    gets(buf)           → fgets(buf, sizeof(buf), stdin)

  【malloc のサイズ検証】
    // 危険
    char *p = malloc(user_size);
    // 安全
    if (user_size == 0 || user_size > MAX_SIZE) return NULL;
    char *p = malloc(user_size);
    if (!p) return NULL;

  【Shell: read の長さ制限】
    read -r -n 256 input  # 最大256文字に制限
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
