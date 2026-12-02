#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
環境変数インジェクションを検出します。
コマンド:
  scan <パス>  環境変数インジェクションスキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-78 OSコマンドインジェクション (環境変数経由), CWE-454 外部制御変数
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "環境変数インジェクションスキャン: $path"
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
    (r'eval\s+"?export\s+\$', "eval export $var (環境変数インジェクション)", "CRITICAL"),
    (r'eval\s+"?\$\{?[A-Z_]+\}?\s*=', "eval での変数代入 (インジェクションリスク)", "CRITICAL"),
    (r'\(\s*\)\s*\{.*:.*\}.*;', "Shellshockパターン () { :; }; の疑い", "CRITICAL"),
    (r'env\s+\$\w+\s+\w+', "env $var command (環境変数経由コマンド実行)", "HIGH"),
    (r'export\s+\$\{?\w+\}?=\$\{?\w+\}?', "動的変数名でexport", "HIGH"),
    (r'(?:PATH|LD_PRELOAD|LD_LIBRARY_PATH)\s*=\s*\$(?:_GET|_POST|_REQUEST|user_input)', "PATH等の重要環境変数へのユーザー入力設定", "CRITICAL"),
    (r'os\.environ\[.*(user|input|request)', "ユーザー入力で環境変数を設定", "HIGH"),
    (r'putenv\s*\(\s*\$(?:user|input)', "ユーザー入力をputenv()で設定", "CRITICAL"),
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
    print(f"    {CYAN}-> ユーザー入力を環境変数名や値として使用しないでください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.sh" -o -name "*.py" -o -name "*.php" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件に環境変数インジェクションリスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "環境変数の扱いを修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "環境変数インジェクション修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【環境変数インジェクション対策】

  危険: ユーザー入力をevalで展開
    eval "export $user_input"

  安全: 許可リストで変数名を検証
    case "$var_name" in
        APP_MODE|LOG_LEVEL|MAX_CONN) export "$var_name=$value" ;;
        *) error_exit "許可されていない変数名: $var_name" ;;
    esac

  危険: Shellshock脆弱性
    () { :; }; malicious_command

  安全: Bashを最新バージョンに更新 (4.3以降でパッチ適用)
    bash --version

  危険: PATH操作
    export PATH="$user_input:$PATH"

  安全: 固定PATHを使用
    export PATH="/usr/local/bin:/usr/bin:/bin"

  Python:
    危険: os.environ[user_key] = user_value
    安全:
      ALLOWED_ENV_KEYS = {"APP_ENV", "LOG_LEVEL"}
      if key not in ALLOWED_ENV_KEYS:
          raise ValueError(f"不正な環境変数キー: {key}")
      os.environ[key] = value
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
