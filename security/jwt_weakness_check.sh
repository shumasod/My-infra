#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
JWTセキュリティ脆弱性を検出します。
コマンド:
  scan <パス>              JWTセキュリティスキャン (デフォルト)
  decode-inspect <トークン>  JWTトークンの検査
  fix-guide                修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-347 署名検証不備, CWE-345 データ真正性不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "JWTセキュリティスキャン: $path"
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
    (r'jwt\.decode\(.*algorithms=\["none"\]', "JWTアルゴリズムにnoneを指定 (署名検証なし)", "CRITICAL"),
    (r'jwt\.decode\(.*verify\s*=\s*False', "JWT署名検証を無効化", "CRITICAL"),
    (r'jwt\.decode\([^)]+\)', "jwt.decode()の引数を確認 (algorithmsパラメータ必須)", "HIGH"),
    (r'(?:JWT_SECRET|jwt_secret)\s*=\s*["\'](?:secret|password|test|example|changeme)', "弱いJWTシークレット", "CRITICAL"),
    (r'sign\(.*\{\}\s*\)', "空のJWTペイロード", "MEDIUM"),
    (r'HS256.*(?:key|secret)\s*=\s*["\'].{1,8}["\']', "短すぎるJWTシークレット(8文字未満)", "HIGH"),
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
    print(f"    {CYAN}-> algorithmsを明示指定し、強力なシークレットを使用してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" -o -name "*.js" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にJWT脆弱性\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "JWT設定を修正してください" || log_success "脆弱性なし"
    echo ""
}

cmd_decode_inspect() {
    local token="${1:-}"
    [[ -z "$token" ]] && error_exit "JWTトークンを指定してください"
    log_info "JWTトークン検査"
    echo ""
    python3 - "$token" <<'PYEOF'
import sys, base64, json, time
token = sys.argv[1]
RED="\033[1;31m"; YELLOW="\033[1;33m"; GREEN="\033[1;32m"; RESET="\033[0m"; BOLD="\033[1m"
parts = token.split('.')
if len(parts) != 3:
    print(f"  {RED}エラー: 無効なJWT形式{RESET}")
    sys.exit(1)
def decode_part(p):
    p += '=' * (4 - len(p) % 4)
    try:
        return json.loads(base64.b64decode(p.replace('-','+').replace('_','/')))
    except:
        return {}
header = decode_part(parts[0])
payload = decode_part(parts[1])
print(f"  {BOLD}ヘッダー:{RESET}")
for k, v in header.items():
    color = RED if k == 'alg' and v in ('none',) else YELLOW if k == 'alg' and v in ('HS256',) else GREEN
    print(f"    {color}{k}: {v}{RESET}")
print(f"\n  {BOLD}ペイロード:{RESET}")
for k, v in payload.items():
    if k in ('exp','iat','nbf'):
        t = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(v)) if isinstance(v,int) else str(v)
        expired = k == 'exp' and isinstance(v,int) and v < time.time()
        color = RED if expired else GREEN
        print(f"    {color}{k}: {v} ({t}){RESET}")
    else:
        print(f"    {k}: {v}")
alg = header.get('alg','')
if alg == 'none':
    print(f"\n  {RED}警告: alg=none は署名検証なし (危険){RESET}")
elif alg in ('HS256','HS384','HS512'):
    print(f"\n  {YELLOW}注意: 対称鍵アルゴリズム ({alg}) - シークレット管理に注意{RESET}")
PYEOF
    echo ""
}

cmd_fix_guide() {
    log_info "JWT修正ガイドライン"
    echo ""
    cat <<'GUIDE'
  【JWT脆弱性の修正】
  危険: アルゴリズム未指定
    jwt.decode(token, secret)
  安全: アルゴリズム明示指定
    jwt.decode(token, secret, algorithms=["HS256"])
  危険: 署名検証無効
    jwt.decode(token, options={"verify_signature": False})
  安全: 強力なシークレット
    import secrets
    JWT_SECRET = secrets.token_hex(32)  # 256bit
GUIDE
    echo ""
}

parse_arguments() {
    [[ $# -eq 0 ]] && return 0
    case "$1" in scan|decode-inspect|fix-guide) command_name="$1"; shift ;; esac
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
        decode-inspect) cmd_decode_inspect "${POSITIONAL[0]:-}" ;;
        fix-guide) cmd_fix_guide ;;
        *) error_exit "不明なコマンド: $command_name" ;;
    esac
}
main "$@"
