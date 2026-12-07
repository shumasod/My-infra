#!/bin/bash
set -euo pipefail

#
# ディレクトリリスティング検出ツール
# 作成日: 2026-12-07
# バージョン: 1.0
#
# 脆弱性対応: ディレクトリリスティングの検出と防止
# CWE-548: Exposure of Information Through Directory Listing
#

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]

ディレクトリリスティング脆弱性を検出します。

コマンド:
  scan <パス>    設定ファイルスキャン (デフォルト)
  check <URL>    Webサーバーのディレクトリリスティング確認
  sensitive      機密ディレクトリの露出チェック
  fix-guide      修正ガイドラインの表示

オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示

脆弱性概要:
  CWE-548: ディレクトリリスティングによる情報漏洩
  CWE-200: 認証なしの機密情報露出
  危険: .git/ .env backup/ uploads/ が外部アクセス可能
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "ディレクトリリスティング設定スキャン: $path"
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
    (r'Options\s+.*\+Indexes', "Apache: Indexes オプション有効 (ディレクトリ一覧表示)", "HIGH"),
    (r'autoindex\s+on', "Nginx: autoindex on (ディレクトリ一覧表示)", "HIGH"),
    (r'Options\s+Indexes', "Apache: Indexes オプション有効", "HIGH"),
    (r'Directory.*Indexes.*AllowOverride', "Apacheディレクトリ設定でIndexes許可", "MEDIUM"),
    (r'<\s*Directory.*>\s*\n.*Indexes', "ApacheのDirectoryブロックでIndexes", "HIGH"),
    (r'fancyindex\s+on', "Nginx fancyindex有効 (ディレクトリ一覧)", "HIGH"),
    (r'deny\s+from\s+none.*allow\s+from\s+all', "全員にアクセス許可 (制限なし)", "MEDIUM"),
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
    print(f"    {CYAN}→ ディレクトリリスティングを無効にしてください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.conf" -o -name ".htaccess" -o -name "nginx.conf" \) -type f 2>/dev/null | sort)

    printf "スキャン完了: %d ファイル中 %d 件にディレクトリリスティング設定\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "ディレクトリリスティングを無効にしてください" || log_success "問題なし"
    echo ""
}

cmd_check() {
    local url="${1:-}"
    [[ -z "$url" ]] && error_exit "URLを指定してください"

    log_info "ディレクトリリスティング確認: $url"
    echo ""

    if ! command -v curl &>/dev/null; then
        error_exit "curl がインストールされていません"
    fi

    local response
    response=$(curl -s --max-time 10 -w "%{http_code}" "$url" 2>/dev/null) || {
        log_error "接続失敗: $url"
        return 1
    }

    local http_code="${response: -3}"
    local body="${response%???}"

    if echo "$body" | grep -qi "Index of\|Parent Directory\|<title>Directory listing"; then
        printf "  ${C_RED}[危険]${C_RESET} ディレクトリリスティングが有効: %s\n" "$url"
        echo "  → Webサーバーの設定を修正してください"
    elif [[ "$http_code" == "403" ]]; then
        printf "  ${C_GREEN}[OK  ]${C_RESET} アクセス禁止 (403): %s\n" "$url"
    elif [[ "$http_code" == "404" ]]; then
        printf "  ${C_GREEN}[OK  ]${C_RESET} 存在しない (404): %s\n" "$url"
    else
        printf "  ${C_YELLOW}[要確認]${C_RESET} HTTP %s: %s\n" "$http_code" "$url"
    fi
    echo ""
}

cmd_sensitive() {
    log_info "機密ディレクトリ露出チェック"
    echo ""

    local base_url="${1:-http://localhost}"
    local sensitive_paths=(
        "/.git/"
        "/.env"
        "/backup/"
        "/backups/"
        "/uploads/"
        "/config/"
        "/admin/"
        "/logs/"
        "/.DS_Store"
        "/wp-config.php"
        "/phpinfo.php"
    )

    local exposed=0
    for path in "${sensitive_paths[@]}"; do
        local full_url="${base_url}${path}"
        local code
        code=$(curl -s --max-time 5 -o /dev/null -w "%{http_code}" "$full_url" 2>/dev/null) || continue

        if [[ "$code" == "200" || "$code" == "301" || "$code" == "302" ]]; then
            printf "  ${C_RED}[露出]${C_RESET} HTTP %s: %s\n" "$code" "$full_url"
            (( exposed++ ))
        else
            printf "  ${C_GREEN}[安全]${C_RESET} HTTP %s: %s\n" "$code" "$full_url"
        fi
    done

    echo ""
    [[ "$exposed" -gt 0 ]] && log_error "$exposed 個の機密パスが露出しています" || log_success "機密パスへのアクセスはブロックされています"
    echo ""
}

cmd_fix_guide() {
    log_info "ディレクトリリスティング修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【Apache - ディレクトリリスティング無効化】

  /etc/apache2/apache2.conf または .htaccess:
    危険: Options +Indexes
    安全: Options -Indexes

  全体的な無効化:
    <Directory />
        Options -Indexes
        AllowOverride None
    </Directory>

  機密ファイルへのアクセス禁止:
    <FilesMatch "^\.">
        Order allow,deny
        Deny from all
    </FilesMatch>

  【Nginx - ディレクトリリスティング無効化】

    server {
        # ディレクトリリスティング無効 (デフォルト)
        autoindex off;

        # .git や .env へのアクセスを拒否
        location ~ /\. {
            deny all;
        }

        # バックアップファイルを拒否
        location ~* \.(bak|sql|tar|gz|zip)$ {
            deny all;
        }
    }

  【機密ディレクトリの保護】
    # Webルートから機密ファイルを外部に移動
    # /var/www/html/ の外に設定ファイルを配置

GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in
        scan|check|sensitive|fix-guide)
            command_name="$1"; shift ;;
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
        scan)      cmd_scan      "${POSITIONAL[0]:-.}" ;;
        check)     cmd_check     "${POSITIONAL[0]:-}" ;;
        sensitive) cmd_sensitive "${POSITIONAL[0]:-http://localhost}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}

main "$@"
