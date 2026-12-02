#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
Terraformセキュリティ設定ミスを検出します。
コマンド:
  scan <パス>  Terraformファイルスキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-732 不適切な権限設定, CWE-284 アクセス制御不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "Terraformセキュリティスキャン: $path"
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
    (r'acl\s*=\s*"public-read"', "S3バケットが公開読み取り可能", "CRITICAL"),
    (r'acl\s*=\s*"public-read-write"', "S3バケットが公開読み書き可能", "CRITICAL"),
    (r'cidr_blocks\s*=\s*\["0\.0\.0\.0/0"\]', "セキュリティグループが全IPを許可", "HIGH"),
    (r'publicly_accessible\s*=\s*true', "RDSが公開アクセス可能", "CRITICAL"),
    (r'deletion_protection\s*=\s*false', "削除保護が無効", "HIGH"),
    (r'encrypted\s*=\s*false', "暗号化が無効", "HIGH"),
    (r'storage_encrypted\s*=\s*false', "ストレージ暗号化が無効", "HIGH"),
    (r'(?:password|secret|api_key)\s*=\s*"[^"$][^"]*"', "Terraformに平文の機密情報", "CRITICAL"),
    (r'multi_az\s*=\s*false', "マルチAZが無効 (可用性リスク)", "MEDIUM"),
    (r'skip_final_snapshot\s*=\s*true', "最終スナップショットをスキップ", "HIGH"),
    (r'enable_dns_hostnames\s*=\s*false', "DNSホスト名が無効", "LOW"),
    (r'force_destroy\s*=\s*true', "強制削除が有効 (データ損失リスク)", "HIGH"),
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
    print(f"    {CYAN}→ セキュアな設定に変更してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" -type f -name "*.tf" 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にTerraform設定問題\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "Terraform設定を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "Terraformセキュリティ修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【安全なAWS S3設定】
  resource "aws_s3_bucket" "example" {
    bucket = "my-bucket"
  }
  resource "aws_s3_bucket_acl" "example" {
    bucket = aws_s3_bucket.example.id
    acl    = "private"  # publicにしない
  }

  【安全なRDS設定】
  resource "aws_db_instance" "example" {
    publicly_accessible   = false
    storage_encrypted     = true
    deletion_protection   = true
    skip_final_snapshot   = false
    multi_az              = true
    password              = var.db_password  # 変数を使用
  }

  【機密情報はvariablesとenv varで管理】
  variable "db_password" {
    sensitive = true
  }
  # TF_VAR_db_password=... terraform apply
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
