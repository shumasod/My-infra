#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
プロトタイプ汚染の脆弱性を検出します。
コマンド:
  scan <パス>  プロトタイプ汚染スキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-1321 Prototype Pollution
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "プロトタイプ汚染スキャン: $path"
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
    (r'obj\[key\]\s*=\s*value', "動的キーによるオブジェクト設定 (__proto__インジェクション可能)", "HIGH"),
    (r'_\.merge\s*\(', "lodash _.merge() - プロトタイプ汚染リスク (untrusted入力に注意)", "HIGH"),
    (r'_\.defaultsDeep\s*\(', "lodash _.defaultsDeep() - プロトタイプ汚染リスク", "HIGH"),
    (r'_\.extend\s*\(', "lodash _.extend() - プロトタイプ汚染リスク", "MEDIUM"),
    (r'Object\.assign\s*\(\s*\{\s*\}\s*,\s*req\.(body|query|params)', "Object.assign()でリクエストデータをマージ", "HIGH"),
    (r'__proto__', "__proto__ への直接アクセス", "CRITICAL"),
    (r'constructor\s*\[.*\]\s*=', "constructorプロパティへの書き込み", "HIGH"),
    (r'JSON\.parse.*req\.(body|query)', "JSONパース後にオブジェクトマージ", "MEDIUM"),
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
    print(f"    {CYAN}→ Object.create(null) またはキーの検証を実施してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f \( -name "*.js" -o -name "*.ts" -o -name "*.mjs" \) 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にプロトタイプ汚染リスク\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "プロトタイプ汚染対策を実施してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "プロトタイプ汚染修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【プロトタイプ汚染の修正】

  危険: 動的キーでオブジェクト設定
    function merge(target, source) {
      for (let key in source) {
        target[key] = source[key];  // __proto__ が入る可能性
      }
    }

  安全: キーを検証してからマージ
    function safeMerge(target, source) {
      for (let key of Object.keys(source)) {
        if (key === '__proto__' || key === 'constructor') continue;
        target[key] = source[key];
      }
    }

  安全: Object.create(null) でプロトタイプなしオブジェクト
    const safeObj = Object.create(null);

  安全: JSON スキーマで入力検証
    const Ajv = require('ajv');
    const ajv = new Ajv();
    ajv.validate(schema, untrustedInput);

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
