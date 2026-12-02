#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
安全でないファイルアップロードを検出します。
コマンド:
  scan <パス>  ファイルアップロード脆弱性スキャン (デフォルト)
  fix-guide    修正ガイドライン
脆弱性: CWE-434 危険なファイルタイプのアップロード許可
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ファイルアップロード脆弱性スキャン: $path"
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
    (r'allow.*(?:php|phtml|phar|cgi|exe|sh|py|rb|pl)', "危険なファイル拡張子を許可", "CRITICAL"),
    (r'mimetype.*(?:application/x-php|text/x-php)', "PHPのMIMEタイプを許可", "CRITICAL"),
    (r'upload.*(?:www|html|public|static|web).*root', "Webルートへのアップロード", "HIGH"),
    (r'move_uploaded_file.*\$_FILES.*name', "元のファイル名をそのまま使用 (パストラバーサルリスク)", "HIGH"),
    (r'getOriginalName\(\).*save', "元のファイル名でそのまま保存", "HIGH"),
    (r'max_size\s*=\s*\d{9,}', "ファイルサイズ制限なし/過大 (DoSリスク)", "MEDIUM"),
    (r'(?:file_ext|extension).*==.*(?:php|exe|sh)\b', "危険な拡張子チェックのみ (ブラックリスト方式)", "MEDIUM"),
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
    print(f"    {CYAN}-> ホワイトリスト方式でファイルタイプを検証してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.php" -o -name "*.sh" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にファイルアップロード脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "ファイルアップロード処理を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "安全なファイルアップロードガイドライン"
    echo ""
    cat <<'GUIDE'
  【安全なファイルアップロード実装】

  1. ホワイトリスト方式でMIMEタイプ検証:
    ALLOWED_MIME = {"image/jpeg", "image/png", "image/gif", "application/pdf"}
    if file.content_type not in ALLOWED_MIME:
        raise ValueError("許可されていないファイル形式")

  2. ファイル名のサニタイズ:
    import uuid, os
    ext = os.path.splitext(original_name)[1].lower()
    safe_name = str(uuid.uuid4()) + ext  # ランダムなファイル名

  3. アップロード先はWebルート外:
    UPLOAD_DIR = "/var/data/uploads"  # Webアクセス不可ディレクトリ

  4. ファイルサイズ制限:
    MAX_FILE_SIZE = 10 * 1024 * 1024  # 10MB

  5. マジックバイト検証 (MIMEスニッフィング):
    import magic
    mime = magic.from_buffer(file.read(2048), mime=True)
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
