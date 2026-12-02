#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
readonly PROG_NAME=$(basename "$0")
readonly VERSION="1.0"
declare command_name="scan"

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [コマンド] [オプション]
アクセス制御不備の脆弱性を検出します。
コマンド:
  scan <パス>  コードスキャン (デフォルト)
  fix-guide    修正ガイドライン
オプション:
  -h, --help     このヘルプを表示
  -v, --version  バージョン情報を表示
脆弱性: CWE-284 アクセス制御不備, CWE-285 認可不備
EOF
}

cmd_scan() {
    local path="${1:-.}"
    log_info "アクセス制御不備スキャン: $path"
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
RED="\033[1;31m"; YELLOW="\033[1;33m"; CYAN="\033[1;36m"; RESET="\033[0m"; BOLD="\033[1m"
findings = []
for i, line in enumerate(lines, 1):
    s = line.rstrip()
    if s.lstrip().startswith('#'): continue
    patterns = [
        (r'@app\.route.*\n(?!.*@login_required|.*@requires_auth)', "ルートに認証デコレータなし (直後の行を確認)", "HIGH"),
        (r'db\.query.*WHERE.*id\s*=\s*\$(?:user_id|id|item_id)', "ユーザーIDチェックなしで直接オブジェクト参照", "HIGH"),
        (r'is_admin\s*=\s*True', "管理者フラグをハードコード", "HIGH"),
        (r'role\s*==\s*["\']admin["\']', "ハードコードされた権限チェック", "MEDIUM"),
        (r'user_id\s*=\s*request\.args\.get', "URLパラメータからユーザーIDを取得 (IDOR)", "HIGH"),
        (r'(?:file|path)\s*=\s*request\.(?:args|form)\.get.*(?!.*validate)', "未検証のファイルパスを使用", "HIGH"),
        (r'exec\s+as\s+(?:root|sudo)', "root権限で実行", "HIGH"),
        (r'sudo\s+-u\s+root', "sudo -u rootの使用", "HIGH"),
    ]
    for pat, desc, sev in patterns:
        if re.search(pat, s, re.IGNORECASE):
            findings.append((i, s.strip(), desc, sev))
            break
for lineno, line, desc, sev in findings:
    color = RED if sev in ("CRITICAL","HIGH") else YELLOW
    print(f"  {color}[{sev}]{RESET} 行{lineno:4d}: {desc}")
    print(f"    {BOLD}{line[:80]}{RESET}")
    print(f"    {CYAN}→ 認証・認可チェックを追加してください{RESET}")
PYEOF
)
        if [[ -n "$result" ]]; then
            (( issues++ ))
            printf "${C_BOLD}%s${C_RESET}\n" "$file"
            echo "$result"
            echo ""
        fi
    done < <(find "$path" \( -name "*.py" -o -name "*.sh" -o -name "*.php" \) -type f 2>/dev/null | sort)
    printf "スキャン完了: %d ファイル中 %d 件にアクセス制御問題\n" "$total" "$issues"
    [[ "$issues" -gt 0 ]] && log_error "アクセス制御を修正してください" || log_success "問題なし"
    echo ""
}

cmd_fix_guide() {
    log_info "アクセス制御修正ガイドライン"; echo ""
    cat <<'GUIDE'
  【Python Flask - 認証デコレータの使用】
  from functools import wraps
  def login_required(f):
      @wraps(f)
      def decorated(*args, **kwargs):
          if not current_user.is_authenticated:
              return redirect(url_for('login'))
          return f(*args, **kwargs)
      return decorated

  @app.route('/admin')
  @login_required
  @admin_required
  def admin_panel():
      ...

  【IDOR対策 - オブジェクトへのアクセス制御】
  危険:
    item = Item.query.get(request.args.get('id'))
  安全:
    item = Item.query.filter_by(
        id=request.args.get('id'),
        owner_id=current_user.id  # 所有者チェック
    ).first_or_404()

  【最小権限の原則】
  - ユーザーは必要な権限のみ付与
  - 管理者機能は別エンドポイントで分離
  - ロールベースアクセス制御 (RBAC) の実装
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
