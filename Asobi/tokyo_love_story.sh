#!/bin/bash
set -euo pipefail
shopt -s extglob

#
# 東京ラブストーリー - カンチ！カンチ！カンチ！
# 作成日: 2026-03-23
# バージョン: 3.7
#
# 赤名リカが永尾完治（カンチ）を呼び続けるドラマ風シェルスクリプト
# v2.0: 新カラー・演出ヘルパー関数を追加、描写を全面強化
# v2.1: --fast オプション追加、物語の細部（ストーリービート）を拡充
# v2.2: 表示オプション（--no-color / --no-art / --speed / --from / --to / --synopsis）を追加、物語の細部をさらに拡充
# v2.3: --reduced-motion / --plain / --seed / --check / --extras を追加、番外編（三上・さとみ）の枠を用意
# v2.4: --menu / --step / --transcript / --theme / --cast / --credits / --no-clear / --random-beat / --quiet と環境変数 TLS_OPTS を追加
# v2.5: --completion / --man / --stats / --verify-art / --repeat を追加、--scene のカンマ区切り指定、--check -q、--from の番外編対応
# v2.6: 番外編12「少女のころのリカ」・番外編13「少年のころのカンチ」を追加
# v2.7: 番外編14「喫茶店の主人」・番外編15「駅員の日誌」を追加
# v2.8: 番外編16「手紙の旅」・番外編17「傘の旅」を追加
# v2.9: 番外編18「新聞配達の朝」・番外編19「窓辺の植木鉢」を追加
# v3.0: 番外編20「公園のベンチ」・番外編21「ラジオの夜」を追加
# v3.1: 番外編22「古い写真館」・番外編23「商店街の夕暮れ」を追加
# v3.2: 番外編24「銭湯の湯気」・番外編25「終電後の改札」を追加
# v3.3: 番外編26「屋上の洗濯物」・番外編27「古本屋の午後」を追加
# v3.4: 番外編28「夜行バスの窓」・番外編29「縁側の夏」を追加
# v3.5: 番外編30「港の朝市」・番外編31「灯台守の手紙」を追加
# v3.6: --menu を番号入力に対応、番外編32「雪の朝」・番外編33「引っ越しの日」を追加
# v3.7: 番外編34「放課後の教室」・番外編35「夜の図書館」を追加
#

# 共通ライブラリの読み込み
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# ===== 設定（定数） =====
readonly PROG_NAME=$(basename "$0")
readonly VERSION="3.7"

# 高速モード（--fast）: 待機時間を省略する
declare g_fast=false

# アスキーアートを表示しない（--no-art）
declare g_no_art=false

# 点滅・雨・ハートなどの動く演出を静止表示にする（--reduced-motion）
declare g_reduced_motion=false

# 再生速度の倍率（--speed）: 2 なら 2 倍速、0.5 なら半分の速さ
declare g_speed="1"
declare -A g_delay_cache=()

# 色なしモード（--no-color / 環境変数 NO_COLOR）
declare g_no_color=false
if [[ -n "${NO_COLOR:-}" ]]; then
    g_no_color=true
fi

# ドラマ専用カラー（既定は classic。--theme で起動時に差し替え、apply_theme の最後で readonly にする）
declare C_RIKA='\033[1;95m'       # リカ（明るいマゼンタ）
declare C_KANCHI='\033[1;34m'     # カンチ（青）
declare C_NARR='\033[0;37m'       # ナレーション（グレー）
declare C_SCENE='\033[1;33m'      # シーン（黄色）
declare C_HEART='\033[1;31m'      # ハート（赤）
declare C_TITLE='\033[1;96m'      # タイトル（シアン）
declare C_PINK='\033[38;5;213m'   # ピンク（256色）
declare C_SKY='\033[38;5;117m'    # 空色（256色）

# v2.0 追加カラー
declare C_SUNSET='\033[38;5;214m'  # 夕焼けオレンジ
declare C_NIGHT='\033[38;5;55m'    # 夜空の深紫
declare C_GOLD='\033[38;5;226m'    # 金色
declare C_SAKURA='\033[38;5;218m'  # 桜色
declare C_TEAR='\033[38;5;153m'    # 涙・水色
declare C_SHADOW='\033[38;5;240m'  # 影（暗灰）
declare C_NEON='\033[38;5;201m'    # ネオン紫

# v2.1 追加カラー（登場人物）
declare C_SATOMI='\033[38;5;223m'  # さとみ（やわらかな桃色）
declare C_MIKAMI='\033[38;5;108m'  # 三上（落ち着いた緑）

# ===== ヘルパー関数 =====

# セリフだけを表示する（--quiet）: ナレーション・アート・演出を省く
declare g_quiet=false

# 画面クリアを行わない（--no-clear）
declare g_no_clear=false

# --no-clear のときは画面をクリアしない（組み込みの clear を関数で包む）
clear() {
    if [[ "$g_no_clear" == true ]]; then
        return 0
    fi
    command clear "$@"
}

# 台本（--transcript）の出力先ファイル記述子。空のときは何も書かない
declare g_transcript_fd=""

# 台本に 1 行追記する（色指定は取り除く。eval は使わない）
transcript_line() {
    if [[ -n "$g_transcript_fd" ]]; then
        printf '%s\n' "${1//\\033\[+([0-9;])m/}" >&"$g_transcript_fd"
    fi
    return 0
}

# 高速モード時は待機を省略する（組み込みの sleep を関数で包む）
sleep() {
    if [[ "$g_fast" == true ]]; then
        return 0
    fi
    if [[ "$g_speed" != "1" ]]; then
        local d="$1"
        if [[ -z "${g_delay_cache[$d]+x}" ]]; then
            g_delay_cache[$d]=$(awk -v d="$d" -v s="$g_speed" 'BEGIN { printf "%.4f", d / s }')
        fi
        command sleep "${g_delay_cache[$d]}"
        return 0
    fi
    command sleep "$@"
}

# 色なしモードでは echo の出力から ANSI カラー指定（\033[...m）を取り除く
echo() {
    if [[ "$g_no_color" == true ]]; then
        local -a args=()
        local a
        for a in "$@"; do
            args+=("${a//\\033\[+([0-9;])m/}")
        done
        builtin echo ${args[@]+"${args[@]}"}
        return
    fi
    builtin echo "$@"
}

# タイプライター効果
typewriter() {
    local text="$1"
    local delay="${2:-0.05}"
    local color="${3:-$C_RESET}"
    echo -ne "$color"
    while IFS= read -rn1 char; do
        echo -ne "$char"
        sleep "$delay"
    done <<< "$text"
    echo -e "$C_RESET"
}

# タイプライター効果（改行なし）
typewriter_inline() {
    local text="$1"
    local delay="${2:-0.05}"
    local color="${3:-$C_RESET}"
    echo -ne "$color"
    while IFS= read -rn1 char; do
        echo -ne "$char"
        sleep "$delay"
    done <<< "$text"
    echo -ne "$C_RESET"
}

# ドラマチック休止
pause() {
    sleep "${1:-1}"
}

# シーン区切り
scene_break() {
    echo ""
    echo -e "${C_SCENE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    echo ""
    pause 0.8
}

# 章見出し（上下に区切り線を引いて見出しを表示する）
chapter_title() {
    transcript_line ""
    transcript_line "■ $1"
    scene_break
    echo -e "${C_SCENE}  $1${C_RESET}"
    scene_break
}

# ナレーション
narrate() {
    transcript_line "＊ $1"
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    echo -ne "$C_NARR"
    typewriter "  ＊ $1 ＊" 0.04
    echo ""
    pause 0.5
}

# リカのセリフ
rika_says() {
    transcript_line "リカ：$1"
    echo -ne "${C_RIKA}リカ：${C_RESET}"
    typewriter "$1" 0.06 "$C_RIKA"
    pause 0.3
}

# リカの叫び（カンチ！）
rika_kanchi() {
    local count="${1:-1}"
    local intensity="${2:-normal}"

    case "$intensity" in
        soft)      transcript_line "リカ：カンチ…" ;;
        normal)    transcript_line "リカ：$(printf 'カンチ！%.0s' $(seq 1 "$count"))" ;;
        loud)      transcript_line "リカ：$(printf 'カンチ！！%.0s' $(seq 1 "$count"))" ;;
        desperate) transcript_line "リカ：カンチ！！！" ;;
        echo)      transcript_line "リカ：カンチ！！ カンチ… かんち…" ;;
    esac
    echo -ne "${C_RIKA}リカ：${C_RESET}"

    case "$intensity" in
        soft)
            typewriter "カンチ…" 0.1 "$C_PINK"
            ;;
        normal)
            for ((i=0; i<count; i++)); do
                echo -ne "${C_RIKA}"
                if ((i < count - 1)); then
                    typewriter_inline "カンチ！" 0.07
                    echo -ne "　"
                    pause 0.3
                else
                    typewriter "カンチ！" 0.07 "$C_RIKA"
                fi
            done
            ;;
        loud)
            echo -ne "${C_HEART}"
            for ((i=0; i<count; i++)); do
                typewriter_inline "カンチ！！" 0.05
                pause 0.2
            done
            echo -e "$C_RESET"
            ;;
        desperate)
            echo ""
            if [[ "$g_reduced_motion" == true ]]; then
                echo -e "  ${C_HEART}♥  カ ン チ ！！！  ♥${C_RESET}"
                return 0
            fi
            for ((i=0; i<count; i++)); do
                echo -ne "\r  ${C_RIKA}★  カ ン チ ！！！  ★${C_RESET}  "
                pause 0.15
                echo -ne "\r  ${C_HEART}♥  カ ン チ ！！！  ♥${C_RESET}  "
                pause 0.15
            done
            echo ""
            ;;
        echo)
            typewriter_inline "カンチ！！" 0.08 "$C_RIKA"
            echo -ne "  "
            typewriter_inline "カンチ…" 0.1 "$C_PINK"
            echo -ne "  "
            typewriter "かんち…" 0.12 "$C_SHADOW"
            ;;
    esac
}

# カンチのセリフ
kanchi_says() {
    transcript_line "カンチ：$1"
    echo -ne "${C_KANCHI}カンチ：${C_RESET}"
    typewriter "$1" 0.06 "$C_KANCHI"
    pause 0.3
}

# さとみのセリフ
satomi_says() {
    transcript_line "さとみ：$1"
    echo -ne "${C_SATOMI}さとみ：${C_RESET}"
    typewriter "$1" 0.06 "$C_SATOMI"
    pause 0.3
}

# 三上のセリフ
mikami_says() {
    transcript_line "三上：$1"
    echo -ne "${C_MIKAMI}三上：${C_RESET}"
    typewriter "$1" 0.06 "$C_MIKAMI"
    pause 0.3
}

# ===== v2.0 演出ヘルパー =====

# テキストフラッシュ（ドラマチック強調）
flash_text() {
    transcript_line "★ $1"
    local text="$1"
    local color="${2:-$C_HEART}"
    local times="${3:-3}"
    if [[ "$g_reduced_motion" == true || "$g_quiet" == true ]]; then
        echo -e "  ${color}${text}${C_RESET}"
        return 0
    fi
    for ((i=0; i<times; i++)); do
        echo -ne "\r  ${color}${text}${C_RESET}  "
        sleep 0.12
        echo -ne "\r  ${C_SHADOW}${text}${C_RESET}  "
        sleep 0.12
    done
    echo -e "\r  ${color}${text}${C_RESET}"
}

# 雨のアニメーション（悲しい場面）
rain_animation() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    local lines="${1:-4}"
    echo ""
    if [[ "$g_reduced_motion" == true ]]; then
        echo -e "${C_TEAR}  ╎   │    ╎  │     ╎    │   ╎      │    ╎${C_RESET}"
        echo ""
        return 0
    fi
    for ((i=0; i<lines; i++)); do
        local rain="  "
        for ((j=0; j<48; j++)); do
            if (( RANDOM % 4 == 0 )); then
                rain+="│"
            elif (( RANDOM % 8 == 0 )); then
                rain+="╎"
            else
                rain+=" "
            fi
        done
        echo -e "${C_TEAR}${rain}${C_RESET}"
        sleep 0.09
    done
    echo ""
}

# 夕焼けバー
sunset_bar() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    echo ""
    echo -ne "  "
    for block in "████" "▓▓▓▓" "░░░░"; do
        echo -ne "${C_SUNSET}${block}${C_RESET}"
        sleep 0.06
    done
    echo -ne "${C_GOLD}☀${C_RESET}"
    for block in "░░░░" "▓▓▓▓" "████"; do
        echo -ne "${C_SUNSET}${block}${C_RESET}"
        sleep 0.06
    done
    echo ""
    echo ""
}

# キラキラエフェクト
sparkle_effect() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    local text="$1"
    local color="${2:-$C_GOLD}"
    local sparkles=("✨" "⭐" "★" "☆" "✦")
    local a="${sparkles[$((RANDOM % 5))]}"
    local b="${sparkles[$((RANDOM % 5))]}"
    echo -e "  ${a} ${color}${text}${C_RESET} ${b}"
    sleep 0.05
}

# 心の声（薄く・斜体・括弧つきでゆっくり表示）
inner_voice() {
    transcript_line "（$1）"
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    local text="$1"
    local color="${2:-$C_NARR}"
    echo -ne "  "
    typewriter_inline "（${text}）" 0.09 "${color}${C_DIM}${C_ITALIC}"
    echo ""
    pause 0.6
}

# 沈黙（「…」を N 個、間をあけて表示）
silence() {
    local count="${1:-3}"
    local n
    transcript_line "……"
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    echo -ne "  ${C_SHADOW}"
    for ((n=0; n<count; n++)); do
        echo -ne "…"
        sleep 0.4
    done
    echo -e "${C_RESET}"
}

# 場面の切れ目をさりげなく示す区切り（· · ·）
beat_divider() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    echo -e "  ${C_SHADOW}   ·   ·   ·${C_RESET}"
    pause 0.4
}

# ===== アスキーアート関数 =====

# 端末の桁数（COLUMNS が使えなければ tput、それも無理なら 80）
terminal_columns() {
    local cols="${COLUMNS:-}"
    if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
        cols=$(tput cols 2>/dev/null || true)
    fi
    if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
        cols=80
    fi
    echo "$cols"
}

# アスキーアートを表示してよいか（--no-art、または端末の幅が 60 桁未満なら無効）
art_enabled() {
    [[ "$g_no_art" != true && "$g_quiet" != true ]] && (( $(terminal_columns) >= 60 ))
}

# アート表示（行ごとにフェードイン）
print_art() {
    local color="${1:-$C_RESET}"
    shift
    echo ""
    while IFS= read -r line; do
        echo -e "  ${color}${line}${C_RESET}"
        sleep 0.04
    done <<< "$*"
    echo ""
}

# 新宿の街角・出会い（v2.0）
art_meeting() {
    art_enabled || return 0
    local lines=(
        "  ┌─────────────────────────────────────────────┐"
        "  │      新 宿 の 街 角  —  1 9 9 1 年 夏       │"
        "  └─────────────────────────────────────────────┘"
        ""
        "    ☆ ★                                    ★ ☆"
        "  [ビル] [ビル]   〜 夕暮れの光の中 〜   [ビル] [ビル]"
        ""
        "   カンチ(o)          ✨ ♥ ✨          (o)リカ"
        "         \\|/            ♡←→♡           \\|/"
        "          |       ✦               ✦      |"
        "         / \\                            / \\"
        "  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        "          〜 二人の視線が、交わった瞬間 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 渋谷スクランブル交差点（v2.0 ネオン強化）
art_shibuya() {
    art_enabled || return 0
    local lines=(
        "  ╔════════════════════════════════════════════╗"
        "  ║  ▓▓PARCO▓▓  ◇TOWER◇  ▓▓109▓▓  QFRONT  ║"
        "  ║                                            ║"
        "  ║  →→  ⊙ ⊙   ⊙   ⊙   ⊙  ⊙  ←←  ←←  ║"
        "  ║  →→ ⊙   カ → → → → リ   ⊙   ←←  ║"
        "  ║  →→  ⊙ ⊙   ⊙  ♥♥♥  ⊙  ⊙  ←←  ←←  ║"
        "  ║          ⊙  ⊙   ⊙   ⊙  ⊙              ║"
        "  ╠════════════════════════════════════════════╣"
        "  ║      〜 渋谷スクランブル交差点 〜          ║"
        "  ╚════════════════════════════════════════════╝"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_NEON}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 深夜の電話（v2.0 窓のある部屋）
art_phone() {
    art_enabled || return 0
    local lines=(
        "              ☽  深夜2時  ★"
        "   ★                            ★"
        "  ┌────────────────────────────────┐"
        "  │  🌃 東京の夜景                  │"
        "  │   ★ ★ ★ ★ ★                  │"
        "  │          ___                   │"
        "  │         /   \\   ☎ ....       │"
        "  │        | リカ|                 │"
        "  │         \\___/  「カンチ…」   │"
        "  └────────────────────────────────┘"
        "        〜 夜の孤独の中で 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_NIGHT}${line}${C_RESET}"
        sleep 0.06
    done
    echo ""
}

# 夕暮れのホーム（v2.0 夕焼け空つき）
art_station() {
    art_enabled || return 0
    local lines=(
        "        ░░░ 夕 焼 け の 空 ░░░"
        "   ☀→  ～～～～～～～～～～～～～～"
        "  ╔══════════════════════════════════════╗"
        "  ║ □□□□□□□□□□□□□□□□□□□□□□□ ║ ← 電車"
        "  ╚══════════════════════════════════════╝"
        "  ════════════════════════════════════════"
        "  (カ) →→→          ♥♥♥      ←←← (リ)"
        "  永尾完治                          赤名リカ"
        "        〜 東京駅・夕暮れのホーム 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.06
    done
    echo ""
}

# リカ・絶叫シーン（v2.0 より迫力）
art_shout() {
    art_enabled || return 0
    local lines=(
        "  ╔══════════════════════════════════════════╗"
        "  ║                                          ║"
        "  ║   ／￣￣￣￣￣￣￣￣￣￣￣￣￣￣＼        ║"
        "  ║  ｜  カ ン チ ！！！！！！      ｜       ║"
        "  ║   ＼＿＿＿＿＿＿＿＿＿＿＿＿＿＿／        ║"
        "  ║           ↑ 叫ぶリカ                     ║"
        "  ║       ╭──────────╮                      ║"
        "  ║       │ ∩(´Д\`)∩ │  赤名リカ              ║"
        "  ║       ╰──────────╯                      ║"
        "  ╚══════════════════════════════════════════╝"
        "    ≋≋≋ 声は東京の空に響き渡った ≋≋≋"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_RIKA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 東京夜景（v2.0 東京タワー詳細）
art_tokyo() {
    art_enabled || return 0
    local lines=(
        "   ☆       ★           ★        ☆      ★"
        "               ｜"
        "               ｜  東京タワー"
        "   ╔═╗      /  ｜  \\         ╔══╗  ╔═╗  ╔═╗"
        "   ║▓║     /   ｜   \\        ║██║  ║▓║  ║▓║"
        "   ║▓║    /    ｜    \\  ╔═╗  ║██║  ║▓║  ║▓║"
        "   ║▓║   /     ｜     \\ ║▓║  ║██║  ║▓║  ║▓║"
        "   ╚═╝  /      ｜      \\╚═╝  ╚══╝  ╚═╝  ╚═╝"
        "   ██████████████████████████████████████████"
        "    〜 あの夏の記憶は、永遠に輝き続ける 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.07
    done
    echo ""
}

# 夜の海辺（v2.0 新規）
art_seaside() {
    art_enabled || return 0
    local lines=(
        "  〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜"
        "  ～  ☽  〜  湘南の波  〜  ★  ～  ☆  ～"
        "  〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜〜"
        "    (カ)o    ♥    ♡    ♥       o(リ)"
        "        |\\                       /|"
        "        |  \\                   /  |"
        "  ─────────────────────────────────────"
        "          〜 夜の海辺で、二人きり 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.06
    done
    echo ""
}

# 冬の別れ（v2.0 新規）
art_winter_farewell() {
    art_enabled || return 0
    local lines=(
        "   ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄"
        "         ＊  冬 の 別 れ  ＊"
        "   ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄  ❄"
        ""
        "   (カ) →→→→→→→→→→→→→→→→"
        "                             ← (リ)"
        ""
        "   ❄  ❄  〜 二 人 の 距 離 〜  ❄  ❄"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.07
    done
    echo ""
}

# 雨の夜の窓（第3話）
art_window_rain() {
    art_enabled || return 0
    local lines=(
        "      ┌─────────┬─────────┐"
        "      │ ╎   ╎   │  ╎    ╎ │"
        "      │   ╎   ╎ │ ╎   ╎   │"
        "      │ ╎   ╎   │   ╎   ╎ │"
        "      ├─────────┼─────────┤"
        "      │   ╎   ╎ │ ╎   ╎   │"
        "      │ ╎   ╎   │   ╎   ╎ │"
        "      └─────────┴─────────┘"
        "      ▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔"
        "        〜 雨の音だけが、続いていた 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 喫茶店の窓際の席（第1話）
art_cafe_table() {
    art_enabled || return 0
    local lines=(
        "      ╲     ╲   ╱     ╱"
        "        ╲    西日    ╱"
        "   ┌────────────────────────┐"
        "   │   c[_]          c[_]   │"
        "   └────────────────────────┘"
        "        〜 窓際の席 〜"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ホームの柱時計（第4話）
art_platform_clock() {
    art_enabled || return 0
    local lines=(
        "      ╭─────────╮"
        "      │   12    │"
        "      │ 9   ╋ 3 │"
        "      │    6    │"
        "      ╰────┬────╯"
        "           │"
        "   ════════╧════════"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_CYAN}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 遠ざかる線路（最終話）
art_rails() {
    art_enabled || return 0
    local lines=(
        "  ═══════════════════╗"
        "  ─┼─┼─┼─┼─┼─┼─┼─┼─┼─╚══╗"
        "  ═══════════════════╗   ╚═╗"
        "                     ╚═══╗ ╚══▶ ·"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_DIM}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 小さな鍵（最終話）
art_key() {
    art_enabled || return 0
    local lines=(
        "     ╭──╮"
        "     │  │════╦═╦══"
        "     ╰──╯    ╚═╝"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_YELLOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# カセットテープ（エピローグ）
art_cassette() {
    art_enabled || return 0
    local lines=(
        "  ┌──────────────────────────┐"
        "  │  ┌────────────────────┐  │"
        "  │  │   ◎            ◎   │  │"
        "  │  └────────────────────┘  │"
        "  │     ╲______________╱     │"
        "  └──────────────────────────┘"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_PINK}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 雨の日の傘（エピローグ）
art_umbrella() {
    art_enabled || return 0
    local lines=(
        "        ,──────────,"
        "      ╱ ╱ ╱ ╱ ╲ ╲ ╲ ╲"
        "     ╱────────┬───────╲"
        "              │"
        "              │"
        "              ╰╮"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_BLUE}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 夜の街の灯り（エピローグ）
art_city_lights() {
    art_enabled || return 0
    local lines=(
        "          ▂      ▄▄        ▂▂"
        "     ▄▄  ▐▌ ▄▄  ▐▌▐▌  ▄▄  ▐▌ ▄▄"
        "    ▐▌▐▌ ▐▌▐▌▐▌ ▐▌▐▌ ▐▌▐▌ ▐▌▐▌▐▌"
        "    ▐▌▐▌ ▐▌▐▌▐▌ ▐▌▐▌ ▐▌▐▌ ▐▌▐▌▐▌"
        "  ══════════════════════════════════"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_YELLOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ハートアニメーション
heart_animation() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    local count="${1:-5}"
    echo ""
    if [[ "$g_reduced_motion" == true ]]; then
        echo -e "  ${C_HEART}♥  ♥  ♥  ♥  ♥${C_RESET}"
        return 0
    fi
    for ((i=0; i<count; i++)); do
        echo -ne "\r  ${C_HEART}♥  ♥  ♥  ♥  ♥${C_RESET}  "
        pause 0.3
        echo -ne "\r  ${C_PINK}♡  ♡  ♡  ♡  ♡${C_RESET}  "
        pause 0.3
    done
    echo ""
}

# ===== ストーリービート（各シーンに差し込む小さな場面） =====

# 第1話: 夕立のあとの新宿
beat_rain_washed_street() {
    narrate "さっきまでの夕立が上がり、舗道が街の灯りを映していた。"
    pause 0.5
    narrate "リカは、畳んだままの地図を両手で握りしめて立っていた。"
    inner_voice "広げたら、迷子だって認めることになる。" "$C_RIKA"
}

# 第1話: 名前を呼ぶ前のためらい
beat_cafe_hesitation() {
    narrate "結局リカは、教えた角の喫茶店まで一緒に歩いた。"
    narrate "窓際の席。コーヒーが来るまでのあいだ、リカは彼の名前を口の中で転がしていた。"
    silence 3
    narrate "呼んでいいのか、確かめるように。リカは一度だけ、彼の顔をそっとうかがった。"
    pause 0.5
}

# 第1話: あだ名を受け入れたカンチの心の声
beat_kanchi_nickname() {
    inner_voice "初めて会った人に、あだ名で呼ばれたのに。" "$C_KANCHI"
    inner_voice "不思議と、嫌じゃなかった。ずっと前から呼ばれていたみたいに、耳になじんだ。" "$C_KANCHI"
}

# 第1話: 別れ際に振り返って手を振る
beat_parting_wave() {
    narrate "店を出ると、二人は反対の方向へ歩き出した。"
    pause 0.5
    narrate "数歩進んだところで、リカはふと振り返った。"
    narrate "胸の高さで、手のひらを小さく揺らす。"
    narrate "カンチは少し遅れて、同じ高さで手を上げた。"
    pause 0.6
}

# 第1話: 夜の部屋で、自分の笑みに気づく
beat_kanchi_room() {
    narrate "その夜、カンチは下宿の天井を眺めていた。"
    narrate "窓の外を、遠くの電車が通り過ぎていく。"
    inner_voice "変な人だったな。" "$C_KANCHI"
    narrate "そう呟いて、カンチはふと頬に手をやった。口の端が、勝手に上がっていた。"
    pause 0.6
}

# 第2話: コピー機の紙詰まり
beat_copier_jam() {
    narrate "月曜の朝、コピー機の前。紙詰まりのランプが赤く点滅していた。"
    narrate "後ろから伸びた二本の手が、同時に給紙トレイの蓋をつかんだ。"
    rika_says "あ、ごめん。先にどうぞ。"
    kanchi_says "いや、そっちが先で。"
    pause 0.5
    narrate "結局、二人で紙の端をつまんで、ゆっくりと引き抜いた。"
    narrate "破れなかったことを、なぜか二人とも少しだけ誇らしく思った。"
    pause 0.5
}

# 第2話: 少し大きすぎるお弁当
beat_big_bento() {
    narrate "昼休み。リカは机の上に、少し大きすぎる包みを置いた。"
    rika_says "朝、つい張り切っちゃって。余ったら持って帰るから、無理しなくていいよ。"
    kanchi_says "……いただきます。"
    narrate "卵焼きは、少し甘かった。カンチは、全部食べた。"
    narrate "空になった箱を返すとき、リカは何も言わず、嬉しそうに蓋を閉めた。"
    pause 0.5
}

# 第2話: 屋上の三人、少し静かすぎる間
beat_rooftop_mikami() {
    narrate "昼休みのあと、屋上。フェンスにもたれて、カンチが缶コーヒーを開けていた。"
    mikami_says "なんだ、機嫌がいいな。"
    kanchi_says "別に。普通だよ。"
    narrate "そこへ、リカが階段を上がってきた。"
    rika_says "あ、三上さん。いたんだ。"
    mikami_says "どうも。……邪魔だったかな。"
    silence 3
    narrate "風が三人のあいだを抜けていった。誰も、すぐには口を開かなかった。"
    mikami_says "冗談だよ。俺、先に戻る。"
    pause 0.5
}

# 第2話: さとみからの手紙
beat_satomi_letter() {
    narrate "その日の終わり、カンチの机に一通の封筒が置かれていた。"
    narrate "見慣れた丸い字。差出人は、さとみだった。"
    narrate "カンチは封筒を手に取り、開けないまま、そっと上着のポケットに入れた。"
    silence 4
    narrate "一分だけ、読むのを先延ばしにした。理由は、自分にも説明できなかった。"
    narrate "それから静かに、封を切った。"
    pause 0.6
}

# 第2話: 人波のなかで触れた手
beat_crowd_hands() {
    narrate "駅へ向かう人波に押されて、二人の肩が近づいた。"
    narrate "信号待ちのあいだ、カンチの手の甲に、リカの指先がかすかに触れた。"
    silence 2
    narrate "どちらも、そのことに触れなかった。"
    narrate "信号が青に変わり、二人は同じ歩幅で歩き出した。"
    pause 0.5
}

# 第2話: 波に消える足跡
beat_shonan_footprints() {
    narrate "リカは靴を脱いで、片手にぶら下げた。"
    narrate "濡れた砂に、小さな足跡が一つずつ増えていく。"
    narrate "カンチは立ち止まって、それを眺めていた。"
    narrate "寄せてきた波が、足跡を端から静かに消していく。"
    inner_voice "消えてしまうのが、少しだけ惜しいと思った。" "$C_KANCHI"
    pause 0.5
}

# 第3話: 鳴り終わる前に切った電話
beat_rika_hangs_up() {
    narrate "リカは受話器を持ち上げ、最後の番号を押す前に、一度だけ息をついた。"
    narrate "最初の呼び出し音が鳴りきる前に、リカは受話器を戻した。"
    silence 3
    narrate "もう一度、番号を押す。今度は、置かなかった。"
}

# 第3話: 電話の前で動けないカンチ
beat_kanchi_by_phone() {
    narrate "同じ頃、カンチの部屋で、電話が半拍だけ鳴って止んだ。"
    narrate "カンチは電話機の前に立ったまま、受話器に伸ばしかけた手を止めていた。"
    inner_voice "……かけ直してくる、かな。" "$C_KANCHI"
    narrate "もう一度、電話が鳴り始める。出るべきかどうか、カンチはまだ迷っていた。"
}

# 第3話: 雨の窓辺に立つリカ
beat_rainy_window() {
    narrate "電話を切ったあとも、リカは窓のそばから動かなかった。"
    art_window_rain
    narrate "ガラスを伝う雨粒が、いくつも、いくつも流れていく。"
    pause 0.5
}

# 第3話: 何もなかったような朝
beat_morning_smile() {
    narrate "翌朝。リカはいつもの時間に、いつもの声で出社した。"
    rika_says "おはよう、カンチ！ 今日は寝坊しなかったね。"
    kanchi_says "……おはよう。"
    narrate "昨夜のことは、どちらも口にしなかった。"
    narrate "リカの笑顔は、いつもと同じに見えた。ただ、目の縁が少しだけ赤かった。"
    pause 0.6
}

# 第3話: さとみからの電話、明るすぎる声
beat_satomi_call() {
    narrate "その夜、カンチの部屋の電話が鳴った。今度は、すぐに出た。"
    kanchi_says "もしもし！ さとみ？ 元気だった？"
    satomi_says "どうしたの、急に明るい声。何かいいことあった？"
    kanchi_says "いや、別に。仕事が少し片づいただけ。"
    narrate "受話器を握る手に、少しだけ力が入っていた。"
    silence 2
    satomi_says "……そう。無理しないでね。"
    pause 0.6
}

# 第3話: 給湯室で三上が気づかう
beat_mikami_asks() {
    narrate "残業の夜の給湯室。リカは一人で、湯が沸くのを待っていた。"
    mikami_says "ちゃんと食べてるか。"
    rika_says "なに、急に。食べてるよ。お弁当だって作ってるし。"
    mikami_says "そうか。……笑うのが、少し無理してるように見えたから。"
    rika_says "三上さん、見てないようで見てるんだね。"
    mikami_says "たまたまだ。"
    pause 0.6
}

# 第4話: 駅へ向かう坂道
beat_walk_to_station() {
    narrate "駅へ向かう坂道を、リカは走らずに歩いていた。"
    narrate "朝の天気予報を信じて持ってきた傘が、手の中で揺れている。"
    inner_voice "初めて会った日も、こんな空の色だった。" "$C_RIKA"
    inner_voice "あの日の地図みたいに、今日の気持ちも畳んだまま持っていく。" "$C_RIKA"
}

# 第4話: 買わなかった二枚目の切符
beat_ticket_window() {
    narrate "券売機の前で、リカは遠い行き先のボタンの上に指を止めた。"
    narrate "押したのは、ホームに入るための入場券のボタンだけだった。"
    narrate "彼と同じ行き先の切符は、買わなかった。"
    pause 0.5
}

# 第4話: 黄色い線の手前
beat_yellow_line() {
    narrate "ホームの黄色い線の手前に、二人は並んで立っていた。"
    narrate "二人のあいだには、人ひとり分の隙間。どちらも、線を一センチも越えなかった。"
    pause 0.5
}

# 第4話: トランクに忍ばせたマッチ箱
beat_matchbox_in_trunk() {
    narrate "カンチは足もとにトランクを下ろした。留め具が、少しだけ緩んでいる。"
    narrate "直そうと開けた隙間から、見覚えのある喫茶店のマッチ箱がのぞいた。"
    narrate "あの日、窓際の席で向かい合った店の名前が、小さく印刷されている。"
    narrate "いつ入れたのか、カンチにはわからなかった。"
    narrate "リカは、行き先の案内板を見上げたまま、気づかないふりをしていた。"
    pause 0.5
}

# 第4話: 「まだ開けちゃだめ」の包み
beat_wrapped_package() {
    narrate "リカは鞄から、小さな包みを取り出した。包装紙の角が、きっちり揃えてある。"
    rika_says "これ、あげる。……まだ開けちゃだめ。着いてから。"
    kanchi_says "なんだよ、これ。"
    rika_says "いいから。約束。"
    narrate "カンチは包みを両手で受け取った。思っていたより、軽かった。"
    pause 0.6
}

# 第4話: 扉が閉まる直前の静けさ
beat_before_doors_close() {
    narrate "発車のベルが鳴り止んだ。ホームから、音が消えた。"
    silence 5
}

# 第4話: ホームに残されたリカ
beat_rika_alone_platform() {
    narrate "電車が見えなくなっても、リカはしばらくホームに立っていた。"
    narrate "手の中の入場券は、いつのまにか角が折れていた。"
    inner_voice "ちゃんと笑えたかな。" "$C_RIKA"
    inner_voice "笑えてたよね。……うん、笑えてた。" "$C_RIKA"
    pause 0.6
}

# 最終話: 走り出す前の一歩
beat_first_step() {
    narrate "――時間を、ほんの少しだけ巻き戻す。"
    narrate "電車が動き出した、その直後。リカのつま先は、まだ黄色い線の手前にあった。"
    narrate "ほんの一秒、リカは自分の足もとを見つめた。"
    narrate "それから、線を越えた。"
    pause 0.5
}

# 最終話: 叫ぶ前の深い息
beat_long_breath() {
    narrate "リカは、大きく息を吸った。"
    narrate "肺いっぱいに、夕方の東京の空気を入れる。"
    silence 3
    narrate "吐き出すときには、もう迷いはなかった。"
}

# 最終話: ガラス越しに聞こえた名前
beat_name_through_glass() {
    narrate "動き出した電車の中で、カンチは窓に額を寄せていた。"
    narrate "ガラス越しに、自分の名前が聞こえた気がした。"
    inner_voice "……気のせい、だよな。" "$C_KANCHI"
    narrate "本当に聞こえたのか、聞きたかっただけなのか。カンチには、もう区別がつかなかった。"
    pause 0.6
}

# 最終話: 涙と、いつもの笑顔
beat_tears_and_smile() {
    narrate "ホームの端で、リカはしばらく動かなかった。"
    narrate "頬を伝うものを、手の甲で乱暴にぬぐう。"
    silence 3
    narrate "それから顔を上げて、いつもの顔でにっと笑ってみせた。"
    narrate "誰も、見ていないのに。"
    pause 0.6
}

# 最終話: 夜明けの街と開かなかった傘
beat_dawn_umbrella() {
    narrate "帰る気になれず、リカは夜通し街を歩いた。"
    narrate "東京の空が、ゆっくりと薄い色に変わっていく。始発の音が、遠くで聞こえた。"
    narrate "手には、一度も開かなかった傘。結局、昨日は一滴も降らなかった。"
    inner_voice "持ってきて、損しちゃった。" "$C_RIKA"
    narrate "リカは傘の先で軽く地面を突いて、少しだけ歩幅を広げた。"
    pause 0.8
}

# エピローグ: 偶然の再会の前の晩
beat_night_before_reunion() {
    narrate "それから何年も経った、ある秋の夜。"
    narrate "明日は、昔の職場の集まりがある。リカが来るかどうかは、誰も知らない。"
    inner_voice "行っても行かなくても、きっと何も変わらない。" "$C_KANCHI"
    inner_voice "……そう思うのに、シャツにアイロンをかけている。" "$C_KANCHI"
    pause 0.6
}

# エピローグ: 引き出しの底の封筒
beat_old_letter() {
    narrate "引き出しを開けると、奥から色あせた封筒が出てきた。"
    narrate "その上に、角のすり減った喫茶店のマッチ箱がのっている。"
    narrate "あの日の包み紙も、折り目を揃えてしまってあった。"
    narrate "封筒の中身は、もう何度も読んだ。だから今夜は、開けなかった。"
    pause 0.6
}

# エピローグ: 今の、静かな暮らし
beat_quiet_home() {
    narrate "台所の灯りが、まだついていた。"
    satomi_says "眠れないの？ お茶、いれようか。"
    kanchi_says "ありがとう。……ちょっと、昔のことを思い出してた。"
    satomi_says "そう。いい思い出なら、大事にしてね。"
    narrate "さとみはそれ以上は訊かず、湯呑みを二つ、そっとテーブルに置いた。"
    narrate "静かで、やさしい夜だった。"
    pause 0.6
}

# エピローグ: 交差点で聞こえた笑い声
beat_laugh_on_street() {
    narrate "翌日、集まりへ向かう途中の交差点。信号は赤だった。"
    narrate "人混みの向こうから、聞き覚えのある笑い声がした気がして、カンチは顔を上げた。"
    silence 3
    narrate "そこには、見知らぬ人たちが信号を待っているだけだった。"
    narrate "カンチは少しだけ笑って、青に変わった道を歩き出した。"
    pause 0.6
}

# エピローグ: 一行だけの絵葉書
beat_postcard() {
    narrate "集まりから帰ると、郵便受けに一枚の絵葉書が入っていた。"
    narrate "宛名はカンチの名前。差出人の欄は、空白だった。"
    narrate "けれど、右上がりの丸い字を見て、誰の字かすぐにわかった。"
    pause 0.8
    narrate "裏には、一行だけ。"
    typewriter "    「ちゃんと食べてる？」" 0.12 "$C_RIKA"
    pause 1.0
}

# エピローグ: カンチの最後のひとこと
beat_final_line() {
    narrate "カンチは葉書を裏返し、窓の外の空に向かって、小さく答えた。"
    kanchi_says "……元気だよ。ちゃんと、食べてる。"
    pause 1.2
}

# 第1話: 夕方の新宿の音
beat_city_sounds() {
    narrate "信号の誘導音が、規則正しく鳴っている。"
    narrate "どこかの店先で、路上のギター弾きがチューニングを合わせていた。"
    narrate "ばらばらの音のなかで、リカの足音だけが、なぜかはっきりと聞こえた。"
    pause 0.5
}

# 第1話: 新品の名刺入れ
beat_card_case() {
    narrate "この街に来て、まだ数日。カンチは上着の内ポケットを、何度も確かめていた。"
    narrate "もらったばかりの名刺入れは、まだ角が立っていて、手になじまない。"
    inner_voice "この街と同じだ。まだ、どこにも手が馴染んでない。" "$C_KANCHI"
    pause 0.5
}

# 第1話: 砂糖をふたつ
beat_two_sugars() {
    narrate "運ばれてきたコーヒーに、カンチは角砂糖をふたつ落とした。"
    narrate "スプーンをゆっくり回す。かちゃ、と小さな音が一度だけ鳴った。"
    narrate "リカは頬杖をついて、その手もとを黙って見ていた。"
    inner_voice "覚えておこう。……何のためかは、まだ分からないけど。" "$C_RIKA"
    pause 0.5
}

# 第1話: テーブルのマッチ箱
beat_matchbox_pocketed() {
    narrate "テーブルの端に、店の名前が入ったマッチ箱が置いてあった。"
    narrate "カンチが窓の外へ目をやった、ほんの一瞬。"
    narrate "リカは指先でそれをつまむと、何食わぬ顔でポケットへ滑り込ませた。"
    narrate "理由は、リカ自身にもうまく説明できなかった。"
    pause 0.5
}

# 第1話: 窓辺に差す西日
beat_light_on_table() {
    narrate "西日が窓から斜めに差して、テーブルの上をゆっくり移っていく。"
    art_cafe_table
    narrate "光はカップの縁をなぞり、二人のあいだの小さな隙間にたまった。"
    pause 0.5
}

# 第1話: 手帳に書く名前
beat_name_notebook() {
    rika_says "赤名リカ。赤色の赤に、名前の名。リカはカタカナ。"
    narrate "カンチは胸ポケットから小さな手帳を取り出し、ペン先を紙に当てた。"
    narrate "一画ずつ、確かめるように。「赤名」「リカ」。"
    kanchi_says "……赤名さん。"
    rika_says "リカでいいよ。"
    pause 0.5
}

# 第1話: ガラスに映る笑顔
beat_window_reflection() {
    narrate "カンチが手帳を閉じるあいだ、リカはふと窓の外へ目をそらした。"
    narrate "夕暮れのガラスに、自分の顔がぼんやり映っている。"
    narrate "その顔は、笑っていた。"
    inner_voice "あれ。私、いつからこんな顔してたんだろう。" "$C_RIKA"
    pause 0.5
}

# 第1話: 灯りはじめた街
beat_streetlights_on() {
    narrate "店を出る頃には、街灯がひとつ、またひとつと灯りはじめていた。"
    narrate "空はまだ明るい。それなのに、足もとの灯りだけが、先に夜を連れてきた。"
    pause 0.5
}

# 第1話: 逆さまの地図
beat_map_upside_down() {
    narrate "カンチの背中が角の向こうに消えてから、リカはようやく、畳んだ地図を広げた。"
    narrate "道を教えたのは自分なのに、地図は上下が逆さまだった。"
    inner_voice "……こんなので、よく案内なんてしたな、私。" "$C_RIKA"
    narrate "リカは小さく吹き出して、地図をまた畳んだ。今度は、笑って握りしめた。"
    pause 0.5
}

# 第1話: 帰りの電車の窓
beat_rika_empty_train() {
    narrate "帰りの電車は空いていた。窓に額を寄せると、夜の街が後ろへ流れていく。"
    narrate "リカは誰にも聞こえない声で、唇だけを動かしてみた。"
    narrate "「カ、ン、チ」。口のなかで、三つの音が転がった。"
    pause 0.5
}

# 第1話: 段ボールの夜
beat_rika_boxes() {
    narrate "リカの新しい部屋には、まだ開けていない段ボールが積まれていた。"
    narrate "一番上の箱からマグカップをひとつだけ取り出して、湯を沸かす。"
    narrate "壁の向こうから、知らない誰かのテレビの音が、うっすらと聞こえた。"
    inner_voice "ここが、これからの私の街。" "$C_RIKA"
    pause 0.5
}

# 第1話: 帰り道の自動販売機
beat_vending_walk() {
    narrate "下宿への帰り道。シャッターの降りた商店街を、カンチはひとりで歩いた。"
    narrate "自動販売機が低く唸っていて、その白い灯りが、舗道の水たまりに揺れていた。"
    narrate "カンチは小銭を探しかけて、やめた。喉は、渇いていなかった。"
    pause 0.5
}

# 第1話: 三上からの電話
beat_mikami_phone() {
    narrate "夜更け。枕もとの電話が鳴って、カンチは慌てて受話器を取った。"
    mikami_says "おう、まだ起きてたか。引っ越しの片づけは済んだのか。"
    kanchi_says "まあ、ぼちぼち。……今日、変わった人に会った。"
    mikami_says "珍しいな。おまえが、人の話をするなんて。"
    kanchi_says "別に、そんなんじゃない。"
    mikami_says "はいはい。じゃ、またな。"
    narrate "受話器を置いたあとも、カンチはしばらく、暗い部屋の中で動かなかった。"
    pause 0.5
}

# 第1話: 遠い町のさとみ
beat_satomi_far_town() {
    narrate "同じ夜、遠い故郷の町。さとみは、便箋の最後の一行を書き終えた。"
    narrate "ペンを置いて、窓を少しだけ開ける。夏の終わりの虫の声が、部屋に入ってきた。"
    satomi_says "ちゃんと眠れてるかな。……あの人、無理するから。"
    narrate "封をする前に、さとみはもう一度だけ、最初の行から読み返した。"
    pause 0.6
}

# 第2話: 夏の終わりの蝉
beat_cicadas() {
    narrate "八月も終わりに近づいていた。ビルの谷間で、蝉がまだ鳴いている。"
    narrate "その声は、夏が行ってしまう前の最後の抵抗のように、少しだけ必死だった。"
    pause 0.5
}

# 第2話: 朝の改札
beat_morning_gate() {
    narrate "朝の改札口は、出勤する人たちで川のように流れていた。"
    narrate "人波の向こうに見慣れた背中を見つけて、リカは足を速めかけた。"
    narrate "けれど、呼びかける直前で、リカは声を飲み込んだ。"
    inner_voice "朝から追いかけたら、さすがに引かれるかな。" "$C_RIKA"
    narrate "そうして、数歩うしろを、同じ速さで歩いた。"
    pause 0.5
}

# 第2話: 机の上のメモ
beat_memo_smile() {
    narrate "席に着くと、ホッチキスの下に小さなメモ用紙が挟まっていた。"
    narrate "「今日もよろしく」の文字と、くるくるの髪の毛を描いた丸い顔。"
    narrate "カンチは誰にも見られないように、そのメモを手帳のあいだにはさんだ。"
    pause 0.5
}

# 第2話: 鉛筆の小さな丸
beat_desk_calendar() {
    narrate "リカは卓上カレンダーの今日の日付に、鉛筆で小さな丸をつけた。"
    narrate "予定があるわけじゃない。ただ、なんとなく。"
    narrate "消しゴムを手に取って、少し迷ってから、そのまま机の端に置いた。"
    pause 0.5
}

# 第2話: 曲がったネクタイ
beat_crooked_tie() {
    narrate "打ち合わせの前。カンチのネクタイが、わずかに曲がっていた。"
    narrate "リカは思わず手を伸ばしかけて、胸の前でぴたりと止めた。"
    rika_says "……ネクタイ、曲がってるよ。"
    narrate "カンチは慌てて自分で直した。リカは伸ばしかけた手を、そっとポケットにしまった。"
    pause 0.5
}

# 第2話: 窓から見ていた三上
beat_mikami_window() {
    narrate "給湯室の窓から、三上は並んで歩く二人の後ろ姿を見ていた。"
    narrate "缶コーヒーをひと口飲んで、苦そうに眉を寄せる。"
    mikami_says "……砂糖、入れとけばよかったな。"
    narrate "誰にともなく呟いて、三上は窓から視線を外した。"
    pause 0.5
}

# 第2話: 手紙の中身
beat_satomi_letter_text() {
    narrate "便箋は二枚。丸い字が、几帳面に行を揃えて並んでいた。"
    satomi_says "お元気ですか。こちらは、庭の朝顔がやっと咲きました。"
    satomi_says "母が、あなたの好きなお漬物を送ると言っています。"
    narrate "最後の一行は、「無理はしないでね」。それだけだった。"
    narrate "何も責めていない、やさしい手紙だった。だからこそ、カンチの胸は少し痛んだ。"
    pause 0.6
}

# 第2話: 引き出しの写真
beat_photo_drawer() {
    narrate "カンチは机の一番下の引き出しを開けた。奥に、一枚の写真が伏せてある。"
    narrate "裏返すと、浴衣姿のさとみが、少し照れたように笑っていた。"
    silence 3
    narrate "カンチは写真をそっと元に戻して、引き出しを静かに閉めた。"
    pause 0.5
}

# 第2話: ポケットから覗く封筒
beat_envelope_glimpse() {
    narrate "書類を抱えて通りかかったリカの目に、カンチの上着のポケットが映った。"
    narrate "のぞいていたのは、丸い字で宛名の書かれた、封筒の端。"
    narrate "リカは足を止めず、何も見なかったように、まっすぐ前を向いて通り過ぎた。"
    pause 0.5
}

# 第2話: 交差点のネオン
beat_crossing_neon() {
    narrate "向かいのビルの壁で、大きなネオン看板が赤や青に点滅している。"
    narrate "信号が青に変わるたび、人の波がいっせいに動き出し、別の波とぶつかってはほどけていく。"
    pause 0.5
}

# 第2話: 公衆電話とテレホンカード
beat_phone_card() {
    narrate "交差点の脇の公衆電話で、リカは受話器を持ち上げ、テレホンカードを差し込んだ。"
    narrate "表示された残りの度数は、あとわずか。"
    narrate "何度かけても、呼び出し音が鳴り続けるだけだった。リカは静かに受話器を戻した。"
    narrate "カードが吐き出される音が、人混みのなかで、やけに小さく聞こえた。"
    pause 0.5
}

# 第2話: 鞄の持ち手
beat_bag_strap() {
    narrate "リカの指が、鞄の持ち手をぎゅっと握りなおした。"
    narrate "言いかけた言葉をいったん飲み込んで、喉の奥へ押し戻す。"
    narrate "革の持ち手が、手のひらに白い跡を残した。"
    pause 0.5
}

# 第2話: 終電のあとのタクシー
beat_taxi_lights() {
    narrate "終電はとうに出たあとだった。二人は手を挙げて、一台のタクシーを止めた。"
    narrate "後部座席の窓を、街の灯りが線になって流れていく。"
    narrate "リカは座席の端に寄って、まっすぐ前を向いたまま座っていた。肩は、触れていない。"
    pause 0.5
}

# 第2話: 缶ジュース二本
beat_two_cans() {
    narrate "海沿いの自動販売機の前で、リカは小銭を入れて、缶ジュースを二本買った。"
    narrate "一本を、カンチの手に押しつける。缶は、驚くほど冷たかった。"
    kanchi_says "……冷たっ。"
    rika_says "夏の最後の冷たさ、だよ。"
    pause 0.5
}

# 第2話: 防波堤に並んで
beat_seawall_jacket() {
    narrate "走り疲れて、二人は防波堤に並んで腰を下ろした。"
    narrate "濡れた裾から、リカの足首が、夜風にゆっくり冷えていく。"
    narrate "カンチは上着を脱ぎかけて、手を止めた。かけるべきか、貸すべきか。"
    narrate "結局、上着は、二人のあいだのコンクリートの上に、そっと置かれた。"
    narrate "リカはそれを見て、何も言わずに、少しだけ笑った。"
    pause 0.6
}

# 第2話: 白んでいく水平線
beat_horizon_dawn() {
    narrate "いつのまにか、波の黒が、少しずつ灰色に変わっていた。"
    narrate "水平線の端が白んで、遠くで最初の鳥が鳴いた。"
    silence 3
    narrate "二人とも、帰ろうとは言い出さなかった。"
    pause 0.6
}

# 第2話: 翌朝の湯呑み
beat_mikami_tea() {
    narrate "翌朝。カンチの革靴のかかとには、乾いた砂がこびりついていた。"
    narrate "三上はそれを一瞥したが、何も訊かなかった。"
    narrate "代わりに、湯気の立つお茶をひとつ、カンチの机にそっと置いていく。"
    mikami_says "……寝不足の顔だ。飲め。"
    pause 0.5
}

# 第2話: 鳴らない電話
beat_satomi_silent_phone() {
    narrate "同じ頃、遠い町の玄関先。さとみは、廊下の電話機の前に立っていた。"
    narrate "受話器に手を伸ばして、そっと戻す。かけるつもりは、なかったのに。"
    narrate "電話機は黙ったまま、朝の光を受けていた。"
    pause 0.6
}

# 第3話: 雨樋の音
beat_gutter_drip() {
    narrate "雨は一定の調子で、下宿の雨樋を叩いていた。"
    narrate "ぽたり、ぽたり。数えるともなく数えているうちに、百を超えた。"
    pause 0.5
}

# 第3話: 鉛筆書きの番号
beat_number_note() {
    narrate "電話機のそばに、鉛筆で書いた電話番号のメモがあった。何度もなぞられて、黒ずんでいる。"
    narrate "消そうとして、消せなかった跡が、紙の端に残っていた。"
    pause 0.5
}

# 第3話: 眠れない夜の湯
beat_kanchi_kettle() {
    narrate "カンチは眠れないまま、小さなやかんに水を張って、コンロに火をつけた。"
    narrate "湯気が立つまでの数分間を、青い炎の揺れを見ながらやり過ごす。"
    pause 0.5
}

# 第3話: 秒針の音
beat_second_hand() {
    narrate "受話器の両側で、同じ時刻の秒針が、同じようにかちかちと進んでいた。"
    narrate "どちらの部屋にも、雨の音と、その音しかなかった。"
    silence 4
}

# 第3話: かけ直せなかった電話
beat_kanchi_dials_back() {
    narrate "やがて、電話は向こうから静かに切れた。"
    narrate "カンチは受話器を取り直して、番号を押しはじめた。三桁まで押したところで、指が止まった。"
    inner_voice "……かけて、何を言うんだ。" "$C_KANCHI"
    narrate "受話器は、ゆっくりと元の位置に戻された。"
    pause 0.6
}

# 第3話: 曇った窓
beat_window_fog() {
    narrate "雨で冷えた窓ガラスが、リカの息で白く曇っていた。"
    narrate "リカは人差し指で、ガラスに「カ」とひと文字だけ書いた。"
    narrate "続きを書く前に、手のひらでそれを拭き消した。"
    pause 0.5
}

# 第3話: 雨上がりの朝
beat_puddle_sky() {
    narrate "雨は夜明け前に上がっていた。"
    narrate "舗道の水たまりに、洗われたような青い空が映っている。"
    narrate "ビルの窓が朝日を跳ね返して、街じゅうが、少しだけ眩しかった。"
    pause 0.5
}

# 第3話: 洗ってあるマグカップ
beat_mug_washed() {
    narrate "給湯室の水切りかごに、カンチのマグカップが伏せてあった。"
    narrate "いつもは洗い忘れて、底に茶渋が残っているはずのカップ。"
    narrate "ふちには、まだ水滴が光っている。誰が洗ったのか、カンチは訊かなかった。"
    pause 0.5
}

# 第3話: 書き出しだけの便箋
beat_blank_letter_paper() {
    narrate "電話を切ったあと、カンチは机に向かって、便箋を一枚広げた。"
    narrate "書けたのは、一行だけ。「さとみへ」。"
    narrate "ペン先から、インクの小さな染みが、じわりと広がった。"
    narrate "カンチはその便箋を二つに折って、読みかけの本のあいだにはさんだ。"
    pause 0.6
}

# 第3話: 電話のあとの廊下
beat_satomi_after_call() {
    narrate "さとみは受話器をそっと置いた。廊下の奥から、母の声がする。"
    narrate "「元気そうだった？」と母が訊いた。"
    satomi_says "うん。……元気そうだった。"
    narrate "答えながら、さとみは、自分の声がいつもより少しだけ低いことに気づいた。"
    pause 0.6
}

# 第3話: 机の上のおにぎり
beat_onigiri() {
    narrate "その翌朝、リカの机の上に、ラップに包まれたおにぎりがひとつ置いてあった。"
    narrate "メモも、名前もない。"
    narrate "リカは周りを見回して、それから、両手で包むようにして、ゆっくりかじった。"
    narrate "梅干しが、少し酸っぱかった。"
    pause 0.6
}

# 第3話: 消えていくフロアの灯り
beat_office_lights() {
    narrate "フロアの蛍光灯が、ひとつ、またひとつと消えていく。"
    narrate "最後に残ったのは、リカの席の上の灯りだけだった。"
    narrate "帰りかけたカンチは、入口の照明スイッチの前で、足を止めた。"
    narrate "声をかけられないまま、静かにドアを閉めて、廊下を歩き出した。"
    pause 0.6
}

# 第3話: 日付だけの日記
beat_diary_date() {
    narrate "リカは日記帳を開いて、今日の日付だけを書いた。"
    narrate "ペン先が、その下で長いあいだ止まっていた。"
    narrate "結局、その日のページには、日付以外、何も書かれなかった。"
    pause 0.6
}

# 第3話: 灯りを消した部屋
beat_mikami_dark_window() {
    narrate "三上は部屋の灯りを消して、窓辺に立った。"
    narrate "ガラスを伝う雨を、しばらく黙って眺める。"
    mikami_says "……俺が口を出すことじゃない。"
    narrate "そう呟く声は、誰にも届かないまま、暗い部屋に溶けた。"
    pause 0.6
}

# 第3話: 新聞配達のバイク
beat_newspaper_bike() {
    narrate "午前四時。遠くから、新聞配達のバイクの音が近づいてきた。"
    narrate "ポストに何かが落ちる、乾いた音。そして、また遠ざかっていく。"
    narrate "朝が来てしまったことを、リカはその音で知った。"
    pause 0.5
}

# 第3話: 曲がったヘアピン
beat_hairclip() {
    narrate "リカは髪からヘアピンを外した。握りしめていたせいで、少し曲がっている。"
    narrate "指でまっすぐに直そうとして、途中でやめて、窓辺にそっと置いた。"
    pause 0.5
}

# 第4話: 駅の匂い
beat_station_smell() {
    narrate "駅が近づくにつれ、立ち食いそばの出汁の匂いが、風に混じって漂ってきた。"
    narrate "いつもと同じ匂いのはずなのに、今日だけは、どこか遠く感じられた。"
    pause 0.5
}

# 第4話: 改札の音
beat_gate_punch() {
    narrate "入場券を手に、リカは改札の前に立った。"
    narrate "駅員が券に印を入れる、かちりという小さな音がした。"
    narrate "たったそれだけの音で、リカは、もう戻れない場所へ踏み込んだ気がした。"
    pause 0.5
}

# 第4話: トランクの重さ
beat_trunk_weight() {
    narrate "荷造りには三日かかったらしい。トランクは、見た目よりずっと重そうだった。"
    narrate "カンチは持ち手を握りなおして、片方の肩を、少しだけ下げた。"
    narrate "いちばん奥に入っているものの重さを、本人だけが知っていた。"
    pause 0.5
}

# 第4話: ポケットの中のレシート
beat_receipt_pocket() {
    narrate "リカは上着のポケットに両手を入れて、震えそうな指を隠した。"
    narrate "指先に、くしゃくしゃに丸まった紙が触れた。あの喫茶店の、コーヒー二杯分のレシートだった。"
    narrate "捨てそびれたまま、季節がひとつ変わっていた。"
    pause 0.5
}

# 第4話: 梁の上の鳩
beat_pigeon_beam() {
    narrate "ホームの屋根の梁に、一羽の鳩がとまっていた。"
    narrate "ぐるる、と喉を鳴らして首を傾げ、二人を見下ろしている。"
    narrate "電車の音が近づいたとき、鳩は羽音を立てて、夕空へ飛び去った。"
    pause 0.5
}

# 第4話: 階段の上の三上
beat_mikami_stairs() {
    narrate "ホームへ上がる階段の途中で、三上は足を止めた。"
    narrate "二人の背中が見える。声をかければ、きっと届く距離だった。"
    narrate "三上は手に持っていた餞別の紙袋を握りしめて、そのまま、静かに階段を引き返した。"
    pause 0.6
}

# 第4話: 玄関の灯りとスリッパ
beat_satomi_entrance() {
    narrate "遠い町では、さとみが玄関の灯りをつけていた。"
    narrate "下駄箱の上の埃をぬぐって、客用のスリッパを、そっと揃えて置く。"
    narrate "彼がいつ着いても、迷わず上がれるように。"
    pause 0.6
}

# 第4話: 包みの結び目
beat_knot_thumb() {
    narrate "走り出した車内の窓際で、カンチは膝の上の包みを見つめていた。"
    narrate "親指が、結び目の端を、何度もなぞる。"
    narrate "ほどけば、すぐに中身がわかる。それでも、約束は約束だった。"
    pause 0.6
}

# 第4話: マフラーの端
beat_muffler() {
    narrate "ホームに吹く風が、いつのまにか冷たくなっていた。"
    narrate "出会った夏から季節がひとつ進んでいたことに、リカはこの日はじめて気づいた。"
    narrate "首に巻いたマフラーの端を、指先でくるくると丸めては、ほどいている。"
    pause 0.5
}

# 第4話: ホームの時計
beat_platform_clock() {
    narrate "ホームの柱の時計を、二人は同時に見上げた。"
    art_platform_clock
    narrate "長針が、かちりと一目盛り進んだ。"
    pause 0.5
}

# 第4話: 入線する風
beat_train_wind() {
    narrate "電車が滑り込んでくる。風がホームを走り、リカの髪を大きく乱した。"
    narrate "リカは髪を押さえずに、まっすぐ前を向いたまま立っていた。"
    narrate "押さえたら、手が震えているのが、ばれてしまいそうだったから。"
    pause 0.5
}

# 第4話: 窓の数
beat_count_windows() {
    narrate "線路の先に、電車の先頭の灯りが見えはじめた。"
    narrate "リカは、近づいてくる車両の窓の数を、ひとつずつ数えていた。"
    narrate "ひとつ、ふたつ、みっつ。数えているあいだは、隣を見なくて済んだ。"
    pause 0.5
}

# 第4話: 言いかけた言葉
beat_almost_said() {
    narrate "カンチの唇が、何かを言いかけて、かすかに開いた。"
    narrate "けれど、その言葉は音になる前に、結ばれた唇の奥へ戻っていった。"
    silence 3
    narrate "リカは、聞こえなかったふりをした。"
    pause 0.6
}

# 第4話: 通り過ぎる台車
beat_porter_cart() {
    narrate "ごろごろと音を立てて、荷物を積んだ台車が、二人のあいだを通り過ぎた。"
    narrate "駅員の「失礼します」という声が、場違いなほど明るかった。"
    narrate "二人は同時に、少しだけ笑ってしまった。笑ったあとで、ふたたび黙った。"
    pause 0.5
}

# 第4話: 胸の高さの手
beat_small_wave() {
    narrate "動き出した電車の窓に向かって、リカは手を上げた。"
    narrate "出会った日と同じ、胸の高さで、手のひらを小さく揺らす。"
    narrate "窓ガラスの向こうのカンチが、それに気づいたかどうかは、わからなかった。"
    pause 0.6
}

# 第4話: 戻ってきた音
beat_sound_returns() {
    narrate "ふいに、ホームに音が戻ってきた。"
    narrate "遠ざかる車輪の響き、構内のアナウンス、誰かの靴音。"
    narrate "世界は何事もなかったように、動き続けていた。"
    pause 0.6
}

# 最終話: 構内に響く靴音
beat_heels_echo() {
    narrate "コンクリートのホームに、リカの靴音が高く響いた。"
    narrate "かつ、かつ、かつ。足音は、自分の鼓動より少しだけ遅れて聞こえた。"
    pause 0.5
}

# 最終話: 道を空ける人波
beat_commuters_part() {
    narrate "走るリカの前で、ホームの人波が、ひとりまたひとりと身をよけていく。"
    narrate "誰も何も言わなかった。ただ、すれ違いざまに、小さく道が空いた。"
    pause 0.5
}

# 最終話: 速まる車輪の音
beat_wheel_rhythm() {
    narrate "遠くで、車輪がレールの継ぎ目を踏む音が、少しずつ間隔を詰めていく。"
    narrate "ことん、ことん、ことことこと。走り出した電車は、もう待ってはくれない。"
    pause 0.5
}

# 最終話: ホーム端の線路
beat_rails_end() {
    narrate "ホームの端。線路は大きく弧を描いて、街の向こうへ消えていく。"
    art_rails
    narrate "リカはそこで、足を止めるしかなかった。"
    pause 0.5
}

# 最終話: ガラスに触れた手のひら
beat_palm_on_glass() {
    narrate "窓の内側で、カンチは手のひらを、冷たいガラスにそっと押し当てた。"
    narrate "外には届かない。それでも、指のあいだから、ホームの灯りが滲んで見えた。"
    pause 0.5
}

# 最終話: 膝の上の包み
beat_package_lap() {
    narrate "カンチの膝の上には、結び目をほどかれないままの包みがあった。"
    narrate "指先が、角を押さえる。外では、リカの声がまだ続いている。"
    narrate "包みは、少しだけ、温かいような気がした。"
    pause 0.5
}

# 最終話: 歩道橋の三上
beat_mikami_footbridge() {
    narrate "駅を見下ろす歩道橋の上で、三上は足を止めた。"
    narrate "風に乗って、聞き慣れた声が、途切れ途切れに届いてくる。"
    narrate "三上は手すりに両手をついて、しばらく目を閉じていた。"
    pause 0.5
}

# 最終話: 洗濯物と東の空
beat_satomi_laundry() {
    narrate "遠い町の朝。さとみは、物干しにシーツを広げていた。"
    narrate "洗濯ばさみを留める手を止めて、ふと、東の空を見上げる。"
    narrate "理由は、自分でもわからなかった。ただ、しばらくそうしていた。"
    pause 0.6
}

# 最終話: 温かい缶コーヒー
beat_hot_can() {
    narrate "駅の自動販売機の前で、リカは温かい缶コーヒーを買った。"
    narrate "両手で包むと、かじかんだ指先が、じんわりとほどけていく。"
    narrate "ひと口も飲まないまま、缶はゆっくりと冷めていった。"
    pause 0.5
}

# 最終話: 消えていく街灯
beat_lamps_off() {
    narrate "夜明けが近づいて、駅前の街灯が、ひとつずつ消えていく。"
    narrate "最後の一本が消えたとき、空はもう、淡い藍色をしていた。"
    pause 0.5
}

# 最終話: 止まった鼻歌
beat_humming_stops() {
    narrate "歩きながら、リカは小さく鼻歌を歌っていた。出会った日に、口ずさんでいた節だった。"
    narrate "ふと、その音が途切れた。リカは立ち止まって、もう一度、息を吸い込んだ。"
    narrate "続きを歌う代わりに、短く笑った。"
    pause 0.5
}

# 最終話: 玄関の鍵
beat_key_in_door() {
    narrate "アパートの前。リカはポケットから鍵を取り出した。"
    art_key
    narrate "かちり、と小さな音がして、ドアが開いた。"
    narrate "部屋には、昨日と同じ朝の光が、同じように差し込んでいた。"
    pause 0.6
}

# エピローグ: 秋の朝の銀杏
beat_ginkgo_morning() {
    narrate "翌朝は、よく晴れていた。"
    narrate "通りの銀杏並木が、黄色い葉を、風のたびに少しずつ手放している。"
    narrate "カンチは、歩道に落ちた一枚を拾い上げて、すぐに元の場所へ戻した。"
    pause 0.5
}

# エピローグ: 余った名札
beat_name_tag() {
    narrate "会場の受付には、参加者の名札が、アイウエオ順に並べられていた。"
    narrate "一枚だけ、受け取り手のないまま残っている名札があった。「赤名」と、丁寧な字で書いてある。"
    narrate "幹事の手が、その名札を一度持ち上げて、そっと元の位置に戻した。"
    pause 0.6
}

# エピローグ: 白髪まじりの三上
beat_grey_mikami() {
    narrate "乾杯のあと、グラスを片手に、三上がカンチの隣へやってきた。"
    narrate "こめかみに、白いものが少し混じっている。笑うと、目尻のしわが深くなった。"
    mikami_says "来ない気がしてたよ。……いや、来てほしくなかった、のかもな。"
    narrate "三上は冗談めかして笑い、カンチのグラスに、自分のグラスを軽く当てた。"
    pause 0.6
}

# エピローグ: 空いたままの椅子
beat_empty_chair() {
    narrate "テーブルの端の椅子だけが、最後まで空いたままだった。"
    narrate "誰もそこに座らなかった。誰もそのことには、触れなかった。"
    narrate "カンチは、その椅子の背を、ときどき横目で見ていた。"
    pause 0.6
}

# エピローグ: 違う店になった喫茶店
beat_old_cafe_gone() {
    narrate "帰り道、昔の喫茶店のあった角を、遠回りして通ってみた。"
    narrate "看板は、洋服の店のものに変わっていた。ウィンドウに、見知らぬマネキンが立っている。"
    narrate "カンチはガラスに映る自分を、しばらく眺めてから、また歩き出した。"
    pause 0.6
}

# エピローグ: 絵葉書の表
beat_postcard_picture() {
    narrate "葉書の表には、明け方の海の写真が刷られていた。"
    narrate "水平線が白んで、波の端だけが、淡い金色に光っている。"
    narrate "どこの海なのかは、書かれていなかった。カンチには、それで十分だった。"
    pause 0.6
}

# エピローグ: ひとつだけ擦ったマッチ
beat_one_match() {
    narrate "カンチは、引き出しからマッチ箱を取り出した。軸は、もう何本も残っていない。"
    narrate "一本だけ擦ると、小さな炎が、暗い部屋の壁に揺れた。"
    narrate "炎はすぐに短くなって、指の近くで、静かに消えた。"
    pause 0.6
}

# エピローグ: 包みの中身
beat_cassette_reveal() {
    narrate "それから、あの日の包みに、ようやく手をかけた。"
    narrate "ほどけた結び目の下から、一本のカセットテープが出てきた。"
    art_cassette
    narrate "ラベルには、短く「聴いてね」とだけ書かれていた。"
    pause 0.6
}

# エピローグ: テープから聞こえる波音
beat_cassette_play() {
    narrate "古いラジカセに、テープを差し込む。再生ボタンが、鈍い音を立てて沈んだ。"
    narrate "ざあ、と砂まじりの波の音。その向こうで、遠く、誰かが笑っていた。"
    narrate "言葉は、どこにも入っていなかった。それでも、十分だった。"
    silence 4
}

# エピローグ: 訊かないさとみ
beat_satomi_notices() {
    narrate "廊下で、さとみの足音が止まった。ラジカセの波の音が、細く漏れている。"
    narrate "テープのラベルが、机の上に見えた。さとみは、一度だけ視線を落とした。"
    narrate "それから、何も訊かずに、湯呑みをそっとカンチの手元に置いた。"
    pause 0.6
}

# エピローグ: 細い雨と傘
beat_light_rain_umbrella() {
    narrate "窓の外で、いつのまにか細い雨が降りはじめていた。"
    art_umbrella
    narrate "傘を差した人たちが、ゆっくりと、通りを行き過ぎていく。"
    pause 0.6
}

# エピローグ: 引き出しにしまう葉書
beat_postcard_drawer() {
    narrate "カンチは葉書を、一番上の引き出しの、封筒の隣にそっとしまった。"
    narrate "引き出しを閉める音が、静かな部屋に、小さく響いた。"
    pause 0.6
}

# エピローグ: ポストに落ちる葉書
beat_rika_posts_card() {
    narrate "どこか知らない町の、夕暮れのポスト。"
    narrate "ひとりの女性が、小さな葉書を一枚、投函口の前で少しだけ迷ってから、そっと落とした。"
    narrate "ことり、という乾いた音がして、彼女は小さく笑った。どこの町かは、誰にもわからない。"
    pause 0.6
}

# エピローグ: 夜の街の灯り
beat_city_lights_close() {
    narrate "夜になって、東京の灯りが、ひとつずつ増えていく。"
    art_city_lights
    narrate "どの窓にも、それぞれの夜があった。"
    pause 0.8
}

# 第1話: すり減った靴のかかと
beat_scuffed_heel() {
    narrate "テーブルの下で、カンチの革靴のかかとが、少しすり減っているのが見えた。"
    narrate "新しい街に来たばかりなのに、靴だけは、もうずいぶん歩いてきた顔をしている。"
    inner_voice "いい靴じゃないけど、よく歩く人の靴だ。" "$C_RIKA"
    pause 0.5
}

# 第1話: 水のグラスの水滴
beat_water_glass() {
    narrate "運ばれてきた水のグラスが、うっすらと汗をかいていた。"
    narrate "リカは指先で、その水滴をなぞった。一本の筋が、ゆっくりテーブルまで落ちていく。"
    narrate "何か話さなきゃと思うのに、水滴を数えているほうが、ずっと簡単だった。"
    pause 0.5
}

# 第1話: 夕空に昇る風船
beat_balloon_sky() {
    narrate "どこかの子どもの手を離れた風船が、ふわりとビルの谷間を昇っていった。"
    narrate "リカとカンチは、同時に足を止めて、同じ方向の空を見上げた。"
    narrate "風船は、夕焼けの色を少しだけ映して、やがて見えなくなった。"
    pause 0.5
}

# 第1話: 帰り道の鼻歌（最終話への伏線）
beat_rika_hum_setup() {
    narrate "地図を鞄にしまって、リカは歩き出した。足は、自然とリズムを刻んでいた。"
    narrate "気がつくと、唇から鼻歌がこぼれていた。どこで覚えたのかわからない、名前も知らない節。"
    narrate "すれ違う誰にも聞こえないくらいの、小さな声で。"
    inner_voice "この曲、なんて曲だったっけ。……まあ、いいか。" "$C_RIKA"
    pause 0.5
}

# 第1話: 紙ナプキンのうさぎ
beat_napkin_rabbit() {
    narrate "カンチが手帳に名前を書いているあいだ、リカは紙ナプキンを小さく折っていた。"
    narrate "耳が二つ立った、ひどく不格好なうさぎ。"
    rika_says "はい、これ。名前を覚えてくれたお礼。"
    kanchi_says "……うさぎ？"
    rika_says "うさぎに見えたなら、成功。"
    narrate "カンチは笑いをこらえて、ナプキンのうさぎを、手帳のあいだにそっとはさんだ。"
    pause 0.5
}

# 第1話: 点滅する青信号
beat_blinking_signal() {
    narrate "しばらく歩いた先の横断歩道で、青信号が点滅しはじめた。"
    narrate "カンチは小走りで渡りきってから、ふと、誰かを待つように振り返った。"
    narrate "もちろん、そこにはもう誰もいなかった。赤に変わった信号だけが、静かに光っていた。"
    narrate "自分が何を待っていたのか、カンチにもよくわからなかった。"
    pause 0.5
}

# 第1話: 最初のネオンが灯る（街の視点）
beat_first_neon() {
    narrate "夜の新宿。ビルの屋上で、ひとつ目のネオンが、ちか、ちかと瞬いて灯った。"
    narrate "それを合図にしたように、看板がひとつ、またひとつと、色を点けていく。"
    narrate "街は毎晩、同じ手順で夜になる。けれど今夜だけは、少しだけ華やいで見えた。"
    pause 0.5
}

# 第1話: ドアベルの余韻
beat_door_bell() {
    narrate "店のドアを押すと、上についた小さなベルが、からん、と一度だけ鳴った。"
    narrate "二人が外へ出たあとも、ベルは、しばらく揺れていた。"
    narrate "誰もいなくなった店の中で、その余韻だけが、ゆっくりと小さくなっていく。"
    pause 0.5
}

# 第2話: 扇風機と散らばった書類
beat_office_fan() {
    narrate "古い扇風機が、首を振りながら、生ぬるい風を送っていた。"
    narrate "風にあおられて、カンチの机の書類が、ばさりと床へ散らばった。"
    narrate "リカは先にしゃがんで、一枚ずつ拾い集めた。端を揃えて手渡すとき、指は触れなかった。"
    kanchi_says "……ありがとう。"
    pause 0.5
}

# 第2話: 並んだ二つの認印
beat_two_stamps() {
    narrate "回覧された書類の承認欄に、二つの認印が並んで押されていた。"
    narrate "ひとつは「永尾」。ひとつは「赤名」。朱肉の濃さが、少しだけ違っている。"
    narrate "リカは書類を閉じる前に、その二つを、ほんの数秒だけ眺めた。"
    pause 0.5
}

# 第2話: ブラインドの光の縞
beat_blind_shadow() {
    narrate "午後。ブラインドの隙間から、細い光の縞が、机の上へ伸びていた。"
    narrate "縞は、時間をかけて、書類の上から、カンチの手の甲へと移っていく。"
    narrate "リカは頬杖をついたまま、その光が動くのを、仕事のふりをして目で追っていた。"
    pause 0.5
}

# 第2話: 足りない十円玉
beat_ten_yen() {
    narrate "廊下の公衆電話の前で、リカは財布の中をかき回していた。十円玉が、一枚足りない。"
    narrate "後ろを通りかかったカンチは、何も言わずに、ポケットから十円玉を取り出した。"
    narrate "チャリン、と硬貨の落ちる音。リカが振り向いたときには、もう背中が遠ざかっていた。"
    inner_voice "あ。お礼、言いそびれた。" "$C_RIKA"
    pause 0.5
}

# 第2話: エレベーターの階数表示
beat_elevator_numbers() {
    narrate "古いエレベーターの前で、二人は並んで待っていた。"
    narrate "階数を示す小さな灯りが、ひとつずつ、ゆっくりと降りてくる。"
    narrate "どちらも、その灯りだけを見ていた。「3」、「2」、そして、ドアの開く音。"
    pause 0.5
}

# 第2話: さとみの押し花（さとみの視点）
beat_satomi_pressed_flower() {
    narrate "同じ頃、遠い町の縁側。さとみは、庭で一番早く咲いた朝顔を、一輪だけ摘んでいた。"
    narrate "分厚い辞書のページのあいだに、花びらを広げて、そっとはさむ。"
    satomi_says "次の手紙に、入れてあげよう。"
    narrate "辞書を閉じて、その上に、湯呑みをひとつ、重石がわりにのせた。"
    pause 0.6
}

# 第2話: タクシーの窓に映る顔
beat_taxi_window_faces() {
    narrate "ふいに、タクシーの窓ガラスに、並んだ二人の顔が映った。"
    narrate "流れる街の灯りの上に、薄く重なる横顔が、ふたつ。"
    narrate "二人は、ガラスの中のお互いを見ていた。けれど、隣を向くことは、どちらもしなかった。"
    pause 0.5
}

# 第2話: 雨の匂いと夕刊
beat_rain_smell() {
    narrate "ふいに、アスファルトが濡れる前の、あの匂いが立ちのぼった。"
    narrate "ぽつり、と大きな雨粒がひとつ、リカの肩に落ちた。"
    narrate "カンチは小脇に抱えていた夕刊を広げて、リカの頭の上にかざした。"
    rika_says "新聞、濡れちゃうよ。"
    kanchi_says "もう読んだから、いい。"
    narrate "通り雨は、数分で上がった。二人は、しばらく新聞の下から出なかった。"
    pause 0.5
}

# 第2話: 小さな貝殻
beat_small_shell() {
    narrate "リカはしゃがみ込んで、波打ちぎわから、小指の爪ほどの貝殻を拾い上げた。"
    narrate "手のひらにのせて、少しのあいだ眺めてから、カンチの前に差し出した。"
    rika_says "あげる。海に来た証拠。"
    narrate "カンチは受け取って、落とさないように、シャツの胸ポケットにしまった。"
    pause 0.5
}

# 第2話: 外された腕時計
beat_watch_off() {
    narrate "ふと、カンチは自分の腕時計を外して、ポケットにしまった。"
    narrate "針の動く音が、急に耳についたからだった。"
    narrate "時計のない手首を、夜風がすっと撫でていく。今だけは、時間を数えたくなかった。"
    pause 0.5
}

# 第3話: 留守番電話のランプ
beat_answering_machine() {
    narrate "部屋の隅の留守番電話の赤いランプが、ゆっくりと点滅していた。"
    narrate "再生ボタンを押すと、ざあ、という微かな雑音と、誰かが息をのむ気配だけが、三秒ほど続いた。"
    narrate "メッセージは、それで終わりだった。カンチは、その三秒を、もう一度だけ再生した。"
    pause 0.6
}

# 第3話: トタン屋根の雨（さとみの視点）
beat_satomi_tin_roof() {
    narrate "同じ雨は、遠い町のトタン屋根も、ぱらぱらと叩いていた。"
    narrate "さとみは軒先に走り出て、干しっぱなしだった洗濯物を、腕いっぱいに取り込んだ。"
    narrate "濡れたシーツの冷たさが、頬に触れる。遠い東京も、雨なのだろうか、とふと思った。"
    pause 0.6
}

# 第3話: 椅子にかけられた紺の傘
beat_mikami_umbrella() {
    narrate "その朝、リカの椅子の背には、地味な紺色の傘が、一本かけてあった。"
    narrate "名前も、メモもない。ただ、窓際の傘立てに、一本分の隙間が空いていた。"
    rika_says "……誰の傘だろ。"
    narrate "返す相手がわからないまま、リカはその傘を、机の脇に立てかけておいた。"
    pause 0.5
}

# 第3話: 高架下を通る貨物列車（街の視点）
beat_under_tracks() {
    narrate "夜明け前の高架下を、貨物列車がゆっくり通っていった。"
    narrate "頭の上で、重い車輪がレールを踏むたびに、足もとの水たまりが、細かく震えた。"
    narrate "音が遠ざかると、水面は、また静かな夜の色に戻った。"
    pause 0.5
}

# 第3話: 深夜ラジオ
beat_night_radio() {
    narrate "カンチは枕もとのラジオを、音がほとんど聞こえないくらいに絞って、つけた。"
    narrate "深夜の番組で、パーソナリティが、リスナーの葉書を静かに読み上げている。"
    narrate "「……遠くにいる人のことを、考えていました。」誰かの言葉が、雨音の合間に消えていく。"
    narrate "カンチは目を閉じて、続きを聞くともなく聞いていた。"
    pause 0.6
}

# 第3話: のびたカップ麺
beat_three_minutes() {
    narrate "リカは、お湯を注いだカップ麺の蓋の上に箸をのせて、時計を見た。"
    narrate "三分。待つには、少し長すぎる時間だった。"
    narrate "ふと気がつくと、五分以上たっていて、麺はすっかり柔らかくなっていた。"
    rika_says "……のびてる。"
    narrate "リカは小さく笑って、のびた麺を、ゆっくりすすった。"
    pause 0.5
}

# 第3話: 襟の内側の予備ボタン
beat_spare_button() {
    narrate "受話器を置いたあと、カンチはシャツの襟の内側に、小さな予備ボタンが縫いつけてあるのに、あらためて気づいた。"
    narrate "ていねいな糸の始末。さとみの針目だった。"
    narrate "いつ縫ってくれたのか、思い出せない。カンチは、親指の腹で、そのボタンをそっと撫でた。"
    pause 0.6
}

# 第3話: 最後の雨だれ
beat_last_drop() {
    narrate "夜明け前、雨は、いつのまにか止んでいた。"
    narrate "軒先から、最後のひと雫が、ぽとり、と落ちる。"
    silence 3
    narrate "どの部屋でも、誰かが、その音のあとの静けさを聞いていた。"
    pause 0.6
}

# 第4話: 三本の口紅
beat_rika_lipstick() {
    narrate "朝、リカは鏡の前に、口紅を三本並べていた。"
    narrate "いちばん派手な色を手に取って、やめた。次の色も、やめた。"
    narrate "結局、選んだのは、出会った日にもつけていた、いつもの色だった。"
    inner_voice "最後くらい、いつもの私で行こう。" "$C_RIKA"
    pause 0.5
}

# 第4話: 空っぽになった部屋
beat_empty_room() {
    narrate "同じ朝、カンチの下宿は、すっかり空っぽになっていた。"
    narrate "壁には、ポスターを貼っていた跡が、四角く白く残っている。"
    narrate "畳の上にも、荷物の形に日焼けしなかった部分が、ぽっかり浮かんでいた。"
    narrate "カンチは窓を一度だけ開けて、ゆっくりと閉めた。鍵は、大家さんの郵便受けに落とした。"
    pause 0.6
}

# 第4話: 売店のおばさんの一言
beat_kiosk_lady() {
    narrate "改札の脇の売店で、おばさんが、新聞の束を積み直していた。"
    narrate "トランクを提げた若い人が通りかかると、おばさんは顔も上げずに、声をかけた。"
    narrate "「お気をつけて。」見知らぬ人の、ありふれた、あたたかい一言だった。"
    pause 0.5
}

# 第4話: 跡だけ残るカンチの机（三上の視点）
beat_mikami_empty_desk() {
    narrate "その夕方、オフィスでは、三上がカンチの机の前に立っていた。"
    narrate "名札のあった場所に、うっすらとした跡が残っている。"
    narrate "引き出しの中は空っぽなのに、なぜか書類の端だけが、きちんと揃えられていた。"
    mikami_says "……あいつらしいな。"
    pause 0.6
}

# 第4話: 時刻表に引かれた鉛筆の丸（さとみの視点）
beat_satomi_timetable() {
    narrate "遠い町の小さな駅。さとみは、待合室の壁の時刻表の前に立っていた。"
    narrate "鉛筆で、東京からの列車の到着時刻に、小さな丸をつける。"
    narrate "家に帰ってからも、何度かその時刻を、居間の時計と見比べた。"
    pause 0.6
}

# 第4話: 袖に隠した腕時計
beat_watch_hidden() {
    narrate "リカは左の袖をそっと引き下ろして、腕時計を隠した。"
    narrate "時刻を見てしまえば、あとどれだけ一緒にいられるか、数えてしまうから。"
    narrate "かわりに、ホームの屋根の梁のあたりを、ぼんやりと見上げていた。"
    pause 0.5
}

# 第4話: 隣の空いた席
beat_empty_seat() {
    narrate "車内の座席は、がらんと空いていた。カンチは窓際に座って、隣の席に、鞄をどさりと置いた。"
    narrate "しばらくして、その鞄を膝の上へ移した。隣の席が、ぽっかりと空いた。"
    narrate "誰かが座るはずだったわけではない。ただ、空いているのが、少し落ち着かなかった。"
    pause 0.5
}

# 第4話: 長く伸びる車掌の笛
beat_conductor_whistle() {
    narrate "ホームの端で、車掌の笛が、長く、ぴい、と鳴った。"
    narrate "音は、ホームの屋根に当たって、少しだけ遅れて、また戻ってきた。"
    narrate "その響きが消えたとき、二人のあいだの空気が、ほんの少し硬くなった。"
    pause 0.5
}

# 最終話: 白い息
beat_white_breath() {
    narrate "走るリカの口もとから、白い息が、ぱっと散った。"
    narrate "叫ぶたびに、小さな雲がひとつ生まれて、夕方の冷たい空気に、すぐ溶けていった。"
    pause 0.5
}

# 最終話: 差し出されたハンカチ
beat_stranger_handkerchief() {
    narrate "通路の向かいの席の老婦人が、じっとカンチの横顔を見ていた。"
    narrate "何も言わずに、きれいにたたまれたハンカチを、そっと差し出す。"
    kanchi_says "……すみません。"
    narrate "言われて初めて、カンチは、自分の頬が濡れていることに気づいた。"
    pause 0.6
}

# 最終話: ラジオの音を絞る売店のおばさん
beat_kiosk_radio_down() {
    narrate "売店では、さっきトランクの青年に声をかけたおばさんが、小さなラジオの音を、つまみでそっと絞った。"
    narrate "走っていく若い女の人の背中を、手を止めて、黙って見送る。"
    narrate "おばさんは、何か言いかけて、やめた。"
    pause 0.5
}

# 最終話: 言えなかった「いってらっしゃい」
beat_unsaid_send_off() {
    narrate "線路の先を見つめたまま、リカは、小さく息を吐いた。"
    inner_voice "いってらっしゃい、って、言えばよかった。" "$C_RIKA"
    inner_voice "さよならでも、頑張ってでもなくて。ただ、それだけ。" "$C_RIKA"
    pause 0.6
}

# 最終話: 鉄橋の光と影
beat_girder_light() {
    narrate "電車は、大きな川にかかる鉄橋へさしかかった。"
    narrate "鉄骨の影が、一定の間隔で、窓をよぎっていく。光、影、光、影。"
    narrate "そのたびに、カンチの横顔が、明るくなって、また暗くなった。"
    pause 0.5
}

# 最終話: かすれる声
beat_voice_cracks() {
    narrate "叫び続けた声が、ふいにかすれて、ひっくり返った。"
    narrate "リカは咳き込んで、それから、自分の声のひどさに、ふっと吹き出した。"
    rika_says "……なにこれ。ひどい声。"
    narrate "笑っているのか、泣いているのか。リカ自身にも、区別がつかなかった。"
    pause 0.6
}

# エピローグ: 会場の前のネクタイ
beat_hall_tie() {
    narrate "会場の入口の前で、カンチはガラス扉に映った自分のネクタイを確かめた。"
    narrate "結び目は、まっすぐだった。曲がっているのを指摘してくれる人は、今日はいない。"
    narrate "それでも一度だけ、襟もとに手をやってから、扉を押した。"
    pause 0.5
}

# エピローグ: 回される古い集合写真
beat_old_group_photo() {
    narrate "誰かが、古い集合写真を、テーブルの端から端へ回しはじめた。"
    narrate "社員旅行の写真らしい。若い顔が、ずらりと並んでいる。"
    narrate "後列の端に、笑っているカンチがいる。その隣の顔は、撮った人の親指で、半分隠れていた。"
    narrate "カンチは写真を、何も言わずに、次の人に回した。"
    pause 0.6
}

# エピローグ: 角砂糖をひとつで止める
beat_sugar_again() {
    narrate "表通りの別の喫茶店に入って、カンチはコーヒーを頼んだ。"
    narrate "角砂糖をひとつ落として、手がもうひとつをつまみかけて、止まった。"
    narrate "ひとりで、少し笑った。今のコーヒーには、ひとつで、ちょうどよかった。"
    pause 0.5
}

# エピローグ: クロークの番号札
beat_cloak_tag() {
    narrate "受付のそばのクロークで、カンチは上着を預けて、小さな番号札を受け取った。"
    narrate "番号は十七。ポケットに入れかけて、手のひらの中で、少しのあいだ転がした。"
    narrate "この札が、ちゃんと自分のところへ戻ってくるのが、なぜか、ありがたく思えた。"
    pause 0.5
}

# エピローグ: さとみからの短い便り
beat_satomi_note() {
    narrate "その年の暮れ、カンチの手もとに、さとみからの短い便りが届いていた。"
    narrate "「お元気ですか。こちらは、裏の柿が、たくさんなりました。」"
    narrate "それだけの文面が、かえって、あたたかかった。カンチは、返事の便箋を、机の上に広げた。"
    pause 0.6
}

# エピローグ: タクシーのラジオ
beat_taxi_tune() {
    narrate "帰りのタクシーで、運転手が、ラジオの音量をほんの少し上げた。"
    narrate "どこかで聞いたことのある節が、流れ出した。名前は、思い出せない。"
    narrate "カンチは、窓の外の街の灯りを見たまま、その曲の名前を、あえて、尋ねなかった。"
    pause 0.6
}

# エピローグ: 二つ入れて顔をしかめる
beat_rika_sugar() {
    narrate "遠い街のカフェで、リカはコーヒーに角砂糖を二つ落とした。"
    narrate "ひと口飲んで、ほんの少し、顔をしかめる。昔ほど、甘いのが好きではなくなっていた。"
    narrate "それでも、ふっと笑って、カップをもう一度、口に運んだ。"
    pause 0.5
}

# エピローグ: 風鈴
beat_wind_chime() {
    narrate "開け放した窓の外で、風鈴が、ちりん、と一度だけ鳴った。"
    narrate "引き出しを閉める手が、ふと止まる。音の余韻が、部屋の中にゆっくりと広がって、消えた。"
    narrate "季節は、いつのまにか、あの夏に近づいていた。"
    pause 0.5
}

# エピローグ: ベランダの向かいの窓
beat_balcony_windows() {
    narrate "夕暮れのベランダに出ると、向かいの建物の窓に、ぽつりぽつりと灯りがともりはじめていた。"
    narrate "ひとつひとつの窓に、誰かの夕食の時間と、誰かの今日の終わりがある。"
    narrate "カンチは手すりに腕をのせて、しばらく、その灯りが増えていくのを眺めていた。"
    pause 0.6
}

# エピローグ: 夜明けの自転車
beat_final_dawn_bike() {
    narrate "夜が明けるころ、新聞配達の自転車が、まだ静かな通りを、ゆっくりと走っていった。"
    narrate "朝の空気の中に、ペダルの規則正しい音と、遠くの電車の音が、少しずつ重なっていく。"
    narrate "どこかで、誰かの一日が、またはじまろうとしていた。"
    pause 0.6
}

# 番外編7: 三上、初めての出勤
m_first_arrival() {
    narrate "三上が、この職場に初めて足を踏み入れた朝のことだ。"
    narrate "廊下の窓から差す光の中で、誰かが書類を抱えて、小走りに通り過ぎていった。"
    narrate "三上は、自分の机の場所を確かめて、静かに椅子を引いた。ここで、長く働くことになる。"
    pause 0.5
}

# 番外編7: 新しく来た永尾
m_kanchi_new() {
    narrate "ある月曜、課に新しい顔が加わった。永尾完治。緊張で、挨拶の声が少し裏返っていた。"
    narrate "三上は笑わなかった。ただ、自分の隣の席を、静かに指さした。"
    mikami_says "そこ、空いてるから。使って。"
    pause 0.5
}

# 番外編7: 三上のブラック
m_black_coffee() {
    narrate "三上は、毎朝、同じ紙コップのブラックコーヒーを机に置く。砂糖も、ミルクも、いらない。"
    narrate "隣の席で、カンチが砂糖の袋を二つ破っているのが、横目に見えた。"
    narrate "好みは違っても、並んで飲む朝のコーヒーは、悪くないものだった。"
    pause 0.5
}

# 番外編7: フロアの笑い声
m_laugh_floor() {
    narrate "フロアの向こうで、リカの笑い声が弾けた。誰かの冗談に、全身で笑う声だった。"
    narrate "ふと、三上の手が止まる。その声は、この職場の空気を、ひとつ明るくしている気がした。"
    narrate "三上は、また書類に目を落とした。何事もなかったように。"
    pause 0.5
}

# 番外編7: 鉛筆の書き込み
m_pencil_marks() {
    narrate "カンチから受け取った書類の余白に、鉛筆で、細かい書き込みがあった。"
    narrate "疑問、確認、小さな丸。ていねいな字だった。迷いながらも、手を抜かない人の字だ。"
    narrate "三上は、その余白に、短く「了解」とだけ書き添えて、返した。"
    pause 0.5
}

# 番外編7: 屋上のひとり
m_roof_alone() {
    narrate "昼休み、三上は、屋上の隅のベンチで、パンをひとつかじっていた。"
    narrate "下のほうから、リカとカンチの話し声が、風に乗って切れ切れに届く。"
    narrate "三上は、聞こえないふりをして、雲の形を数えた。ひとつ、ふたつ、みっつ。"
    pause 0.6
}

# 番外編7: 夜遅くの電話
m_late_call() {
    narrate "残業の夜、デスクの電話が鳴った。受話器の向こうは、少し息の上がったカンチだった。"
    narrate "用件は、明日の資料のことだけ。けれど、声の奥に、言えずにいる何かが聞こえた。"
    mikami_says "……明日でいい。今日は、もう帰れ。"
    narrate "電話を切ってからも、三上は、しばらく受話器から手を離せなかった。"
    pause 0.6
}

# 番外編7: 傘を買う
m_buy_umbrella() {
    narrate "雨の予報の朝、三上は、駅前の店で、地味な紺色の傘を一本、買った。"
    narrate "自分のものではない。レジで、店員が「プレゼントですか」と聞いた。"
    mikami_says "いえ。ただの、預かりものです。"
    narrate "包まれた傘を鞄に入れて、三上は、会社へ向かう坂道を、少しだけ早足で上った。"
    pause 0.6
}

# 番外編7: 温かいカップ
m_warm_cup() {
    narrate "その朝は、急に冷え込んだ。カンチは、いつもより青い顔で、席に着いた。"
    narrate "三上は、給湯室で、二つの湯呑みにお茶を注いだ。ひとつを、何も言わずに、カンチの机に置く。"
    kanchi_says "……ありがとうございます。"
    mikami_says "冷めるぞ。"
    pause 0.5
}

# 番外編7: 窓ガラスの練習
m_window_practice() {
    narrate "誰もいない会議室。三上は、夕暮れの窓ガラスに映る、自分の顔に向かって立った。"
    narrate "言いたい言葉が、ひとつだけあった。口を開いて、閉じて、もう一度、開いた。"
    narrate "結局、何も言わずに、カーテンを閉めた。言葉は、喉の奥に、静かにしまわれた。"
    pause 0.7
}

# 番外編7: 餞別の住所録
m_farewell_gift() {
    narrate "カンチの転勤が決まった日。三上は、小さな革の住所録を、机の上に滑らせた。"
    narrate "中には、職場の仲間の連絡先が、ていねいな字で書き写されていた。"
    mikami_says "どこにいても、困ったら、誰かには繋がる。"
    narrate "カンチは、一瞬、言葉を失って、それから、深く頭を下げた。"
    pause 0.6
}

# 番外編7: 階段を数える
m_count_steps() {
    narrate "別れの日の朝、三上は、駅の階段を、一段ずつ数えながら上っていた。"
    narrate "三十八段。毎日上っているはずなのに、今日は、ひどく長く感じた。"
    narrate "上りきったとき、もう一度だけ、下を振り返った。人の流れだけが、見えた。"
    pause 0.5
}

# 番外編7: 二つの鉢植え
m_two_plants() {
    narrate "カンチが去ったあとの机には、小さな鉢植えが、ひとつ残されていた。"
    narrate "三上は、少し迷ってから、それを自分の窓辺へ運んだ。もうひとつの鉢の、隣に。"
    narrate "水をやりながら、独りごとのように呟いた。"
    mikami_says "枯らしたら、あいつに怒られるな。"
    pause 0.5
}

# 番外編7: 翌朝の机
m_next_morning() {
    narrate "翌朝、三上はいつもより少し早く出社して、隣の席を見た。"
    narrate "空っぽの机の上を、朝の光が、静かに横切っている。"
    narrate "ブラックのコーヒーをひと口。苦さが、いつもより、はっきりと舌に残った。"
    pause 0.6
}

# 番外編7: カンチからの手紙
m_letter_from_kanchi() {
    narrate "ひと月ほどして、カンチから、短い手紙が届いた。新しい職場のこと、食べたもの、天気のこと。"
    narrate "最後の一行だけは、少し字が小さかった。「ありがとうございました。」"
    narrate "三上は、手紙を、二度読んだ。それから、引き出しの一番手前に、静かにしまった。"
    pause 0.6
}

# 番外編7: 三上の手帳
m_notebook() {
    narrate "夜、三上は、手帳の最後のページを開いた。罫線の上に、一行だけ書いてみる。"
    narrate "書いた文字を、消しゴムでそっと消した。紙の表面が、うっすら白く毛羽立つ。"
    narrate "何を書いたのかは、三上自身しか知らない。手帳は、静かに閉じられた。"
    pause 0.6
}

# 番外編7: 去っていくリカ
m_rika_leaves() {
    narrate "リカが、この職場を去る日。段ボールをひとつ抱えて、エレベーターの前に立っていた。"
    narrate "三上は、扉が開くまでのあいだ、並んで立った。話すことは、もう、特になかった。"
    mikami_says "……元気で。"
    rika_says "うん。そっちも。"
    narrate "扉が閉まる。階数表示の灯りが、ひとつずつ、下へと降りていった。"
    pause 0.6
}

# 番外編7: 何年かのち
m_years_later() {
    narrate "それから、何年かが過ぎた。三上の窓辺の鉢植えは、いつのまにか、ずいぶん大きくなっていた。"
    narrate "春には小さな花をつけ、秋には、葉の色が少し深くなる。季節は、黙って、巡っていく。"
    narrate "三上は、じょうろを傾けながら、ふと、あの夏の日の話し声を思い出した。"
    pause 0.6
}

# 番外編7: 名札を書く
m_name_card() {
    narrate "同窓の集まりの前夜、幹事を引き受けた三上は、ひとり、名札を書いていた。"
    narrate "一枚ずつ、ていねいに。「永尾」。「三上」。そして、少し手を止めて、「赤名」。"
    narrate "来るかどうかは、わからない。それでも、その名札だけは、並べておきたかった。"
    pause 0.7
}

# 番外編7: 最後の灯り
m_last_light() {
    narrate "集まりが終わったあと、三上は、会場の灯りを、ひとつずつ消して回った。"
    narrate "最後のスイッチに、指をかける。暗くなる前の、ほんの一瞬、がらんとした部屋が、見えた。"
    mikami_says "……いい夜だった。"
    narrate "カチ、と小さな音がして、部屋は、静かな暗闇に包まれた。"
    pause 0.8
}

# 番外編8: 朝の蕾
s_morning_buds() {
    narrate "遠い町の朝。さとみは、縁側の鉢の朝顔の蕾が、ほんの少し膨らんでいるのに気づいた。"
    narrate "水をやりながら、小さな声で、蕾に話しかける。"
    satomi_says "今日は、咲くかな。"
    pause 0.5
}

# 番外編8: 最初の一行
s_first_line() {
    narrate "さとみは、卓袱台に便箋を広げて、ペンを握ったまま、しばらく動かなかった。"
    narrate "「お元気ですか」。それだけ書いて、ペン先を、紙から離す。"
    narrate "次の言葉を探して、湯呑みのお茶が、すっかり冷めてしまった。"
    pause 0.6
}

# 番外編8: 赤いポスト
s_red_mailbox() {
    narrate "さとみは、封をした手紙を持って、角の赤いポストまで、歩いていった。"
    narrate "投函口の前で、一度だけ、手紙の表書きを確かめる。ためらってから、そっと手を離した。"
    narrate "かたん、と小さな音がした。手紙は、もう、手の届かないところへ行った。"
    pause 0.6
}

# 番外編8: 漬け物
s_pickles() {
    narrate "午後は、隣のおばあさんに教わって、大根の漬け物を漬けた。"
    narrate "塩のまぶし方、石の重さ。おばあさんの手は、迷いなく動いて、さとみは、真似をするのに一生懸命だった。"
    narrate "「おいしくなるまで、時間がかかるんよ」とおばあさんが笑った。さとみも、つられて笑った。"
    pause 0.5
}

# 番外編8: 襟のボタン
s_collar_button() {
    narrate "夕方、さとみは、白いシャツの襟の内側に、小さな予備ボタンを縫いつけていた。"
    narrate "針に糸を通して、ひと針ずつ、慎重に。糸の端を、玉結びにして、そっと切る。"
    narrate "誰かが気づいてくれるかどうかは、どちらでもよかった。ただ、縫っているあいだは、心が静かだった。"
    pause 0.6
}

# 番外編8: 時刻表
s_timetable() {
    narrate "駅の待合室の壁の時刻表を、さとみは、指でなぞって確かめた。"
    narrate "東京行きは、一日に、ほんの数本。乗る予定はない。ただ、数字を見ているだけだった。"
    narrate "ホームの端で、のんびりとした風が、時刻表の紙をはためかせた。"
    pause 0.5
}

# 番外編8: 電話の横のメモ帳
s_phone_notepad() {
    narrate "電話のそばのメモ帳に、さとみは、鉛筆で、ひとつの名前を書いた。"
    narrate "眺めて、ページをそっと破って、小さく折りたたんで、引き出しにしまった。"
    narrate "ダイヤルを回す勇気は、今日は、出なかった。それでも、書いたことだけで、少し息がしやすくなった。"
    pause 0.6
}

# 番外編8: 秋祭りの太鼓
s_autumn_drums() {
    narrate "秋の夕暮れ、遠くのほうから、祭りの太鼓の音が、風に乗って聞こえてきた。"
    narrate "どん、どん、と腹に響く音。さとみは、縁側に腰かけて、膝の上に手を重ねた。"
    narrate "太鼓の音が止むまで、さとみは、誰とも話さずに、ただ、そこに座っていた。"
    pause 0.6
}

# 番外編8: 友だちの問い
s_friend_asks() {
    narrate "幼なじみが、縁側にお茶を持って訪ねてきた。ひとしきり話したあと、ふっと声を落とす。"
    narrate "「……待ってるの？」"
    satomi_says "待ってる、っていうより……手紙を、書いてるだけ。"
    narrate "友だちは、それ以上は、何も訊かなかった。お茶を、ゆっくり飲み干した。"
    pause 0.6
}

# 番外編8: 初霜
s_first_frost() {
    narrate "その朝、庭の草に、うっすらと白い霜がおりていた。"
    narrate "さとみは、朝顔の鉢を、軒下へ運んで、枯れた蔓を、そっとほどいた。"
    narrate "種が、ころりと手のひらに落ちた。小さな、黒い粒。来年の分だった。"
    pause 0.6
}

# 番外編8: 種の封筒
s_seed_envelope() {
    narrate "さとみは、集めた朝顔の種を、小さな紙の封筒に分けて入れた。"
    narrate "表には、鉛筆で、「来年の夏」とだけ書く。封をして、缶の中の一番上に重ねた。"
    narrate "缶の蓋を閉める音が、台所に、ことりと響いた。"
    pause 0.5
}

# 番外編8: 出さなかった手紙
s_unsent_letter() {
    narrate "さとみは、夜更けに、一通の長い手紙を書き終えた。三枚。読み返して、そっと畳む。"
    narrate "封筒に入れて、切手も貼ったのに、結局、ポストへは持っていかなかった。"
    narrate "引き出しの奥へ、他の手紙と並べて、しまう。いつか読んでもらえる日が来るかも、と思いながら。"
    pause 0.6
}

# 番外編8: 年賀状
s_new_year_card() {
    narrate "年の暮れ。さとみは、年賀状の宛名を、一枚ずつ丁寧に書いていた。"
    narrate "あの人の名前の前で、ペンが止まる。そして、短く、ひとこと添えた。「今年も、元気で。」"
    narrate "それだけで、十分だった。それだけが、いちばん、言いたいことだった。"
    pause 0.6
}

# 番外編8: 春の布団干し
s_spring_airing() {
    narrate "春の最初の暖かい日、さとみは、布団を庭に出して、物干しにかけた。"
    narrate "ぱんぱんと叩くたびに、冬の湿った匂いが、光の中に散っていく。"
    narrate "空を見上げた。雲の動きが、ずいぶん軽くなっていた。"
    pause 0.5
}

# 番外編8: 低いラジオ
s_radio_low() {
    narrate "夕食の支度をしながら、さとみは、台所の小さなラジオを、低い音でつけていた。"
    narrate "天気予報が、東京の空模様を、さらりと伝える。「明日は、晴れでしょう」。"
    narrate "味噌汁をかき混ぜる手が、ほんの少しだけ止まった。それから、また、ゆっくり動き出した。"
    pause 0.5
}

# 番外編8: 遠い汽笛
s_far_whistle() {
    narrate "夜更けに、遠くのほうで、汽笛が一度だけ鳴った。"
    narrate "さとみは、布団の中で、目を開けたまま、その音の消えていくのを聞いていた。"
    narrate "どこへ向かう列車なのかは、わからない。けれど、誰かが、どこかへ旅立っている。それだけで、不思議と、心強かった。"
    pause 0.6
}

# 番外編8: 夜学で自分の名前を書く
s_evening_class() {
    narrate "さとみは、町の公民館の夜の教室に、通いはじめていた。"
    narrate "最初の日、配られた名簿の空欄に、先生が言った。「お名前を、ご自分で書いてください」。"
    narrate "ゆっくりと、一画ずつ。「さとみ」。自分の名前を、自分の字で書くのは、思いのほか、胸に染みた。"
    pause 0.7
}

# 番外編8: また夏
s_summer_again() {
    narrate "一年が、巡った。縁側の鉢に、今年も、朝顔が咲いた。去年の種から育った、青い花だった。"
    narrate "さとみは、そっと一輪を摘んで、掌にのせた。朝露が、花びらの上で、小さく光った。"
    satomi_says "今年もちゃんと、咲いたよ。"
    pause 0.6
}

# 番外編8: おかえり
s_homecoming() {
    narrate "玄関の戸が、からりと開いた。さとみは、台所から、手を拭きながら出てきた。"
    satomi_says "おかえり。"
    narrate "それ以上は、何も言わなかった。ただ、土間に、スリッパを、ひとつ、そっと揃えて置いた。"
    narrate "長い手紙の返事は、それで、十分に届いていた。"
    pause 0.7
}

# 番外編8: 新しい便箋
s_new_letter() {
    narrate "夜、さとみは、真新しい便箋を、卓袱台に広げた。いつもの宛名ではなく、まだ誰宛てでもない、白い一枚。"
    narrate "ペンを手にして、窓の外を、ちらりと見る。夜風が、カーテンを静かに揺らしていた。"
    narrate "書きたいことは、まだたくさんある。さとみは、一行目を、ゆっくりと書きはじめた。"
    pause 0.8
}

# 定期券の写真（第1話）
beat_commuter_pass() {
    narrate "定期入れの中の写真は、緊張してこわばった顔をしていた。"
    narrate "カンチは改札を通るたび、その顔をちらりと見ては、少しだけ目をそらした。"
    inner_voice "この顔で、この街の人間になれるんだろうか。" "$C_KANCHI"
    pause 0.5
}

# 東京の歩く速さ（第1話）
beat_city_pace() {
    narrate "東京の人は、歩くのが速い。信号が青に変わる前から、もう足が動いている。"
    narrate "カンチは何度も人の肩にぶつかりそうになって、そのたびに小さく頭を下げた。"
    narrate "人波の中で、立ち止まっているのは、地図を握ったリカと、彼だけだった。"
    pause 0.5
}

# 手の甲のメモ（第1話）
beat_hand_memo() {
    narrate "リカの左手の甲に、青いボールペンで、小さな文字が書いてあった。"
    narrate "「新宿　迷わない」。紙がなかったので、朝の自分への言いつけを、そのまま手に書いたのだ。"
    kanchi_says "……それ、あんまり効いてないですね。"
    rika_says "うるさいなあ。"
    narrate "コーヒーカップを持ち上げるたび、その文字が、ちらちらと見えた。リカは、消さなかった。"
    pause 0.5
}

# 付箋だらけのガイドブック（第1話）
beat_guidebook_tabs() {
    narrate "段ボールの底から、ガイドブックが一冊出てきた。付箋が、ページの端からぞろぞろとはみ出している。"
    narrate "ぱらぱらとめくる。行ったことのない場所に、赤いペンで丸がしてあった。"
    inner_voice "いつか、誰かと行けたらいいな。" "$C_RIKA"
    narrate "リカは本を、いちばん手の届きやすい棚に立てた。"
    pause 0.5
}

# 抜けない故郷の抑揚（第1話）
beat_dialect_slip() {
    narrate "話しているうちに、カンチの言葉に、つい故郷の抑揚が混じった。"
    narrate "本人は気づいて、すぐに口を閉じた。リカは聞こえなかったふりをして、にっと笑った。"
    rika_says "今の、もう一回言って。"
    kanchi_says "……言いません。"
    narrate "耳の先が、少し赤くなっていた。"
    pause 0.5
}

# 遠くの花火（第1話）
beat_distant_fireworks() {
    narrate "二人が背を向けて歩きだしたあと、遠くのほうで、どん、と低い音がした。"
    narrate "ビルの隙間から、花火の端だけが、ちらりと見えた。"
    narrate "カンチも、リカも、別々の場所で、同じ夜空を見上げていた。"
    pause 0.5
}

# リカの口癖（第1話）
beat_daijoubu() {
    narrate "「大丈夫」。それがリカの口癖だった。"
    narrate "道に迷っても、財布を忘れても、リカはいつも、まず先に、そう言って笑う。"
    kanchi_says "本当に、大丈夫なんですか。"
    rika_says "大丈夫、大丈夫。……たぶん。"
    narrate "最後の「たぶん」だけが、小さな声だった。"
    pause 0.5
}

# 白線だけを踏む（第1話）
beat_crosswalk_lines() {
    narrate "横断歩道の白い線だけを選んで、カンチは歩いた。"
    narrate "子どもの頃、故郷の道でも、よくこうして遊んだ。"
    narrate "車は一台も来ない。それなのに、黒いところを踏まないように、最後まで慎重に渡りきった。"
    inner_voice "こんなこと、東京でも、やってるんだな。" "$C_KANCHI"
    pause 0.5
}

# ほどけた靴ひも（第1話）
beat_shoelace() {
    narrate "店を出ようと立ち上がったカンチの靴ひもが、片方だけほどけていた。"
    narrate "リカは「ほどけてるよ」と言いかけて、やめた。"
    narrate "彼がしゃがんで、きゅっと結び直すのを、黙って待った。"
    narrate "待つ時間が、思いのほか、悪くなかった。"
    pause 0.5
}

# 十分だけ早い目覚まし（第1話）
beat_alarm_early() {
    narrate "寝る前に、カンチは目覚まし時計のつまみを、いつもより十分だけ早めた。"
    narrate "理由は、自分でもよくわからなかった。ただ、明日は、少しだけゆっくり歩きたい気がした。"
    narrate "ゆっくり歩けば、あの喫茶店の前を、通れるかもしれない。"
    inner_voice "……そんな理由じゃない。たぶん。" "$C_KANCHI"
    pause 0.6
}

# 食堂の向かいの席（第2話）
beat_cafeteria_tray() {
    narrate "社員食堂の昼どき。カンチがトレイを持って空席を探していると、背後から声がした。"
    rika_says "ここ、空いてるよ。"
    narrate "リカは、自分の向かいの椅子を、足でそっと引いてみせた。"
    narrate "ほかにも空席はあった。カンチはそれに気づいていたが、黙って、そこに座った。"
    narrate "味噌汁の湯気ごしに、リカの笑った顔が、少しだけにじんで見えた。"
    pause 0.5
}

# ホワイトボードの太陽（第2話）
beat_whiteboard_doodle() {
    narrate "会議が終わったあとのホワイトボードの隅に、小さな太陽の落書きが残っていた。"
    narrate "リカが、会議中、退屈しのぎに描いたものだった。"
    narrate "消す係のカンチは、イレーザーを持ったまま、しばらく動かなかった。"
    narrate "結局、太陽のまわりだけを避けて、ほかの文字を、きれいに消した。"
    pause 0.5
}

# ひとつ多いお土産（第2話）
beat_souvenir_sweets() {
    narrate "出張帰りのカンチが、個包装のお菓子を、机の上に配って回った。"
    narrate "リカの机には、一つ多く置かれていた。誰も気づかない、ほんの一つ。"
    rika_says "あれ、私だけ二つ？"
    kanchi_says "……数、間違えただけです。"
    narrate "リカは「ふうん」と言って、二つめを、大切そうに引き出しにしまった。"
    pause 0.5
}

# エレベーターに残る匂い（第2話）
beat_hand_cream() {
    narrate "エレベーターの中に、ほのかな花の匂いが、残っていた。"
    narrate "リカが使っているハンドクリームだった。カンチは、それが誰の匂いか、もう知っている。"
    narrate "階数表示の数字が一つずつ増えるあいだ、カンチは、息を少しだけ浅くした。"
    narrate "扉が開くと、匂いは、廊下の空気に溶けて、消えた。"
    pause 0.5
}

# 映画の半券の栞（第2話）
beat_mikami_bookmark() {
    narrate "三上は、読みかけの文庫本の栞に、古い映画の半券を使っていた。"
    narrate "ページをめくるたびに、それが机の上で、ひらりと揺れる。"
    mikami_says "終わったあとで、ふと思う。誰と観たのか、もう思い出せないって。"
    narrate "誰に言うでもなく、三上は、そう呟いて、また文字の続きに目を落とした。"
    pause 0.6
}

# 待ち合わせの人波（第2話）
beat_hachiko_waiting() {
    narrate "待ち合わせの人で、像のまわりはいつも、ぎゅうぎゅうだった。"
    narrate "腕時計を見る人。連絡の手段もなく、ただ、遠くの人混みに、目をこらす人。"
    narrate "ひとり、またひとりと、誰かが誰かを見つけて、笑顔になって、人波の中へ消えていく。"
    narrate "待たれる側に回る日が、いつか、自分にもくるだろうか。リカは、ふと、そんなことを思った。"
    pause 0.5
}

# ひとつのヘッドホン（第2話）
beat_listening_booth() {
    narrate "駅へ向かう途中、レコード店の試聴コーナーで、二人は一つのヘッドホンを、片耳ずつ分けた。"
    narrate "コードが短いので、頭と頭が、自然と近づく。"
    narrate "流れてくるのは、聴いたことのない曲だった。リカは、リズムに合わせて、小さく足を揺らした。"
    kanchi_says "……知らない曲です。"
    rika_says "私も。でも、いい曲。"
    narrate "曲が終わるまで、どちらも、ヘッドホンを外さなかった。"
    pause 0.5
}

# 溶けるアイスキャンディー（第2話）
beat_melting_ice() {
    narrate "駅前の屋台で買ったアイスキャンディーは、思っていたよりも、ずっと早く溶けた。"
    narrate "リカの指に、甘いしずくが、つうと垂れる。"
    narrate "カンチは黙ってハンカチを差し出して、すぐに、視線を前に戻した。"
    rika_says "ありがとう。……洗って、返すね。"
    kanchi_says "いいですよ、そのまま。"
    narrate "そう言ったのに、リカは、次の日、きちんとアイロンのかかったそれを、返してきた。"
    pause 0.5
}

# 動かさなかった肩（第2話）
beat_taxi_shoulder() {
    narrate "タクシーの後部座席は、思ったよりも、狭かった。"
    narrate "カーブのたびに、リカの肩が、カンチの腕に、こつんと当たる。"
    narrate "いつのまにか、リカは目を閉じていた。眠ったのか、眠ったふりなのか、カンチにはわからない。"
    narrate "カンチは、次のカーブが来ても、肩を動かさなかった。"
    pause 0.6
}

# 閉じた海の家（第2話）
beat_closed_beach_hut() {
    narrate "砂浜の端に、海の家が、板戸を閉めて、静まり返っていた。"
    narrate "貼り紙の文字は、潮風でかすれている。「今年も、ありがとうございました」。"
    narrate "夏が終わったことを、街より先に、海辺のほうが知っていたのだと、リカは思った。"
    pause 0.5
}

# 始発の音（第2話）
beat_first_train_sound() {
    narrate "どこかの駅で、始発電車の走りだす音が、風に乗って、かすかに届いた。"
    narrate "リカは、その音を聞いて、夜が終わるのだと知った。"
    narrate "終わってほしくなかった。でも、終わってほしいとも、少しだけ思った。"
    pause 0.5
}

# 白い流木（第2話）
beat_driftwood() {
    narrate "波打ち際に、白く乾いた流木が、一本、打ち上げられていた。"
    narrate "リカは拾い上げて、朝の光にかざした。小さな枝が、鉤のように曲がっている。"
    rika_says "ほら、見て。ハートに、見えなくもない。"
    kanchi_says "……見えなくも、ないです。"
    narrate "リカは笑って、流木を砂の上に、そっと元通りに置いた。持って帰らないと、決めたように。"
    pause 0.5
}

# 郵便配達の自転車（第2話）
beat_satomi_postman() {
    narrate "遠い町の昼さがり。さとみは、郵便配達の自転車の音が、角を曲がってくるのを待っていた。"
    narrate "ベルの音が、家の前を通りすぎるたびに、胸が、小さく鳴る。"
    narrate "今日は、何も届かなかった。さとみは「そうよね」と、自分に向かって、うなずいた。"
    pause 0.6
}

# 言いそびれたお礼（第2話）
beat_unsaid_thanks() {
    narrate "帰りぎわ、カンチは「ありがとう」と、言いかけた。"
    narrate "海へ連れてきてくれたことも、笑わせてくれたことも。全部まとめて、その一言に、入れたかった。"
    narrate "けれど、口から出たのは「……寒くなってきましたね」だった。"
    rika_says "うん。寒いね。"
    narrate "リカは、その言葉の奥にあるものを、ちゃんと聞き取っていた。聞き取ったことを、言わなかった。"
    pause 0.6
}

# 指に巻いた電話のコード（第3話）
beat_phone_cord() {
    narrate "リカは、受話器のコードを、無意識に、人差し指に巻きつけていた。"
    narrate "ぐるぐると、きつく。指先が白くなっても、ほどけなかった。"
    narrate "会話が途切れるたびに、コードは、ほんの少しだけ、きしんだ。"
    pause 0.5
}

# 蛍光灯の唸り（第3話）
beat_fluorescent_hum() {
    narrate "台所の蛍光灯が、ぶうん、と低く唸っていた。"
    narrate "いつもは気にならない音が、今夜は、やけに大きい。"
    narrate "やかんの湯が沸く音と、蛍光灯の唸りが、重なって、一つの音になっていく。"
    narrate "カンチは、火を止めるのを、忘れていた。"
    pause 0.5
}

# 壁越しの笑い声（第3話）
beat_neighbor_tv() {
    narrate "壁の向こうの隣室から、テレビの笑い声が、薄く漏れてくる。"
    narrate "誰かが何かを言って、観客が、どっと笑う。そのたびに、リカの部屋の静けさが、際立った。"
    narrate "笑い声が途切れたあとの、ほんの短い間が、いちばん、さみしかった。"
    pause 0.5
}

# 麦茶だけの冷蔵庫（第3話）
beat_empty_fridge() {
    narrate "喉が渇いて、冷蔵庫を開けた。中身は、麦茶のボトルと、調味料が少しだけ。"
    narrate "お腹は、空いているはずなのに、何を食べたいのか、わからない。"
    narrate "リカは麦茶をコップに注いで、立ったまま、半分だけ飲んだ。"
    inner_voice "……明日は、ちゃんと、食べよう。" "$C_RIKA"
    pause 0.5
}

# 雨に濡れる洗濯物（第3話）
beat_laundry_rain() {
    narrate "ベランダには、朝から干したままの洗濯物が、雨に打たれていた。"
    narrate "取り込まなければ、と思った。けれど、立ち上がる気に、なれなかった。"
    narrate "シャツの袖から、雫が一滴ずつ、ゆっくりと落ちていく。"
    narrate "明日の朝になれば、全部、乾くのだろうか。リカは、ぼんやりと、そんなことを考えた。"
    pause 0.5
}

# ぬるくなる缶ビール（第3話）
beat_mikami_warm_beer() {
    narrate "同じ雨の夜。三上は、部屋で、缶ビールを一本、開けた。"
    narrate "一口飲んで、机に置く。それきり、手をつけなかった。"
    narrate "缶の表面に、水滴が、静かに増えていく。"
    mikami_says "……余計なことは、言わない。それでいい。"
    narrate "そう呟いて、三上は、缶が温くなるまで、窓の外の雨を見ていた。"
    pause 0.6
}

# 電話ボックスの雨宿り（第3話）
beat_stray_cat() {
    narrate "電話ボックスの庇の下で、一匹の猫が、雨宿りをしていた。"
    narrate "濡れた毛を、舌でゆっくり整えながら、時々、通りの先を見つめている。"
    narrate "誰かを待っているようにも、ただ雨が止むのを待っているようにも、見えた。"
    pause 0.5
}

# 遠ざかるサイレン（第3話）
beat_siren_far() {
    narrate "遠くで、救急車のサイレンが、雨の中を、ゆっくりと遠ざかっていった。"
    narrate "音が小さくなるにつれて、部屋の静けさが、ひと回り、大きくなる。"
    narrate "サイレンが消えたあとも、しばらく、耳の奥で、音が鳴っているような気がした。"
    pause 0.5
}

# 発信音だけの受話器（第3話）
beat_dial_tone() {
    narrate "カンチは、受話器を持ち上げて、そのまま、耳に当てた。"
    narrate "ツー、という発信音だけが、一定の高さで、続いている。"
    narrate "ダイヤルを回せば、誰かに繋がる。回さなければ、何も起こらない。"
    narrate "発信音が、やがて、ぷつりと切れて、不通の信号に変わるまで、カンチは動かなかった。"
    pause 0.6
}

# 鏡の前の笑顔（第3話）
beat_mirror_smile() {
    narrate "翌朝、洗面所の鏡の前で、リカは、口の端を、指で軽く持ち上げてみた。"
    narrate "少し引きつっている。もう一度。今度は、目も、一緒に細める。"
    rika_says "……よし。いつもの顔。"
    narrate "鏡の中の顔は、ちゃんと笑っていた。昨夜の跡は、顔のどこにも残っていなかった。"
    narrate "ただ、目の縁だけは、化粧水でも、隠れなかった。"
    pause 0.5
}

# 天気欄の「晴れ」（第3話）
beat_forecast_clear() {
    narrate "新聞の天気欄に、小さく「晴れ」の文字があった。"
    narrate "リカは、その二文字を、人差し指でそっとなぞった。"
    narrate "昨日の雨が嘘みたいに、今日の空は、きっと、青いのだろう。"
    inner_voice "傘は、いらないかな。……持っていこうかな。" "$C_RIKA"
    pause 0.5
}

# 使われなかったタオル（第3話）
beat_prepared_towel() {
    narrate "電話のあと、カンチはふと、押し入れから、乾いたタオルを一枚、出した。"
    narrate "もしも、リカが本当に、今から来たら。そんな「もしも」のために。"
    narrate "来るはずがないのに。それでもタオルを、玄関のそばに、そっと置いた。"
    narrate "そのタオルは、朝まで、使われなかった。"
    pause 0.6
}

# 駅の伝言板（第4話）
beat_message_board() {
    narrate "改札の脇の伝言板に、白いチョークの文字が、いくつも残っていた。"
    narrate "「先に行きます」「ごめん、遅れる」「元気でね」。見知らぬ人たちの、短い言葉。"
    narrate "リカは、消されずに残っている一行に、目をとめた。「また、あした」。"
    narrate "いい言葉だな、と思った。あしたがあるって、信じている言葉だ。"
    pause 0.5
}

# 切符の折れた角（第4話）
beat_ticket_corner() {
    narrate "カンチは、手の中の切符の角を、親指で、無意識に折り曲げていた。"
    narrate "折って、伸ばして、また折る。小さく、小さく。"
    narrate "出発までの時間を、そうやって少しずつ、削っているようだった。"
    pause 0.5
}

# ベンチの老夫婦（第4話）
beat_old_couple_candy() {
    narrate "ホームのベンチで、白髪の老夫婦が、並んで電車を待っていた。"
    narrate "おばあさんが、鞄から飴を取り出して、おじいさんの掌に、ひとつ、のせる。"
    narrate "二人は、何も話さない。ただ、同じ速さで、飴を舐めていた。"
    narrate "リカは、その背中を、しばらく、目で追っていた。"
    pause 0.5
}

# 結び直した髪（第4話）
beat_hair_retie() {
    narrate "リカは、ほどけかけた髪を、結び直した。ゴムを口にくわえて、両手で、きゅっと。"
    narrate "手が少し震えていたのを、髪を直しているせいにしたかった。"
    narrate "結び目が、いつもより、きつくなった。"
    pause 0.5
}

# トランクの荷札（第4話）
beat_trunk_nametag() {
    narrate "トランクの持ち手に、小さな荷札が、結びつけられていた。"
    narrate "カンチの字で、故郷の住所と、自分の名前。几帳面な、角ばった文字。"
    narrate "リカは、その住所を、読んだ。覚えようとはしなかった。覚えても、使わないと、わかっていた。"
    pause 0.6
}

# ホームの雑草（第4話）
beat_platform_weed() {
    narrate "ホームの端、コンクリートの割れ目から、小さな雑草が、一本だけ伸びていた。"
    narrate "誰に踏まれても、折れずに、まっすぐ空を向いている。"
    narrate "リカは、その草を見て、少しだけ、背筋を伸ばした。"
    pause 0.5
}

# 炊飯器のタイマー（第4話）
beat_rice_cooker_timer() {
    narrate "その日の夕方、さとみは、炊飯器の予約タイマーを、いつもより一時間、遅くセットした。"
    narrate "誰かの帰りを、確かめたわけではない。ただ、そうしたかっただけだ。"
    narrate "ピッ、という小さな電子音が、台所に、やさしく響いた。"
    pause 0.5
}

# 持ち替える持ち手（第4話）
beat_handle_switch() {
    narrate "カンチは、トランクの持ち手を、右手から左手へ、持ち替えた。"
    narrate "しばらくして、また、右手へ。何度も、何度も。"
    narrate "重いわけではなかった。ただ、どちらの手で持っても、しっくりこなかった。"
    pause 0.5
}

# 夕日の砂利（第4話）
beat_ballast_stones() {
    narrate "線路の脇の砂利が、夕日を受けて、一粒ずつ、金色に光っていた。"
    narrate "リカは、ホームの端から、それをじっと見つめた。"
    narrate "ここを、何千人もの人が、通りすぎていった。そのうちの何人が、振り返ったのだろう。"
    pause 0.5
}

# 重ならない影（第4話）
beat_long_shadows() {
    narrate "傾いた日差しが、二人の影を、ホームの上に、長く伸ばしていた。"
    narrate "影の先は、あと少しで、重なりそうだった。"
    narrate "リカは、影を踏まないように、半歩だけ、後ろへ下がった。"
    narrate "重ならなかった影が、ホームの端で、静かに揺れていた。"
    pause 0.6
}

# 手帳に挟んだメモ（第4話）
beat_memo_in_pocket() {
    narrate "ポケットの中の手帳の、あいだに挟んだものが、指先に触れた。"
    narrate "丸い顔と、くるくるの髪の毛を描いた、小さなメモ用紙。「今日もよろしく」。"
    narrate "カンチは、それを取り出さなかった。取り出したら、胸がいっぱいになってしまう気がしたからだ。"
    pause 0.6
}

# 駅員さんの一言（第4話）
beat_attendant_thanks() {
    narrate "改札を出るとき、駅員さんが、入場券を受け取りながら、言った。"
    narrate "「お気をつけて」。ただの、決まった言葉だった。"
    narrate "リカは立ち止まって、小さく、頭を下げた。「ありがとうございます」。"
    narrate "声が、ちゃんと出たことに、自分で少し、驚いた。"
    pause 0.5
}

# 脱いだ靴（最終話）
beat_shoes_off() {
    narrate "走るリカの靴の踵が、がくん、と傾いた。"
    narrate "リカは立ち止まりもせず、片方ずつ、靴を脱いで、手に持った。"
    narrate "ストッキングの足裏に、冷たいコンクリートの感触が、直接伝わってくる。"
    narrate "痛かった。でも、不思議と、足は、さっきより軽くなった。"
    pause 0.5
}

# 走る人を見る子ども（最終話）
beat_child_watches() {
    narrate "改札の脇で、母親の手を握った小さな男の子が、走るリカを、目で追っていた。"
    narrate "「あのお姉ちゃん、どうしてあんなに急いでるの？」"
    narrate "母親は、答えずに、男の子の手を、少しだけ強く握った。"
    narrate "大人になると、答えられないことが、増える。リカの背中が、人波の向こうに、消えていった。"
    pause 0.5
}

# 揺れるつり革（最終話）
beat_strap_sway() {
    narrate "電車の吊り革が、一斉に、同じ方向へ揺れた。"
    narrate "カンチは、つり革につかまらず、窓際の手すりを、ぎゅっと握っていた。"
    narrate "揺れるたびに、トランクが、足もとで、こつりと音をたてた。"
    narrate "ひとつ揺れるたびに、駅が遠くなる。それが、ひどくわかりやすかった。"
    pause 0.5
}

# 足の裏の点字ブロック（最終話）
beat_tactile_blocks() {
    narrate "ホームの端の黄色い点字ブロックを、リカは、足の裏で踏みしめた。"
    narrate "ぼこぼこと、足の裏に伝わる凹凸が、これは夢じゃない、と教えてくれる。"
    narrate "ここを踏んだとき、人は、立ち止まる。リカは、立ち止まらなかった。"
    pause 0.5
}

# 飛び立つ雀（最終話）
beat_sparrows_rise() {
    narrate "声が響いた瞬間、屋根の上の雀が、一斉に空へ飛び立った。"
    narrate "ばさばさ、という羽音が、夕空に、細かな影を散らす。"
    narrate "鳥たちは、迷いもせず、まっすぐに西へ飛んでいった。"
    pause 0.5
}

# 手帳の二つの名前（最終話）
beat_notebook_name() {
    narrate "カンチは、ふと、胸ポケットの手帳を開いた。"
    narrate "初めて会った日に、自分で書いた「赤名」「リカ」の文字が、そこにあった。"
    narrate "一画ずつ、確かめるように書いた、あの日の自分の、不器用な字。"
    narrate "指でなぞると、インクは、とうに乾いていた。それなのに、指先が、温かくなった。"
    pause 0.6
}

# 一番星（最終話）
beat_first_star() {
    narrate "リカが顔を上げると、空の端に、一番星が、ひとつだけ光っていた。"
    narrate "夕焼けは、とうに色を失って、街の灯りが、そのかわりに、増えていく。"
    narrate "星は、きっと、昨日も、そこにあった。気づかなかっただけで。"
    inner_voice "気づかなかっただけ、か。" "$C_RIKA"
    pause 0.5
}

# 最後尾の赤いランプ（最終話）
beat_tail_lamp() {
    narrate "電車の最後尾の赤いランプが、線路の先で、小さな点になっていく。"
    narrate "リカは、その点が見えなくなるまで、目を逸らさなかった。"
    narrate "消えたあとも、赤い残像が、まぶたの裏に、しばらく、残っていた。"
    pause 0.6
}

# 磨いた革靴（エピローグ）
beat_shoe_polish() {
    narrate "カンチは、玄関の灯りの下で、革靴を、丁寧に磨いていた。"
    narrate "布で、ゆっくりと円を描く。つま先に、小さな明かりが、映りこむ。"
    narrate "いつもなら、こんなに時間をかけない。カンチは、自分でも、それに気づいていた。"
    pause 0.5
}

# 玄関で直す襟（エピローグ）
beat_satomi_collar() {
    narrate "朝。玄関で、さとみが、カンチの襟を、さっと直した。"
    satomi_says "はい、これでいい。いってらっしゃい。"
    kanchi_says "……ありがとう。いってきます。"
    narrate "さとみは、扉が閉まるまで、手を振っていた。閉まってからも、しばらく、そこに立っていた。"
    pause 0.6
}

# 変わった車内アナウンス（エピローグ）
beat_new_announcement() {
    narrate "いつもの電車に乗ると、車内アナウンスの声が、変わっていた。"
    narrate "昔の、少し鼻にかかった男の人の声は、もう、どこにもない。"
    narrate "吊り革の広告も、中吊りの文字も、知らない言葉ばかり。"
    narrate "変わらないのは、窓の外を、流れていく街の灯りだけだった。"
    pause 0.5
}

# 訊かない乾杯（エピローグ）
beat_toast_glasses() {
    narrate "三上が、黙って、カンチのグラスに、ビールを注いだ。"
    mikami_says "乾杯、だな。何にかは、訊くなよ。"
    kanchi_says "……訊かない。"
    narrate "グラスが、こつん、と小さく鳴った。泡が、静かに立ちのぼっていく。"
    narrate "二人は、それ以上、何も言わなかった。それで、十分だった。"
    pause 0.6
}

# 会場のドアの前（エピローグ）
beat_hall_door_breath() {
    narrate "会場のドアの前で、カンチは、一度、立ち止まった。"
    narrate "ノブに手をかけて、深く息を吸う。ドアの向こうから、人々の笑い声が、聞こえる。"
    inner_voice "いなくても、いても、きっと、大丈夫だ。" "$C_KANCHI"
    narrate "そう言い聞かせて、カンチは、ゆっくりと、ドアを押した。"
    pause 0.5
}

# 旅行雑誌の海（エピローグ）
beat_travel_magazine() {
    narrate "帰り道、駅前の書店で、カンチは、旅行雑誌の棚の前に、足を止めた。"
    narrate "表紙に、海辺の町の写真があった。波の色が、あの夜と、少しだけ似ていた。"
    narrate "手に取って、値段を見て、そっと棚に戻した。買わなくても、もう、十分に、思い出せる。"
    pause 0.5
}

# 並んで蒔く朝顔（エピローグ）
beat_sow_seeds() {
    narrate "週末、さとみとカンチは、ベランダの鉢に、朝顔の種を、並んで蒔いた。"
    satomi_says "芽が出るまで、毎朝、水をやらなきゃね。"
    kanchi_says "毎朝って、大変だな。"
    satomi_says "そのくらいが、ちょうどいいの。"
    narrate "土の上に、小さな穴が、ひとつ、ふたつ。二人の指先が、同じ形に、土で汚れていた。"
    pause 0.6
}

# 祭りの提灯（エピローグ）
beat_festival_lanterns() {
    narrate "商店街の軒先に、祭りの提灯が、ずらりと吊るされていた。"
    narrate "夕闇の中で、赤い光が、ひとつずつ、ゆらゆらと灯っていく。"
    narrate "どこかで、子どもたちの笑い声。リカの記憶の中の、夏の夜と、同じ匂いがした。"
    pause 0.5
}

# 荷物の一番上のマグカップ（エピローグ）
beat_packing_mug() {
    narrate "引っ越しの荷造りをしていたリカは、食器棚の奥から、古いマグカップを見つけた。"
    narrate "新宿の部屋で、最初に段ボールから出した、あのカップだった。"
    narrate "新聞紙で包みかけて、ふと手を止める。そして、荷物の一番上に、そっと載せた。"
    narrate "一番上なら、すぐに、取り出せるから。"
    pause 0.6
}

# 残っていた公衆電話（エピローグ）
beat_phone_booth_pass() {
    narrate "喫茶店のあった通りの角に、緑の公衆電話が、まだ、一台だけ残っていた。"
    narrate "カンチは、通りすぎかけて、一歩だけ、立ち止まった。"
    narrate "財布の中の十円玉を、確かめる。でも、かける番号は、もう、頭のどこにも、なかった。"
    narrate "カンチは、笑って、歩き出した。"
    pause 0.5
}

# ベンチの忘れ傘（エピローグ）
beat_bench_umbrella() {
    narrate "帰りの駅のベンチに、誰かの忘れ物の傘が、一本、立てかけてあった。"
    narrate "骨が一本曲がっていて、持ち主は、きっと、新しいのを買ったのだろう。"
    narrate "カンチは、傘を見つめて、それから、そっと、自分の傘を持ち直した。"
    narrate "雨は、降っていない。それでも、傘は、手放さなかった。"
    pause 0.5
}

# 切手を選ぶ（エピローグ）
beat_choosing_stamp() {
    narrate "旅先の小さな郵便局の窓口で、リカは、切手の見本帳を、じっと眺めていた。"
    narrate "花の絵、船の絵、記念切手。どれも少しずつ、違う気がして、決められない。"
    narrate "結局リカが選んだのは、何の絵もない、いちばん普通の切手だった。"
    inner_voice "普通でいい。普通の言葉を、普通に、届けたい。" "$C_RIKA"
    pause 0.5
}

# 揃った歩幅（エピローグ）
beat_matching_steps() {
    narrate "夕方、カンチとさとみは、並んで、近所の川沿いを歩いた。"
    narrate "ふと気づくと、二人の歩幅が、ぴたりと揃っていた。"
    satomi_says "ねえ。私たち、歩くのが、同じ速さになったね。"
    kanchi_says "……そうだな。いつからだろう。"
    narrate "答えは、どちらも、知らなかった。ただ、足音が、同じ拍で、夕暮れの土手に、響いていた。"
    pause 0.6
}

# 新しい葉（エピローグ）
beat_new_leaf() {
    narrate "窓辺の小さな観葉植物に、新しい葉が、一枚、広がっていた。"
    narrate "昨日までは、くるりと巻いて、固く閉じていた葉だ。"
    narrate "朝の光が、その薄い緑を、透かしている。季節が、ひとつ、静かに進んだ。"
    pause 0.6
}

# 手帳の表紙（番外編9: リカの手帳）
r_cover() {
    narrate "リカの手帳は、手のひらに収まるほどの大きさだった。"
    narrate "表紙には、何も書かれていない。角が丸くなるほど、毎日、鞄の底で揺られてきたのだろう。"
    narrate "ゴムバンドを外すと、紙の匂いが、ふわりと立った。"
    narrate "これは、リカが、誰にも見せなかった手帳の話。"
    pause 0.6
}

# 最初のページ（番外編9）
r_first_page() {
    narrate "最初のページには、引っ越しのやることリストが、几帳面な字で並んでいた。"
    narrate "「郵便局」「区役所」「ガス」「傘」。一番下に、小さく「迷わない」と書いて、二重線で消してある。"
    narrate "消した理由は、リカにも、書けなかった。"
    pause 0.5
}

# 角砂糖のメモ（番外編9）
r_sugar_note() {
    narrate "買い物メモの欄に、リカは「卵」「牛乳」と書いた。その次に「角砂糖」と書いて、手が止まった。"
    narrate "自分は、コーヒーに、砂糖を入れない。誰のための買い物なのか、リカは、わかっていた。"
    narrate "線で消そうとして、結局、そのままにした。"
    pause 0.5
}

# 余白のうさぎ（番外編9）
r_margin_rabbit() {
    narrate "ページの余白には、耳の長いうさぎの落書きが、いくつも並んでいた。"
    narrate "会議が長引いた日。電話を待っていた夜。ペン先が、勝手に動いた跡だった。"
    narrate "どのうさぎも、少しだけ首を傾げて、遠くを見ている。"
    pause 0.5
}

# 天気の欄（番外編9）
r_weather_column() {
    narrate "リカは、毎日の天気を、ページの隅に、小さく書き留めていた。「はれ」「くもり」「雨」。"
    narrate "その横に、ときどき、ひとことだけ、書き添えてある。「声、聞けた」「今日は話せなかった」。"
    narrate "天気の話をしているふりをして、本当は、別のことを、記録していた。"
    pause 0.6
}

# 遠回りの地図（番外編9）
r_route_map() {
    narrate "ある日のページに、通勤路の簡単な地図が、ボールペンで描かれていた。"
    narrate "駅、会社、角の喫茶店。そして、遠回りの道に、点線が、ひとつ。"
    narrate "点線の先には、何も描かれていない。リカは、ただ、その道を、歩いてみたかっただけなのだ。"
    pause 0.5
}

# カレンダーにない日（番外編9）
r_quiet_dates() {
    narrate "カレンダーに載らない日が、ページの端に、いくつも書き留めてあった。"
    narrate "「はじめて、並んで歩いた日」「お弁当を、全部食べてくれた日」「雨のあと、笑った日」。"
    narrate "祝日でも、記念日でもない。リカだけが、覚えていればいい日々だった。"
    pause 0.6
}

# 卵焼きの分量（番外編9）
r_egg_recipe() {
    narrate "料理のメモも、一枚だけあった。「卵焼き」の下に、砂糖の分量が、何度も書き直されている。"
    narrate "「大さじ二」を消して「大さじ一」。また消して「大さじ一と半分」。"
    narrate "最後に「甘い方が、好きそうな顔だった」と、ひとこと添えてあった。"
    pause 0.5
}

# 言わなかったことの一覧（番外編9）
r_unsaid_list() {
    narrate "ページの真ん中に、「言わなかったこと」と題した、短いリストがあった。"
    narrate "三行のうち、二行は、ボールペンで、真っ黒に塗りつぶされている。"
    narrate "残った一行は、「待ってる」。これも、薄く、斜線が引かれていた。"
    narrate "リカは、最後まで、どの行も、声に出さなかった。"
    pause 0.7
}

# 貼りつけた入場券（番外編9）
r_glued_ticket() {
    narrate "ある見開きには、駅の入場券が、糊で貼りつけてあった。角が、少し折れている。"
    narrate "日付のスタンプは、あの夕方のものだ。"
    narrate "その下に、鉛筆で、一行。「ちゃんと、見送れた」。"
    narrate "誇らしいのか、悔しいのか、書いたリカ自身にも、わからなかった。"
    pause 0.6
}

# にじんだページ（番外編9）
r_blotted_page() {
    narrate "雨の夜のページは、インクが、ところどころ、にじんでいた。"
    narrate "水滴のあとなのか、それとも別の何かなのか、リカは、確かめなかった。"
    narrate "にじんだ文字を、読み返す必要は、なかった。何を書いたのか、ちゃんと、覚えていたから。"
    pause 0.6
}

# 栞になった葉（番外編9）
r_pressed_leaf() {
    narrate "秋のページに、薄く乾いた葉が、一枚、挟んであった。街路樹から、拾ったものだ。"
    narrate "押し花のように、きれいには、仕上がっていない。ところどころ、ひびが入っている。"
    narrate "それでも、リカは、その葉を、栞にした。完璧でないものほど、手放せない気がした。"
    pause 0.5
}

# 書き写した言葉（番外編9）
r_mikami_words() {
    narrate "手帳の隅に、他人の言葉を、書き写した跡があった。"
    narrate "「ちゃんと食べてるか」。三上が、給湯室で言った、あの一言だ。"
    narrate "その下に、リカの字で、「はい」とだけ、小さく返事が書いてある。"
    narrate "誰に聞かせるでもない返事を、リカは、ときどき、手帳に、書き残した。"
    pause 0.6
}

# 新しいペン（番外編9）
r_new_pen() {
    narrate "ページの途中から、インクの色が、青から黒に変わっていた。"
    narrate "リカが、新しいペンに、替えた日だった。"
    narrate "「気分を変えよう」と、その日のページの上に、小さく書いてある。"
    narrate "変えられるものは、変えよう。変えられないものは、そのまま、持っていこう。"
    pause 0.5
}

# 新しい街の地図（番外編9）
r_new_town_map() {
    narrate "新しい街の、小さな地図が、手帳の一ページに、写されていた。"
    narrate "駅の位置。郵便局。川の流れ。今度の地図は、ちゃんと、北が上を向いている。"
    narrate "リカは、思わず、ひとりで、くすっと笑った。「今度は、逆さまじゃない」。"
    pause 0.6
}

# よかったことリスト（番外編9）
r_good_things() {
    narrate "「よかったことリスト」と題した、新しいページが、始まっていた。"
    narrate "「朝のパンが、おいしかった」「空が、高かった」「知らない人が、笑ってくれた」。"
    narrate "ささやかな項目が、少しずつ、ページを埋めていく。"
    narrate "いちばん下に、まだ、空白が残っている。これから、増えていくための場所だった。"
    pause 0.6
}

# 減っていく書き込み（番外編9）
r_fewer_entries() {
    narrate "ページをめくるにつれて、書き込みは、少しずつ、減っていった。"
    narrate "日付と、天気と、ひとこと。ひとことが、ふたことになり、また、一行に戻る。"
    narrate "空白が増えるのは、忘れたからではない。書かなくても、平気になったからだ。"
    pause 0.6
}

# 絵葉書の下書き（番外編9）
r_postcard_drafts() {
    narrate "手帳の後ろのほうに、絵葉書の下書きが、何行も、並んでいた。"
    narrate "「元気ですか」「覚えていますか」「あの日は、ありがとう」。どれにも、斜線が引かれている。"
    narrate "いちばん最後の行だけが、残っていた。「ちゃんと食べてる？」。"
    narrate "リカは、その一行に、丸をつけた。"
    pause 0.7
}

# 最後の書き込み（番外編9）
r_last_entry() {
    narrate "最後の書き込みは、短かった。日付と、天気と、それだけ。"
    narrate "「晴れ。歩いた。」"
    narrate "その横に、いつもなら添えていた、ひとことが、今日は、なかった。"
    narrate "かわりに、小さなうさぎが、真っすぐ前を向いて、描いてあった。"
    pause 0.7
}

# 手帳を閉じる（番外編9）
r_close_notebook() {
    narrate "リカは、手帳を、ぱたん、と閉じた。"
    narrate "ゴムバンドを、ひとまわし。膝の上に置いて、窓の外の景色に、目を向ける。"
    narrate "手帳の残りのページは、まだ、真っ白だった。"
    inner_voice "これから、何を書こうかな。" "$C_RIKA"
    pause 1.0
}

# エスカレーターの立ち位置（第1話）
beat_escalator_side() {
    narrate "駅のエスカレーターで、リカは、立つ側を間違えた。後ろの人が、小さく息をついて、脇を抜けていった。"
    narrate "リカは「すみません」と、誰にともなく頭を下げた。顔が、少し熱かった。"
    narrate "ふと隣を見ると、見知らぬ青年が、同じ側に立っていた。彼も、立つ側を間違えたらしい。"
    inner_voice "あ、私だけじゃなかった。" "$C_RIKA"
    pause 0.5
}

# 半分のトースト（第1話）
beat_bread_halves() {
    narrate "運ばれてきたトーストを、リカは、ナイフでふたつに切った。少しだけ大きいほうを、カンチの皿へ滑らせる。"
    kanchi_says "いや、僕は……"
    narrate "言いかけたところで、カンチのお腹が、正直に鳴った。"
    rika_says "ほら。"
    narrate "リカは、それ以上、何も言わずに、自分の分をかじった。カンチも、小さく頭を下げて、手をのばした。"
    pause 0.5
}

# レシートの裏の地図（第1話）
beat_receipt_map() {
    narrate "店を出る前に、リカは、レシートの裏に、ボールペンで地図を描いた。駅、交差点、郵便局。三本の線と、小さな丸がひとつ。"
    rika_says "ここ。迷ったら、この丸を探して。"
    narrate "カンチは、折りたたんだレシートを、財布のいちばん奥にしまった。"
    narrate "使うかどうかは、わからない。ただ、捨てる気には、なれなかった。"
    pause 0.5
}

# ちぐはぐな袖（第1話）
beat_sleeve_rolled() {
    narrate "カンチのシャツの袖は、左と右で、長さがちぐはぐだった。急いで巻いたのだろう。"
    narrate "リカの指が、一瞬、そこへ伸びかけて、コーヒーカップの取っ手に、すり替わった。"
    narrate "言えば、すぐに直る。けれど、直すのは、もう少し先でもいい気がした。"
    pause 0.5
}

# ビルの隙間の東京タワー（第1話）
beat_tower_between_buildings() {
    narrate "駅へ向かう道で、ビルとビルの隙間から、東京タワーが、ちらりと見えた。夕焼けの端で、橙色に灯っていた。"
    narrate "二人は、同じ瞬間に、同じ方向を見上げた。そして、同じ瞬間に、目をそらした。"
    narrate "何も言わなかった。言わなくても、同じものを見たことだけは、お互いに、わかっていた。"
    pause 0.5
}

# 暗い部屋のスイッチ（第1話）
beat_dark_room_switch() {
    narrate "引っ越したばかりの部屋は、夜になると、がらんとして見えた。リカは、壁を手探りで、スイッチを探した。"
    narrate "かち、と音がして、蛍光灯が、二度またたいてから、ようやく点いた。"
    rika_says "……ただいま。"
    narrate "返事は、もちろん、なかった。リカは、自分の声がおかしくて、ひとりで小さく笑った。"
    pause 0.5
}

# 最後の青いペン（第2話）
beat_last_blue_pen() {
    narrate "文具棚の前で、リカとカンチの手が、同時に、最後の一本の青いペンに伸びた。"
    narrate "先に引っ込めたのは、カンチだった。「どうぞ」と、小さく言った。"
    rika_says "ううん、カンチが先。"
    narrate "ペンは、結局、二人の間で、しばらく棚に残ったままだった。"
    narrate "あとで、三上が、黙って、新しい箱を、棚に補充しておいた。"
    pause 0.5
}

# 玄関の雨宿り（第2話）
beat_entrance_rain_wait() {
    narrate "夕方、急な雨で、二人は、会社の玄関で足止めになった。ひとつの庇の下に、少し距離をあけて立つ。"
    narrate "リカは、傘を持っていた。けれど、鞄の底に押し込んだまま、取り出さなかった。"
    narrate "雨は、いつのまにか、細くなり、やがて止んだ。どちらも、それを口にしなかった。"
    pause 0.5
}

# 間違えた缶コーヒー（第2話）
beat_wrong_coffee() {
    narrate "残業の夜、リカは、自販機で缶コーヒーを二本買った。砂糖の入っていない、黒いほうを、間違えて。"
    narrate "カンチは、渡された缶を、不思議そうに見て、何も言わずにプルタブを引いた。"
    narrate "ひとくち飲んで、わずかに顔をしかめたのを、リカは見逃さなかった。"
    rika_says "……ごめん。次は、ちゃんと、甘いやつにする。"
    kanchi_says "いえ。これも、たまには、いいです。"
    pause 0.5
}

# エレベーターの鏡（第2話）
beat_elevator_mirror() {
    narrate "エレベーターの奥の壁は、鏡になっていた。二人は、同じ方向を向いて、並んで立った。"
    narrate "目を合わせるのが、なんとなく気恥ずかしくて、互いに、鏡の中の相手を見ていた。"
    narrate "ふと、鏡の中で、目が合った。ふたりは、同時に、階数表示へ視線を逃がした。"
    pause 0.5
}

# 一日遅れの贈り物（第2話）
beat_late_birthday() {
    narrate "リカの誕生日は、誰にも気づかれずに、前の日に過ぎていた。本人も、言わなかった。"
    narrate "翌朝、リカの机に、小さな缶に入った紅茶が、一つだけ置いてあった。メモも、名前もない。"
    narrate "缶の底に、かすかな消しゴムの跡が見えた。書きかけて、消した、あとだった。"
    rika_says "……ばか。"
    narrate "言葉とは裏腹に、リカは、缶を両手で包むように、しばらく持っていた。"
    pause 0.6
}

# 非常階段の鼻歌（第2話）
beat_stairwell_echo() {
    narrate "非常階段の踊り場で、リカが、小さく鼻歌をうたっていた。誰もいないと思ったのだろう。"
    narrate "ひとつ上の階段で、カンチは、足を止めた。降りれば、歌は、止まってしまう。"
    narrate "彼は、書類を抱えたまま、最後の一節が終わるまで、壁にもたれて待った。"
    pause 0.5
}

# 満員電車の隅（第2話）
beat_crowded_train_corner() {
    narrate "朝の満員電車で、二人は、ドアのそばの隅に、押し込まれていた。"
    narrate "カンチは、片腕を壁について、リカの前に、ほんの少しだけ、空間をつくった。"
    narrate "車内広告を、二人とも、必要以上に熱心に読んでいた。駅に着くまで、一度も、目は合わなかった。"
    pause 0.5
}

# 同じ背表紙（第2話）
beat_used_book_same() {
    narrate "古本屋の棚で、二人は、同じ背表紙に、同時に手を伸ばした。くたびれた、文庫本だった。"
    narrate "どちらも、ゆずろうとして、結局、レジの前で、ふたりで笑った。"
    rika_says "じゃあ、半分ずつ。私が前半、カンチが後半ね。"
    kanchi_says "それ、途中で話が飛びますよ。"
    narrate "リカは、にやりとして、レジに本を差し出した。代金は、割り勘だった。"
    pause 0.5
}

# 赤くなった首筋（第2話）
beat_sunburn_neck() {
    narrate "朝の光の中で、リカは、カンチの首筋が、うっすら赤くなっているのに気づいた。昨日の海で、焼けたのだ。"
    narrate "「痛くない？」と聞きかけて、やめた。心配している顔を、見せるのが、なんだか惜しかった。"
    narrate "かわりに、リカは、自分のハンカチを、冷たい水で濡らして、カンチの鞄の上に、静かに置いた。"
    pause 0.5
}

# 海沿いの公衆電話（第2話）
beat_seaside_phone_booth() {
    narrate "海沿いの道の端に、緑色の公衆電話が、ぽつんと立っていた。波の音の中で、そこだけ、時間が止まっているようだった。"
    narrate "カンチは、足を止めて、その電話を、しばらく見つめた。ポケットの小銭が、かすかに鳴った。"
    inner_voice "今、かけたら、何を話せばいいんだろう。" "$C_KANCHI"
    narrate "彼は、小銭を握ったまま、また歩き出した。電話は、波音のなかに、残された。"
    pause 0.6
}

# 天井のしみ（第3話）
beat_ceiling_stain() {
    narrate "布団に横になると、天井に、薄いしみが見えた。何かの地図のような形だった。"
    narrate "リカは、そのしみを、指でなぞるように、目で追った。川に見える。島に見える。知らない国にも見えた。"
    narrate "眠れない夜は、天井が、ずいぶん近くなる。"
    pause 0.5
}

# 抜いた電話線（第3話）
beat_unplugged_phone() {
    narrate "カンチは、電話線を、壁のジャックから、そっと引き抜いた。鳴らない電話が、急に、ただの置物になった。"
    narrate "部屋が、しんと静かになった。雨の音だけが、さっきより、大きく聞こえる。"
    narrate "数分後、カンチは、無言のまま、線を差し込み直した。何も、変わらなかった。ただ、少しだけ、ほっとした。"
    pause 0.5
}

# 新聞紙を詰めた靴（第3話）
beat_wet_shoes_newspaper() {
    narrate "玄関の隅で、リカの靴が、新聞紙を詰められて、乾かされていた。ずぶ濡れになった片方が、まだ、重たそうだった。"
    narrate "リカは、しゃがんで、新聞紙を一度、入れ替えた。インクが、薄く、爪の先に移った。"
    narrate "明日も雨なら、この靴は、まだ、履けない。それでも、リカは、靴を捨てなかった。"
    pause 0.5
}

# 停電の蝋燭（第3話）
beat_power_cut_candle() {
    narrate "午前三時、街の灯りが、いっせいに消えた。停電だった。窓の外は、墨を流したように、暗かった。"
    narrate "リカは、引っ越しの荷物の底から、非常用の蝋燭を見つけて、マッチを擦った。小さな炎が、壁に影を揺らした。"
    narrate "炎のそばで、リカは、膝を抱えた。ぬくもりより、明るさが、ありがたかった。"
    pause 0.6
}

# 夜のコンビニ（第3話）
beat_convenience_light() {
    narrate "眠れなくなって、リカは、上着を羽織って、夜道へ出た。角のコンビニだけが、白く、明るかった。"
    narrate "雑誌の棚の前で、何も買わずに、ページをめくる。レジの店員は、あくびを噛み殺していた。"
    narrate "店を出るとき、リカは、小さな声で「ありがとうございました」と言った。店員は、少し驚いて、会釈を返した。"
    pause 0.5
}

# 冷たい側の枕（第3話）
beat_cooling_pillow() {
    narrate "寝返りを打つたび、枕が、じんわり温まっていく。カンチは、何度も、冷たい側を探して、裏返した。"
    narrate "裏返した枕は、一瞬だけ、ひんやりする。それも、すぐに、同じ温度になる。"
    narrate "目を閉じると、受話器の向こうの、小さな息の音が、また聞こえた。"
    pause 0.5
}

# 鍵をかけない窓（第3話）
beat_mikami_closes_window() {
    narrate "三上は、窓を閉めようとして、手を止めた。隣の部屋の、小さな笑い声が、雨の隙間から聞こえた。"
    narrate "笑い声は、すぐに止んだ。続きの静けさが、かえって、長く感じられた。"
    narrate "三上は、窓を、ゆっくりと閉めた。鍵は、かけなかった。夜風が、少し入るくらいが、ちょうどよかった。"
    pause 0.5
}

# 柱時計のねじ（第3話）
beat_satomi_winds_clock() {
    narrate "さとみは、寝る前に、柱時計のねじを、いつものように巻いた。きり、きり、と、小さな音がする。"
    narrate "巻き終わると、時計は、また、同じ調子で、時を刻みはじめる。昨日と、変わらない音だった。"
    narrate "ただ、今夜は、その音が、少しだけ、遠くまで響いている気がした。"
    pause 0.5
}

# 閉まらないファスナー（第4話）
beat_zipper_shirt() {
    narrate "出発の朝、カンチのトランクは、どうしても、ファスナーが閉まらなかった。シャツの袖が、噛んでいた。"
    narrate "彼は、一度、全部を出して、シャツを畳み直した。折り目を、ていねいに揃えて、詰め直す。"
    narrate "今度は、すっと閉まった。それが、かえって、少し、さみしかった。"
    pause 0.5
}

# 駅前の花屋（第4話）
beat_station_florist() {
    narrate "駅前の花屋の前で、リカは、足を止めた。バケツの中の、白い花が、朝露をまとっていた。"
    narrate "買おうか、と、財布に手がのびる。そして、手が、止まる。花は、重すぎる気がした。"
    narrate "リカは、花の香りだけを、胸いっぱいに吸い込んで、また歩き出した。"
    pause 0.5
}

# 時刻表をなぞる指（第4話）
beat_timetable_finger() {
    narrate "時刻表の前で、カンチは、人差し指で、数字の列をなぞっていた。上から、下へ。そして、ある時刻で、止まる。"
    narrate "その数字は、ほかの数字と、何も変わらない。けれど、その時刻に、この街を、離れる。"
    narrate "指を離すと、紙の上に、うっすら、指の跡が残った。"
    pause 0.5
}

# 二膳の割りばし（第4話）
beat_two_chopsticks() {
    narrate "駅の売店で、カンチは、駅弁をひとつ、買った。売り子の女性が、割りばしを、二膳、袋に入れてくれた。"
    narrate "「あの、ひとつで」と言いかけて、カンチは、言葉を飲み込んだ。ありがとうございます、と、頭だけ下げた。"
    narrate "袋の中の、もう一膳の割りばしが、かさり、と鳴った。"
    pause 0.5
}

# 袖口の手前で止まる指（第4話）
beat_sleeve_hand_stops() {
    narrate "ホームの白線の手前で、リカの手が、カンチの袖口へ、ふっと上がった。"
    narrate "指先は、布に触れる、ほんの少し手前で、止まった。風が、二人のあいだを、通り抜けていった。"
    narrate "リカは、その手を、何もなかったように、自分の鞄の肩紐へ戻した。"
    pause 0.5
}

# 入場券の半券（第4話）
beat_platform_ticket_stub() {
    narrate "リカは、入場券を一枚だけ買って、改札を通ってきた。薄いボール紙の切符だった。"
    narrate "ぱちん、と、鋏が入る。半券が、リカの手に残った。"
    narrate "リカは、半券を、手帳に挟んだ。いつか、見返す日が、来るかもしれない。来ない日のほうが、多いかもしれない。"
    pause 0.5
}

# くもった車窓（第4話）
beat_window_breath() {
    narrate "動き出した車窓に、カンチの息が、白くくもった。ガラスが、冷たかった。"
    narrate "指で、何か書こうとして、やめた。くもりは、すぐに、薄くなって、消えていく。"
    narrate "消えたあとの窓に、遠ざかるホームが、小さく映っていた。"
    pause 0.5
}

# 流れに逆らう歩み（第4話）
beat_gate_flow_against() {
    narrate "電車が出たあと、人の流れは、改札へ向かって、一斉に動きはじめた。"
    narrate "リカは、その流れとは、逆の方向に、ゆっくり歩いた。ホームの端、さっきまで二人が立っていた、白線のほうへ。"
    narrate "人の肩に、何度か、ぶつかった。そのたびに、小さく、頭を下げた。"
    pause 0.5
}

# 滑り落ちた鞄（最終話）
beat_bag_slips() {
    narrate "走るリカの肩から、鞄が、ずるりと滑り落ちた。中身が、ひとつ、コンクリートの上に転がった。"
    narrate "拾う時間は、なかった。リカは、振り返らずに、そのまま走り続けた。"
    narrate "あとで、誰かが、それを拾い上げたかどうか。今は、どうでもよかった。"
    pause 0.5
}

# 脇腹の痛み（最終話）
beat_side_stitch() {
    narrate "脇腹が、きりきりと痛んだ。喉の奥で、冷たい空気が、ひりひりと鳴った。"
    narrate "それでも、リカは、足を止めなかった。止まったら、声が、届かなくなる気がした。"
    inner_voice "あと、少し。あと、少しだけ。" "$C_RIKA"
    pause 0.5
}

# 押し戻される声（最終話）
beat_wind_carries_back() {
    narrate "風は、向かい風だった。リカの声は、遠くへ行く前に、押し戻されて、足元に落ちた。"
    narrate "それでも、リカは、もう一度、息を吸い込んだ。風が、止まる瞬間が、あるかもしれない。"
    narrate "止まらなくても、構わなかった。声に出すことそのものが、大事だった。"
    pause 0.5
}

# 車掌の鋏（最終話）
beat_conductor_ticket() {
    narrate "車掌が、通路をまわってきた。「切符を、拝見します」。声は、穏やかで、規則的だった。"
    narrate "カンチは、ポケットを探って、切符を差し出した。指先が、少し震えていた。"
    narrate "ぱちん、と、鋏が鳴る。その音で、カンチは、ようやく、自分が電車の中にいることを、思い出した。"
    pause 0.5
}

# 重なりかけた時計の針（最終話）
beat_station_clock_last() {
    narrate "リカは、立ち止まって、駅の時計を見上げた。長針と短針が、ほとんど、重なりかけていた。"
    narrate "ほんの少しずれていて、あと少ししたら、重なる。その少しの差が、妙に、いとしかった。"
    narrate "時計は、リカの事情には、構わずに、まっすぐ、針を進めていった。"
    pause 0.5
}

# ベンチの膝（最終話）
beat_bench_trembling() {
    narrate "リカは、ホームのベンチに、腰を下ろした。膝が、まだ、小さく震えていた。"
    narrate "両手で、膝をおさえる。震えは、少しずつ、おさまった。呼吸も、静かになっていく。"
    narrate "隣に座る人は、いない。けれど、不思議と、独りという感じは、しなかった。"
    pause 0.6
}

# 冷蔵庫の案内状（エピローグ）
beat_invitation_card() {
    narrate "同窓の集まりの案内状は、冷蔵庫に、マグネットで留めてあった。何度も折っては、開いた跡が、残っていた。"
    narrate "日付の下に、手書きで「ご都合がつけば」とある。幹事の、角ばった字だった。"
    narrate "行くとも、行かないとも、決めていない。ただ、その紙を、捨てられずにいた。"
    pause 0.5
}

# 廊下の鏡（エピローグ）
beat_hall_corridor_mirror() {
    narrate "会場へ続く廊下に、細長い鏡があった。カンチは、前を通りかかって、足を止めた。"
    narrate "ネクタイを直して、髪を撫でつける。映った顔は、あの夏より、少しだけ、疲れていて、少しだけ、穏やかだった。"
    narrate "鏡の中の自分に、ひとつ、小さくうなずいて、彼は、会場の扉へ向かった。"
    pause 0.5
}

# 他人行儀な挨拶（エピローグ）
beat_formal_greeting() {
    narrate "「ご無沙汰しています」と、カンチは、丁寧に頭を下げた。リカも、「こちらこそ」と、背筋を伸ばして返す。"
    narrate "ふたりとも、笑わずに、数秒、そのまま立っていた。"
    narrate "先に吹き出したのは、リカだった。つられて、カンチも、肩を揺らした。あの頃の笑い方だった。"
    pause 0.5
}

# 窓際の二席（エピローグ）
beat_window_seats_two() {
    narrate "宴席の端の、窓際に、並んで空いている二席があった。気づくと、二人は、そこに腰を下ろしていた。"
    narrate "窓の外には、夜の街の灯りが、ゆっくりにじんでいる。話すことは、いくらでもあるはずだった。"
    narrate "けれど、ふたりは、しばらく、黙って外を見ていた。その沈黙は、少しも、気まずくなかった。"
    pause 0.6
}

# 流れてきた古い曲（エピローグ）
beat_old_song_speaker() {
    narrate "会場のスピーカーから、古い曲が、小さく流れだした。あの頃、どこかの店で、よく耳にした曲だった。"
    narrate "誰かが、「懐かしいな」と呟いた。リカとカンチは、同時に、口元で、そっと拍子をとった。"
    narrate "二人は、そのことに、気づいていなかった。三上だけが、少し離れた席から、黙って、それを見ていた。"
    pause 0.5
}

# ナプキンのうさぎ（エピローグ）
beat_napkin_rabbit_again() {
    narrate "リカは、テーブルの紙ナプキンに、ボールペンで、さらさらと、うさぎを描いた。耳が、長い。首が、少し傾いている。"
    narrate "カンチは、その絵を見て、息をのんだ。あの喫茶店の、あの日と、同じうさぎだった。"
    kanchi_says "……まだ、描いてるんですね。"
    rika_says "うん。癖になっちゃった。"
    pause 0.5
}

# 宴のあとの帰り道（エピローグ）
beat_walk_after_party() {
    narrate "宴が終わって、二人は、同じ方向へ、歩きはじめた。並んで歩くでもなく、離れて歩くでもない、中途半端な距離で。"
    narrate "街路樹の影が、街灯の下で、ゆっくり、長くなったり、短くなったりした。"
    narrate "駅の手前の交差点で、信号が、赤に変わった。ふたりは、同時に足を止めた。"
    pause 0.5
}

# チョークの石蹴り（エピローグ）
beat_chalk_hopscotch() {
    narrate "路地の入口に、白いチョークで、石蹴りの線が、描いてあった。子どもたちが、昼間に、遊んだのだろう。"
    narrate "リカは、足元の線を見て、ふと、昔、横断歩道の白線だけを踏んで渡った日を、思い出した。"
    narrate "誰もいない路地で、リカは、片足で、ひとつ、ふたつ、ぴょんと跳んだ。それから、周りを見て、少しだけ、照れた。"
    pause 0.5
}

# 初雪の葉書（エピローグ）
beat_first_snow_postcard() {
    narrate "その年の、初雪の日。郵便受けに、一枚の葉書が、湿った雪を、少しまとって届いていた。"
    narrate "表の絵は、白い海だった。波の上に、雪が、静かに降っているような、淡い色。"
    narrate "宛名の字を見て、カンチは、ゆっくりと、息を吐いた。あの頃より、少しだけ、丸くなったような気がした。"
    pause 0.6
}

# ふたつの湯呑み（エピローグ）
beat_satomi_two_cups() {
    narrate "さとみは、朝のお茶を、湯呑みに注いだ。気づくと、棚から、二つ、取り出していた。"
    narrate "いつもの習慣だった。もう、ずっと、ふたり分の朝だった。"
    narrate "ひとつの湯呑みを、カンチの前に置く。「熱いから、気をつけてね」。それだけ言って、さとみは、窓の外を眺めた。"
    pause 0.5
}

# 出欠表の丸（エピローグ）
beat_mikami_checks_list() {
    narrate "会がはねたあと、三上は、出欠表の最後に、鉛筆で、小さく丸をつけた。三つの名前の横に。"
    narrate "三つ目の丸を描いたとき、鉛筆の芯が、ぽきりと折れた。三上は、短くなった芯を、しばらく、眺めた。"
    narrate "それから、表を、封筒へ入れて、糊で、静かに閉じた。"
    pause 0.5
}

# 終電の窓（エピローグ）
beat_last_train_window() {
    narrate "最後の電車は、がらんとしていた。カンチは、窓ぎわに座って、流れていく街の灯りを、ぼんやりと追った。"
    narrate "ガラスに映った自分の顔の向こうで、見覚えのある看板が、ちらりと通り過ぎた。"
    narrate "もう、あの頃には、戻らない。けれど、あの頃が、確かにあったことは、変わらない。"
    narrate "電車は、静かに、次の駅へ、滑りこんでいった。"
    pause 0.6
}

# 日記帳の表紙（番外編10）
d_cover() {
    narrate "カンチの日記帳は、文具店で買った、ごく普通の、大学ノートだった。表紙の隅に、小さく「1991」と書いてある。"
    narrate "上京した日の夜、床に座って、最初の一行を書いた。ペンの先が、少し、震えていた。"
    narrate "これは、カンチが、誰にも見せなかった日記の話。書かれたことと、書かれなかったことの、話。"
    pause 0.6
}

# 最初の日付（番外編10）
d_first_entry() {
    narrate "最初の日付の欄には、「八月」とだけ、書いてあった。日にちを書くのを、忘れていたのだ。"
    narrate "本文は、三行。「引っ越し。荷ほどき。駅から遠い」。それだけだった。"
    narrate "疲れていたのだろう。けれど、最後の行の余白に、小さな点が、いくつも並んでいた。ペンを、止めた跡だった。"
    pause 0.5
}

# 天気の一行（番外編10）
d_weather_note() {
    narrate "カンチは、日記の最初に、必ず、天気を書いた。「晴れ」「曇り」「晴れのち雨」。判で押したように。"
    narrate "天気だけは、嘘をつかなくていい。そう思っているのかもしれない。"
    narrate "ある日の欄だけ、「晴れ」の字が、いつもより、少し大きく書いてあった。理由は、どこにも、書かれていない。"
    pause 0.5
}

# 消した呼び名（番外編10）
d_nickname_page() {
    narrate "ある日のページに、「呼び名」という言葉が、一度だけ出てきた。すぐに、二重線で消してある。"
    narrate "その線の下から、薄く、四文字が透けていた。「カ」「ン」「チ」、そして、小さな「…」。"
    narrate "どう感じたのか。本人も、うまく言葉にできなかったのだろう。ページの残りは、白いままだった。"
    pause 0.5
}

# 初めての給料（番外編10）
d_first_pay() {
    narrate "初めての給料日のページは、いつもより、几帳面な字だった。「給料。封筒を開けた。ありがとう」。"
    narrate "家賃と、仕送りと、食費。内訳を、細かい字で、きっちり並べている。"
    narrate "いちばん下に、「雑費」という欄があった。小さな金額が、書かれていた。それは、紅茶の缶の値段だった。"
    pause 0.5
}

# 同じ定食（番外編10）
d_same_lunch() {
    narrate "「昼：A定食」。日記の中の、この一行が、十日以上、続いている。判で押したような、同じ献立だった。"
    narrate "ある日だけ、「昼：A定食（向かいの席にリカ）」と、括弧つきで、書き足してあった。"
    narrate "その括弧は、次の日には、もうなかった。書いたあとで、消しゴムで、そっとこすった跡が、残っていた。"
    pause 0.5
}

# 残業の夜のページ（番外編10）
d_overtime_page() {
    narrate "残業の夜のページは、字が、右上がりに、傾いていた。眠気と戦いながら、書いたのだろう。"
    narrate "「疲れた。でも、悪くない」。その一行の下に、缶コーヒーの輪じみが、うっすらついていた。"
    narrate "甘かったのか、苦かったのか。そんなことは、日記には、書かれていない。"
    pause 0.5
}

# 手紙の下書き（番外編10）
d_letter_draft() {
    narrate "ページの途中に、手紙の下書きが、挟まっていた。「さとみへ」で始まって、三行で、止まっている。"
    narrate "「元気にしています。仕事にも、少しずつ慣れて」。続きは、何度も、書いては、消されていた。"
    narrate "消し跡の下に、かろうじて、「こちらは、」という三文字だけが、読み取れた。"
    pause 0.6
}

# 砂の挟まったページ（番外編10）
d_sea_page() {
    narrate "海へ行った日のページには、ざらり、と、砂の粒が、ひとつ、挟まっていた。"
    narrate "日記の字は、短い。「夜の海。波の音。靴が濡れた」。三つの文だけ。"
    narrate "けれど、砂の粒は、そのページを、もう一度、開いたとき、ころりと転がり落ちた。まるで、まだ、波を覚えているように。"
    pause 0.5
}

# 塗りつぶした一行（番外編10）
d_crossed_out_line() {
    narrate "ある夜のページの、真ん中に、一行だけ、黒く塗りつぶされた箇所があった。"
    narrate "ペンの跡は、深かった。何度も、何度も、同じところを、なぞったのだろう。"
    narrate "光に透かしても、何が書かれていたのかは、わからない。ただ、塗りつぶした人の、手の力だけが、紙に、残っていた。"
    pause 0.6
}

# 雨の夜の空白（番外編10）
d_empty_rain_page() {
    narrate "雨の夜のページは、日付と、天気の欄だけが、埋まっていた。「雨」。その下は、空白だった。"
    narrate "空白の真ん中に、ペンの先で、ぽつりと、点が打たれている。インクが、にじんで、小さな丸になっていた。"
    narrate "書きたいことが、ありすぎて。あるいは、何も、書けなくて。どちらでも、同じ空白になる。"
    pause 0.6
}

# 三上の一言（番外編10）
d_mikami_remark() {
    narrate "ページの端に、鉛筆で、小さな書き込みがあった。「三上さんに言われた。『焦るな』」。"
    narrate "それだけ。何について、焦っていたのかは、書かれていない。"
    narrate "けれど、その下に、同じ鉛筆で、もう一行。「焦ってない、つもり」と、足されていた。"
    pause 0.5
}

# 書き写した時刻表（番外編10）
d_timetable_page() {
    narrate "ある日のページには、時刻表の数字が、びっしりと、書き写されていた。上り、下り、乗り換え。"
    narrate "その中の、ひとつの時刻に、赤いペンで、丸がつけてある。それが、何の時刻なのか。説明は、ない。"
    narrate "丸は、何度もなぞられて、少し、いびつな形になっていた。"
    pause 0.5
}

# インクの染み（番外編10）
d_station_ink_blot() {
    narrate "駅の日のページには、インクの染みが、ひとつ、大きく広がっていた。ペンを、持ったまま、止まっていた跡。"
    narrate "染みの横に、かろうじて、「ホーム」の三文字だけが、読める。そのあとは、続かなかった。"
    narrate "染みは、乾いて、茶色に変わっていた。涙の跡と、見分けがつかなかった。"
    pause 0.6
}

# 揺れる字（番外編10）
d_train_scrawl() {
    narrate "揺れる電車の中で書いたページは、字が、ひどく乱れていた。「窓。景色。トンネル」。単語だけが、散らばっている。"
    narrate "線が、ところどころ、ぶれていた。電車の揺れのせいだけでは、ないのかもしれない。"
    narrate "ページの最後に、小さく、読めない字が、ひとつ。何度、見返しても、何と書いたのか、わからなかった。"
    pause 0.6
}

# 故郷の朝（番外編10）
d_hometown_morning() {
    narrate "故郷に帰った朝のページは、不思議なほど、落ち着いた字だった。「晴れ。土の匂い。戸のきしむ音」。"
    narrate "見慣れた景色の描写が、短く、淡々と続く。感情を表す言葉は、ひとつも、出てこない。"
    narrate "ただ、最後の行だけ。「ただいま、と、言えた」。その一行だけ、鉛筆の跡が、濃かった。"
    pause 0.6
}

# さとみと歩いた道（番外編10）
d_walk_with_satomi() {
    narrate "さとみと歩いた道のことが、三行だけ、書かれていた。「川沿い。風。さとみは、前を見て歩く」。"
    narrate "どこにも、「楽しかった」とも、「つらかった」とも、書いていない。ただ、見たものだけが、並んでいる。"
    narrate "日記は、気持ちを書く場所だと、人は言う。けれど、見たものを書くことが、気持ちを書くことになる日も、ある。"
    pause 0.6
}

# 破り取ったページ（番外編10）
d_torn_pages() {
    narrate "日記の真ん中あたりに、ページを破り取った跡が、三枚ぶん、残っていた。綴じ目に、細い紙片が、ぎざぎざと、のぞいている。"
    narrate "何を書いて、何を破ったのか。破られたページは、どこにも、見当たらない。"
    narrate "ただ、破った日の翌日のページに、一行だけ。「軽くなった気がする」と、あった。"
    pause 0.6
}

# 新しい年の一行（番外編10）
d_new_year_line() {
    narrate "新しい年の、最初のページ。見出しの下に、一行だけ、書いてあった。「今年は、迷わない」。"
    narrate "どこかで見たことのある言葉だった。誰かの手の甲に、青いペンで、書かれていた言葉と、同じだった。"
    narrate "カンチは、その一行を、少し笑って、鉛筆で、小さく丸く囲んだ。"
    pause 0.6
}

# 最後のページ（番外編10）
d_last_page_kanchi() {
    narrate "日記の最後のページは、まだ、半分ほど、白かった。ページの端に、鉛筆で、短く、書いてある。"
    narrate "「また、書く」。それだけ。日付も、天気も、ない。"
    narrate "ノートを閉じる前、カンチは、ペンのキャップを、ぱちりと、はめた。それから、ゆっくりと、表紙を閉じた。"
    narrate "表紙の小さな「1991」が、机の灯りに、静かに光っていた。"
    pause 0.8
}

# 新宿の夜明け前（番外編11）
c_dawn_shinjuku() {
    narrate "夜が、ほんの少し、薄まりはじめた頃。新宿の高いビルの縁が、群青から、灰色に変わっていく。"
    narrate "まだ、街は、眠っていた。清掃車が、遠くの交差点を、ゆっくり曲がっていく。"
    narrate "最初の電車が、まだ見えない線路の向こうで、目を覚まそうとしていた。"
    pause 0.6
}

# シャッターの波（番外編11）
c_shutters_rise() {
    narrate "商店街の端から、順番に、シャッターが、がらがらと、上がっていく。音は、波のように、通りの奥へ、伝わっていった。"
    narrate "パン屋の窓が、最初に明るくなった。焼きたての匂いが、冷たい空気に、ゆっくり溶けていく。"
    narrate "ガラスには、まだ、夜の名残が、うすく、残っていた。"
    pause 0.5
}

# 朝の人の波（番外編11）
c_commuter_tide() {
    narrate "七時を過ぎると、駅の階段は、人の波で、満ちていった。同じ色の鞄、同じ速さの歩幅。"
    narrate "それでも、よく見れば、誰ひとり、同じ顔をしていない。眠そうな人。急ぐ人。何かを、思い出している人。"
    narrate "波は、改札で、いくつにも、分かれていった。"
    pause 0.5
}

# 広場の鳩（番外編11）
c_plaza_pigeons() {
    narrate "広場の噴水の縁に、鳩が、何羽か、並んでいた。風が吹くと、いっせいに、同じ方向へ、羽を向ける。"
    narrate "パンくずを撒く人は、いない。鳩たちは、それでも、そこに、立っていた。"
    narrate "朝の光が、羽の縁を、少しだけ、金色に染めていた。"
    pause 0.5
}

# 正午のオフィス街（番外編11）
c_office_noon() {
    narrate "正午のオフィス街は、ふいに、静かになる。ビルの扉が開き、人が、昼を求めて、散っていく。"
    narrate "定食屋の暖簾が、風に揺れる。食券の機械の音と、箸の音。湯気が、ガラスに、白く貼りついた。"
    narrate "昼の街には、昼の街だけの、小さな幸せが、いくつも、転がっている。"
    pause 0.5
}

# 午後の喫茶店（番外編11）
c_cafe_window_afternoon() {
    narrate "午後の喫茶店の窓際は、少しだけ、時間が遅い。カップの底に、砂糖が、ゆっくりと溶けていく。"
    narrate "窓の外を、人が、次々と、通り過ぎていく。誰も、中を、のぞかなかった。"
    narrate "ガラス越しの光が、テーブルの木目を、静かに、なぞっていた。"
    pause 0.5
}

# 最初の雨粒（番外編11）
c_first_drops() {
    narrate "空が、ふいに、暗くなった。ビルの谷間に、湿った風が、吹き抜けていく。"
    narrate "最初の一粒が、アスファルトに、黒い点を、ひとつ作った。次の一粒が、その隣に落ちた。"
    narrate "やがて、街は、いっせいに、傘の色で、咲いた。"
    pause 0.5
}

# 交差点の赤信号（番外編11）
c_crossing_wait() {
    narrate "渋谷の交差点で、信号が、赤に変わった。何百という足が、一斉に、止まる。"
    narrate "巨大なスクリーンが、音のない映像を、流しつづけていた。ほとんどの人が、一度は、見上げた。"
    narrate "青に変わる、その直前の、ほんの数秒。街は、息を、止めているように見えた。"
    pause 0.5
}

# ネオンの時間（番外編11）
c_neon_hour() {
    narrate "日が落ちると、看板たちが、順番に、目を覚ました。赤、青、紫。色が、路面の水たまりに、にじんで映る。"
    narrate "ネオンの下を、人の影が、ゆっくり、通り過ぎていく。影は、色を、少しだけ、借りて、また、暗がりへ戻る。"
    narrate "夜の街は、昼の街の、もうひとつの、顔だった。"
    pause 0.5
}

# 公衆電話の並び（番外編11）
c_phone_booth_row() {
    narrate "駅前の公衆電話は、四台、並んでいた。ひとつは、使用中。残りの三台は、緑色の受話器を、じっと、休ませている。"
    narrate "使用中のボックスの中で、誰かが、背中を丸めて、小声で話していた。ガラス越しに、くぐもった笑い声。"
    narrate "テレフォンカードの残りが、ちいさく、光って、ゆっくり減っていく。"
    pause 0.5
}

# 夜の大時計（番外編11）
c_station_clock_night() {
    narrate "夜の駅の大時計は、昼間より、少し、大きく見えた。白い文字盤が、蛍光灯に、ぼんやり浮かんでいる。"
    narrate "針は、乱れずに、動いていく。急ぐ人にも、立ち止まる人にも、同じ速さで。"
    narrate "時計の下を、通り過ぎる人の足音が、少しずつ、まばらになっていった。"
    pause 0.5
}

# 終電が出るとき（番外編11）
c_last_train_leaves() {
    narrate "終電の扉が、閉まる直前、ホームを、駆け下りてくる足音がした。間に合ったのか、間に合わなかったのか。"
    narrate "電車は、静かに、動き出した。窓に映る車内灯が、一つずつ、闇の中へ、流れていく。"
    narrate "残されたホームの上で、風だけが、ゆっくり、向きを変えた。"
    pause 0.5
}

# 路地の屋台（番外編11）
c_street_stall() {
    narrate "路地の奥で、屋台の提灯が、ぽつりと灯っていた。湯気が、闇のなかを、細く、のぼっていく。"
    narrate "のれんの内側で、箸を持つ手が、いくつか、静かに動いていた。誰も、多くは、話さない。"
    narrate "どんぶりの底に、小さな夜景が、映っていた。"
    pause 0.5
}

# 夜明け前の海（番外編11）
c_sea_before_dawn() {
    narrate "海は、夜明けの少し前が、いちばん静かだった。波の音が、遠くで、ゆっくり、息をしている。"
    narrate "水平線の上に、薄い、桃色の線が、一本だけ、にじんできた。"
    narrate "砂浜には、昨夜の、誰かの足跡が、波に洗われて、かすかに、残っていた。"
    pause 0.6
}

# 季節の終わりの浜（番外編11）
c_beach_after_season() {
    narrate "夏の終わりの浜辺には、花火の燃えがらと、色あせたビーチサンダルが、片方だけ、取り残されていた。"
    narrate "海の家の板戸が、ぱたり、ぱたりと、風に鳴っている。貼り紙の、日に焼けた文字が、読めなくなっていた。"
    narrate "季節は、いつも、誰にも告げずに、次の場所へ、行ってしまう。"
    pause 0.5
}

# 橋の上の川（番外編11）
c_river_bridge() {
    narrate "橋の上から見る川は、街の灯りを、ゆるやかに、溶かして流していた。ビルの窓が、水面で、ほどけていく。"
    narrate "電車が、橋を渡る音が、遠くから、近づいて、また、遠くなった。鉄の響きは、しばらく、水の上に残る。"
    narrate "欄干に、誰かが置き忘れた、片方の手袋が、そっと、風に揺れていた。"
    pause 0.5
}

# 自動販売機の灯り（番外編11）
c_vending_glow() {
    narrate "住宅街の角で、自動販売機が、ひとつだけ、青白く光っていた。虫が、その周りを、ゆっくり、回っている。"
    narrate "ときおり、コインの落ちる音と、缶の転がる音。それから、ふたたび、機械のうなりだけの、静けさ。"
    narrate "光の輪の中だけ、夜が、少しだけ、やさしかった。"
    pause 0.5
}

# 屋上の給水塔（番外編11）
c_rooftop_tanks() {
    narrate "ビルの屋上には、給水塔が、いくつも、黙って立っていた。錆びた梯子と、色あせた旗。"
    narrate "風が、洗濯物のように、旗を、ばたつかせる。見上げる人は、ほとんど、いない。"
    narrate "それでも、屋上は、毎日、同じ空を、いちばん近くで、見上げていた。"
    pause 0.5
}

# ベランダの洗濯物（番外編11）
c_balcony_laundry() {
    narrate "団地のベランダに、洗濯物が、ずらりと、揺れていた。シャツ、タオル、小さな靴下。"
    narrate "どれも、誰かの一日の、名残だった。風が通るたび、布が、ふわりと、空の色を、まとう。"
    narrate "窓の奥で、湯気の立つ音。夕飯の準備が、静かに、はじまっていた。"
    pause 0.5
}

# また夜が明ける（番外編11）
c_first_light_again() {
    narrate "夜が、また、明けた。新宿の高いビルの縁が、群青から、灰色へ、そして、淡い金色へ、変わっていく。"
    narrate "最初の電車の音が、遠くの線路から、ゆっくりと、近づいてくる。"
    narrate "街は、今日も、誰にも知られない小さな物語を、そっと、抱えたまま、目を覚ました。"
    pause 1.0
}

# アルバムの表紙（番外編12）
g_cover() {
    narrate "古いアルバムは、台所の戸棚の、いちばん上の段にあった。布張りの表紙は、角がすり切れて、白っぽくなっている。"
    narrate "ページをめくると、小さな女の子が、どの写真でも、ほんの少しだけ横を向いて写っていた。"
    narrate "これは、リカが、まだ「カンチ」という名前を知らなかったころの、話。"
    pause 0.6
}

# 大きすぎるランドセル（番外編12）
g_big_school_bag() {
    narrate "春の朝。新しいランドセルは、リカの背中よりも、ひとまわり大きかった。"
    narrate "玄関で振り返ると、母が、肩のベルトの長さを、黙って、ひとつ詰めてくれた。"
    rika_says "だいじょうぶ。すぐ、大きくなるから。"
    narrate "言ってから、リカは、自分の言葉が少しおかしくて、ひとりで笑った。"
    pause 0.5
}

# 台所の踏み台（番外編12）
g_kitchen_stool() {
    narrate "台所には、リカ専用の、木の踏み台があった。踏み台に乗ると、ちょうど、まな板の高さになる。"
    narrate "母の隣で、卵を割る。殻が、ひとかけ、黄身のなかに落ちた。"
    narrate "母は、何も言わず、箸の先で、そっと殻をすくってくれた。失敗は、いつも、静かに片づけられた。"
    pause 0.5
}

# 隣の犬の名前（番外編12）
g_neighbor_dog() {
    narrate "隣の家の庭には、茶色い犬がいた。飼い主の呼ぶ名前を、リカは、知らなかった。"
    narrate "だから、塀のすきまから、自分で考えた名前を、小さな声で呼んだ。"
    rika_says "こむぎ。こむぎ、おはよう。"
    narrate "犬は、尻尾を一度だけ振って、また、日なたに寝そべった。本当の名前は、最後まで聞かなかった。"
    pause 0.5
}

# 緑の太陽（番外編12）
g_green_sun() {
    narrate "図工の時間。リカは、画用紙のまんなかに、大きな太陽を描いた。色は、緑だった。"
    narrate "先生は、のぞきこんで、「どうして緑なの？」と、やさしく訊いた。"
    rika_says "朝、窓から見たら、葉っぱの色がしてたの。"
    narrate "先生は、少し黙ってから、「そう」と頷いた。直されなかった緑の太陽は、教室の後ろの壁に、貼られた。"
    pause 0.5
}

# 逆さの名札（番外編12）
g_name_tag_upside() {
    narrate "リカは、名札を、逆さにつけて登校した。誰も気づかないまま、朝の会も、給食も、終わった。"
    narrate "帰り道、窓ガラスに映った自分の胸を見て、はじめて気がついた。"
    narrate "恥ずかしくなる前に、おかしくなった。名札の中の自分の名前が、さかさまのまま、ちゃんと笑っているように見えた。"
    pause 0.5
}

# 水たまりを避けない朝（番外編12）
g_puddle_morning() {
    narrate "雨上がりの朝。通学路の真ん中に、大きな水たまりができていた。みんな、端をよけて歩いていく。"
    narrate "リカは、長靴で、まっすぐ、まんなかへ入っていった。ぱしゃん、と、空が、割れた。"
    narrate "靴下は、濡れなかった。濡れないとわかっていたから、入ったのだ。それでも、胸が、少し、どきどきした。"
    pause 0.5
}

# 朝顔の種（番外編12）
g_seed_packet() {
    narrate "祖母にもらった朝顔の種は、黒くて、小さな、豆のかたちをしていた。"
    narrate "ベランダの鉢に、指でひとつずつ、穴をあける。深さは、第二関節まで。祖母が、そう教えてくれた。"
    rika_says "いつ、咲くの？"
    narrate "祖母は、笑って、「待つのも、仕事のうちだよ」と言った。リカは、毎朝、鉢をのぞくようになった。"
    pause 0.5
}

# 本に挟んだ花びら（番外編12）
g_petal_in_book() {
    narrate "校庭の桜の下で、リカは、いちばん形のきれいな花びらを、一枚、拾った。"
    narrate "家に帰って、いちばん分厚い国語辞典の、まんなかあたりに、そっと挟んだ。"
    narrate "どのページだったか、翌日には、もうわからなくなっていた。辞書を引くたびに、思いがけず、薄桃色が顔を出す。"
    pause 0.5
}

# 蝉の抜け殻（番外編12）
g_cicada_shell() {
    narrate "夏休み。リカの机の上には、蝉の抜け殻が、七つ、並んでいた。どれも、背中が、きれいに割れている。"
    narrate "母は、掃除機を持ったまま、少し困った顔をして、「ひとつだけにしない？」と言った。"
    rika_says "みんな、ちゃんと出てきたんだよ。置いといてあげて。"
    narrate "結局、母は、七つのまわりだけを、避けて掃除した。"
    pause 0.5
}

# 種飛ばし（番外編12）
g_seed_spitting() {
    narrate "縁側で、スイカを食べた。種は、お皿ではなく、庭に向かって飛ばすことになっていた。"
    narrate "リカの種は、いちばん近くの飛び石に、ぽとりと落ちた。従兄の種は、塀の向こうまで飛んでいった。"
    rika_says "もう一回。今度は、風、読むから。"
    narrate "風を読んでも、種は、足もとにしか落ちない。それでも、リカは、いちばん長く、縁側に座っていた。"
    pause 0.5
}

# ビニールプール（番外編12）
g_paddling_pool() {
    narrate "庭に、ビニールのプールが出た。膝までしかない水の中で、リカは、足をゆっくり動かした。"
    narrate "水面に、雲が、ひとつ、映っている。足を動かすと、雲は、ばらばらに揺れて、また、ひとつに戻った。"
    narrate "泳げなくても、よかった。ここでは、空のほうが、近くまで降りてきてくれた。"
    pause 0.5
}

# 縁側の花火（番外編12）
g_veranda_fireworks() {
    narrate "夏の終わりの夜。縁側に、手持ち花火が、ひと袋、置かれた。"
    narrate "最後の一本は、細い線香花火だった。リカは、息を止めて、先の赤い玉を、見つめた。"
    narrate "ぽとり、と玉が落ちた。誰も、何も言わなかった。暗くなった庭に、火薬の匂いだけが、しばらく残った。"
    pause 0.6
}

# 日焼けの境目（番外編12）
g_sunburn_line() {
    narrate "夏休みが終わるころ、リカの腕には、袖の長さのまま、日焼けの境目が、くっきりついていた。"
    narrate "お風呂で、石けんの泡を立てながら、その線を、指で、何度もなぞった。"
    narrate "線は、消えない。冬になるころ、やっと、薄れていくのだろう。夏が終わったことを、体のほうが先に知っていた。"
    pause 0.5
}

# 小さな自転車（番外編12）
art_small_bicycle() {
    art_enabled || return 0
    local lines=(
        "      ___"
        "     /   o/"
        "   _(_)__(_)_"
        "  ( )      ( )"
        "   -        -"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 補助輪を外す日（番外編12）
g_training_wheels() {
    art_small_bicycle
    narrate "補助輪を外した自転車は、急に、背が高く見えた。サドルに座ると、地面が、遠かった。"
    narrate "荷台を、父が、後ろから持っている。「離さないでね」と、リカは何度も言った。"
    rika_says "離してない？ ねえ、離してない？"
    narrate "父は、「持ってるよ」と答えた。本当は、とっくに、手を離していた。リカは、そのことを、ずっとあとになって知る。"
    pause 0.6
}

# すりむいた膝（番外編12）
g_scraped_knee() {
    narrate "自転車は、五メートルほど進んで、傾いた。アスファルトに、膝が、ざらりと擦れた。"
    narrate "痛みが来る前に、リカは、笑ってしまった。笑ってから、遅れて、涙が、ひとつぶ出た。"
    narrate "絆創膏を貼ってくれた母は、「泣くか笑うか、どっちかにしなさい」と言いながら、少し、笑っていた。"
    pause 0.5
}

# 当たり棒（番外編12）
g_ice_pop_stick() {
    narrate "駄菓子屋で買ったアイスの棒に、「あたり」の文字が、焼き印のように浮かんでいた。"
    narrate "交換すれば、もう一本もらえる。けれど、リカは、棒を、水で洗って、ハンカチに包んだ。"
    narrate "もらえる一本より、当たったという事実のほうが、大事に思えた。棒は、そのまま、筆箱の底で、夏を過ごした。"
    pause 0.5
}

# 廊下を走る（番外編12）
g_corridor_run() {
    narrate "学校の廊下は、長くて、よく磨かれていた。「走らない」の張り紙が、壁に何枚も貼ってある。"
    narrate "リカは、早足で歩いた。角を曲がるたびに、少しずつ、足が速くなった。"
    narrate "最後の角で、とうとう、走った。後ろから、先生の声が追ってきたが、頬が風を切る感じは、悪くなかった。"
    pause 0.5
}

# ポケットのどんぐり（番外編12）
g_acorn_pocket() {
    narrate "公園の帰り道、リカのポケットは、どんぐりで、ふくらんでいた。歩くたびに、中で、こつこつ鳴る。"
    narrate "洗濯の前に、母が、ポケットをひっくり返した。どんぐりが、十二個、洗面所の床に、転がった。"
    rika_says "それ、冬までとっておくの。"
    narrate "母は、笑って、空き瓶を一本、出してくれた。瓶の中で、どんぐりは、秋の音を立てていた。"
    pause 0.5
}

# 発表会の前の列（番外編12）
g_recital_row() {
    narrate "学芸会の日。舞台袖の暗がりで、リカは、前の子の背中を、じっと見つめていた。"
    narrate "手のひらに、「人」という字を三回書いて、飲みこむ。効いた気は、しなかった。"
    narrate "前の子が、舞台へ出ていく。光の中へ歩いていく背中が、少しだけ、うらやましかった。次は、自分の番だった。"
    pause 0.5
}

# 湯気のむこうの背中（番外編12）
g_kitchen_steam() {
    narrate "夕方の台所は、湯気で、少し白かった。鍋の前に立つ母の背中が、ぼんやりと、にじんでいる。"
    narrate "リカは、宿題をするふりをして、その背中を、ずっと見ていた。"
    narrate "どうして、大人の背中は、あんなに、まっすぐなんだろう。いつか、自分も、あんなふうに立つのだろうか。"
    inner_voice "まだ、わからない。" "$C_RIKA"
    pause 0.5
}

# 祖母の手（番外編12）
g_grandma_hands() {
    narrate "祖母の家の台所には、大きな漬け物の樽があった。祖母は、毎朝、その重石を、少しだけ動かした。"
    narrate "皺だらけの手が、冷たい水の中で、野菜を、ていねいに撫でるように返していく。"
    rika_says "手、冷たくない？"
    narrate "祖母は、「冷たいから、ちょうどいいんだよ」と答えた。意味は、わからなかったが、なぜか、安心した。"
    pause 0.5
}

# 雨の日の約束（番外編12）
g_rain_promise() {
    narrate "下校の途中、急な雨に降られた。リカと友だちは、閉まったお店の軒下に、並んで立った。"
    narrate "雨は、屋根の端から、切れ目なく、落ちている。二人は、しばらく、黙って見ていた。"
    rika_says "また、雨の日にここで会おうね。晴れの日じゃなくて、雨の日に。"
    narrate "友だちは、笑って、小指を出した。約束の理由は、誰にも、説明できなかった。それでも、指は、しっかり結ばれた。"
    pause 0.6
}

# 傘をひとつ分け合う（番外編12）
g_shared_umbrella() {
    narrate "傘は、ひとつしかなかった。リカと友だちは、肩を寄せて、同じ傘に入った。"
    narrate "どちらかの肩が、少し濡れる。友だちが、傘を、リカのほうへ傾けた。リカも、傘を、友だちのほうへ傾け返した。"
    narrate "結局、傘は、まっすぐになった。二人とも、同じだけ濡れて、同じだけ、笑った。"
    pause 0.5
}

# 借りた鉛筆（番外編12）
g_borrowed_pencil() {
    narrate "隣の席の子から借りた鉛筆は、先が、ていねいに削られていた。リカの鉛筆は、いつも、少し丸い。"
    narrate "返そうと思いながら、一日、また一日と、過ぎた。気づけば、鉛筆は、短くなっていた。"
    narrate "学期の終わりの日。リカは、新しい鉛筆を一本添えて、そっと、その子の机に置いた。理由は、書かなかった。"
    pause 0.5
}

# 白い息（番外編12）
g_white_breath() {
    narrate "冬の朝。吐いた息が、白く、目の前に浮かんだ。リカは、立ち止まって、その行方を目で追った。"
    narrate "白いものは、すぐ、ほどけて、空気に混じる。もう一度吐いても、同じだった。"
    narrate "吐くたびに、何かを、少しずつ、空へ返している気がした。口に出さなかった言葉も、あの白に、混じっているのかもしれない。"
    pause 0.5
}

# 小さな雪だるま（番外編12）
art_snowman() {
    art_enabled || return 0
    local lines=(
        "     .--."
        "    ( .. )"
        "   (  ||  )"
        "   (______)"
        "     ~~~~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_WHITE}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 雪だるまのマフラー（番外編12）
g_snowman_scarf() {
    art_snowman
    narrate "雪が降った朝、リカは、庭に、小さな雪だるまを作った。目は、どんぐり。口は、小石を、ななめに並べた。"
    narrate "手が、冷たくなってくる。寒そうな雪だるまを見ていたら、自分のマフラーを、そっと、首に巻いてあげたくなった。"
    narrate "家に戻ると、母に、「マフラーは？」と訊かれた。リカは、少し考えて、「用事を頼んだの」と答えた。"
    pause 0.6
}

# こたつの中の足（番外編12）
g_kotatsu_feet() {
    narrate "こたつの中は、毛布と、足と、みかんの皮の匂いで、いっぱいだった。"
    narrate "リカの足先が、誰かの足に触れた。祖父か、従兄か、わからない。どちらも、何も言わない。"
    narrate "動かないまま、そっと、足を引っこめなかった。あたたかさを、少しだけ、分けてもらうことにした。"
    pause 0.5
}

# はじめての年賀状（番外編12）
g_first_new_year_card() {
    narrate "年の瀬。リカは、はじめて、自分だけで、年賀状を書いた。宛先は、雨の日の約束をした、あの友だち。"
    narrate "宛名の「様」の字が、どうしても、右に傾く。三枚目で、やっと、まっすぐになった。"
    narrate "ポストの前で、手が止まった。投函口に落とした音は、予想よりも、軽かった。軽いのに、胸は、重かった。"
    pause 0.5
}

# 熱を出した夜（番外編12）
g_fever_night() {
    narrate "熱を出した夜は、天井が、いつもより低く見えた。額の上に、濡れタオルが、載っている。"
    narrate "ぬるくなると、母が、そっと取り替えてくれる。眠っているふりをして、リカは、その手の音を、聞いていた。"
    narrate "布団の中は、とても、遠かった。それでも、タオルを替える音がするたび、まだ、ここに戻れる気がした。"
    pause 0.6
}

# 寝る前の続き話（番外編12）
g_bedtime_sequel() {
    narrate "寝る前に、母が語る話は、いつも、途中で終わった。続きは、また、明日の夜。"
    rika_says "ねえ、いま、続き話して。"
    narrate "母は、「また、明日」と笑う。リカは、その「また、明日」を、聞くために、続きをねだっているのかもしれなかった。"
    narrate "話の結末は、結局、聞かなかった。続きが、ずっと続くほうが、よかった。"
    pause 0.5
}

# 制服の袖（番外編12）
g_uniform_sleeves() {
    narrate "中学の制服は、袖が、手の甲まで、はみ出していた。リカは、袖口を、二回、折り返した。"
    narrate "鏡の前で、少し大人びた顔を、してみる。似合っているのか、無理をしているのか、自分でも、わからない。"
    narrate "ただ、袖を折るたびに、小学校の自分が、少しずつ、遠ざかっていくような気がした。"
    pause 0.5
}

# 廊下の噂話（番外編12）
g_corridor_whispers() {
    narrate "放課後の廊下の隅で、誰かが、誰かの噂を、声をひそめて話していた。"
    narrate "リカの名前が、出たわけではない。それでも、足が、止まった。"
    narrate "聞こえなかったふりをして、歩き出す。背筋だけが、ぴんと、伸びた。自分の足音が、いつもより、大きかった。"
    pause 0.5
}

# 坂道の自転車通学（番外編12）
g_hill_bicycle() {
    narrate "学校へ行く道には、長い坂があった。自転車のペダルは、途中から、急に、重くなる。"
    narrate "降りて押していく子もいる。リカは、立ちこぎで、粘った。呼吸が、胸の中で、ばらばらになる。"
    narrate "てっぺんに着いたとき、見えた景色は、毎日、同じだった。それでも、毎日、着いたあとだけは、少し、誇らしかった。"
    pause 0.5
}

# 鍵つきの日記（番外編12）
g_locked_diary() {
    narrate "誕生日に、鍵つきの日記帳をもらった。小さな金色の鍵が、紐に通して、ついている。"
    narrate "最初に書いたのは、「今日は、特に何もなかった」の一行だけ。それでも、鍵をかけると、不思議と、安心した。"
    narrate "鍵は、どこに隠そう。引き出しの奥。靴下の中。結局、一番わかりやすい、筆箱に戻した。"
    pause 0.5
}

# 焦げたオムレツ（番外編12）
g_burnt_omelet() {
    narrate "調理実習で、リカの班のオムレツは、片面が、すっかり焦げた。フライパンの上で、煙が、細く上がる。"
    narrate "誰も、責めなかった。班の四人は、焦げた部分を、順番に、半分ずつ、引き受けた。"
    narrate "苦い味は、口の中で、すぐ、消えた。最後に、笑い声だけが、教室の天井まで、残っていた。"
    pause 0.5
}

# 友だちとの喧嘩（番外編12）
g_friend_quarrel() {
    narrate "きっかけは、ほんの小さなことだった。貸した本の、折り目のこと。"
    rika_says "もういい。勝手にして。"
    narrate "言った瞬間から、後悔していた。それでも、帰り道は、別々の方向へ、離れていった。"
    narrate "背中が見えなくなってからも、リカは、しばらく、同じ場所に立っていた。手の中の鞄だけが、やけに重かった。"
    pause 0.6
}

# 折りたたんだ仲直り（番外編12）
g_folded_apology() {
    narrate "翌朝、リカは、小さな手紙を書いた。三行だけ。「昨日は、ごめん。本のことは、もういい。」"
    narrate "何度も折りたたんで、手のひらに隠せるほどの大きさにした。靴箱の中の友だちの上履きの上に、そっと置いた。"
    narrate "返事は、お昼休みに来た。同じように小さく折りたたまれた紙に、「こっちこそ」と、書いてあった。"
    pause 0.5
}

# 浴衣の帯（番外編12）
g_yukata_sash() {
    narrate "夏祭りの日。母が、浴衣の帯を、リカの背中で、きゅっと結んでくれた。"
    narrate "苦しい、と言うと、「少しだけ、我慢」と笑われる。鏡の中の自分は、すこし、知らない人に見えた。"
    narrate "下駄の音を、からん、ころんと響かせて、玄関を出た。提灯の灯りが、道の先まで、ならんでいた。"
    pause 0.5
}

# 試験前の夜食（番外編12）
g_exam_snack() {
    narrate "試験の前の夜。机の上の参考書は、ページが、まったく進まなかった。"
    narrate "ふと気づくと、部屋の外の廊下に、小さなお盆が、置いてあった。おにぎりが、ふたつ。海苔が、少し、しっとりしている。"
    narrate "ノックの音は、聞こえなかった。リカは、ひとつ食べて、ひとつ残して、また、机に向かった。"
    pause 0.5
}

# 写真に写らない側（番外編12）
g_behind_camera() {
    narrate "遠足の集合写真。リカは、シャッターを押す係だった。ファインダーの中に、みんなの笑顔が、並んでいる。"
    narrate "押した瞬間、自分は、写らない。それを、少しだけ、さびしいと思った。"
    narrate "けれど、現像された写真を見て、気づいた。写っていない場所にも、ちゃんと、リカがいた。みんなの視線の向きが、そう教えていた。"
    pause 0.5
}

# はじめて一人で乗る電車（番外編12）
g_first_solo_train() {
    narrate "はじめて、ひとりで電車に乗った日。切符を握る手のひらが、汗で、少し、湿った。"
    narrate "ドアが閉まって、電車が動き出す。窓の外の見慣れた景色が、後ろへ、流れていく。"
    narrate "知らない駅の名前が、車内アナウンスで、次々と呼ばれた。心細さと、胸の高鳴りが、同じ場所で、混ざっていた。"
    pause 0.6
}

# ホームで見かけた誰か（番外編12）
g_platform_stranger() {
    narrate "乗り換えの駅。向かいのホームに、見知らぬ誰かが、立っていた。ふと、手を上げたように見えた。"
    narrate "自分に向けたものか、別の誰かに向けたものか。リカは、どうしていいかわからず、小さく、手を上げ返した。"
    narrate "電車が、二人のあいだを、通り過ぎた。向かいのホームは、もう、空っぽだった。名前も、知らないままだった。"
    pause 0.5
}

# 切りすぎた前髪（番外編12）
g_short_bangs() {
    narrate "前髪を、自分で、切りすぎた朝。鏡の前で、十分、動けなかった。"
    narrate "教室までの廊下が、いつもの倍、長く感じられた。窓ガラスに映った自分は、思ったより、子どもだった。"
    narrate "ところが、席に着くと、隣の子が、一言、言った。「それ、いいね」。リカは、返事をする代わりに、教科書を、広げた。"
    pause 0.5
}

# 襖の向こうの声（番外編12）
g_through_sliding_door() {
    narrate "夜中に、目が覚めた。襖の向こうから、父と母の、低い話し声が、聞こえてくる。"
    narrate "内容は、聞き取れない。ただ、声の高さだけが、ゆるやかに、上がったり、下がったりしている。"
    narrate "リカは、布団の中で、息をひそめた。大人たちにも、夜に話さなければならないことが、あるのだと、そのとき、はじめて、知った。"
    pause 0.6
}

# 卒業式の歌（番外編12）
g_graduation_song() {
    narrate "卒業式の歌は、毎年、同じだった。練習のときは、大きな声で歌えた。本番では、喉の奥が、急に、狭くなった。"
    narrate "口だけ、動かした。隣の子の声が、リカの分まで、体育館に響いていた。"
    narrate "歌が終わると、静けさが、一拍、おいて、広がった。その静けさの中に、リカの声も、ちゃんと、入っているような気がした。"
    pause 0.5
}

# 隣の犬との別れ（番外編12）
g_dog_goodbye() {
    narrate "引っ越しの前の日。リカは、塀のすきまから、こむぎ、と呼んだ。茶色い犬が、のっそり、近づいてきた。"
    narrate "鼻先に、指を、そっと差し出す。湿った鼻が、軽く、触れた。"
    rika_says "ありがとう。じゃあ、またね。"
    narrate "犬は、わかったような顔で、尻尾を一度だけ振った。本当の名前は、最後まで、知らなかった。それでも、ちゃんと、友だちだった。"
    pause 0.6
}

# はじめての荷造り（番外編12）
g_first_packing() {
    narrate "段ボールの箱が、部屋の真ん中に、ひとつ、置かれた。「持っていくもの」を、入れなさいと、母は言った。"
    narrate "リカは、どんぐりの瓶を、手に取った。それから、辞書。それから、あの、日焼けの境目をなぞった夏の写真。"
    narrate "箱は、すぐ、いっぱいになった。入りきらなかったものは、どれも、箱の外に、静かに、残っていた。"
    pause 0.5
}

# 風呂敷のお弁当（番外編12）
art_lunch_box() {
    art_enabled || return 0
    local lines=(
        "    ______"
        "   /______/|"
        "  |  ~~~~ ||"
        "  |______|/"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 持たされたお弁当（番外編12）
g_lunch_box_handed() {
    art_lunch_box
    narrate "旅立ちの朝。玄関で、母が、風呂敷包みを、リカの腕に、そっと乗せた。"
    narrate "結び目の中は、お弁当だった。まだ、あたたかい。卵焼きの甘い匂いが、かすかに、ほどけて漂った。"
    rika_says "いってきます。"
    narrate "母は、「いってらっしゃい」とだけ言った。その一言の中に、言わなかったことが、全部、詰まっていた。"
    pause 0.6
}

# アルバムの最後のページ（番外編12）
g_album_last_page() {
    narrate "アルバムの最後のページは、写真が、一枚も、貼られていなかった。糊の跡さえ、ない。"
    narrate "空白は、これから、貼られるはずの時間のために、取ってあるように見えた。"
    narrate "リカは、アルバムを、ゆっくり、閉じた。表紙の布の手触りが、掌に、残った。"
    narrate "そうして、少女は、東京へと向かう、電車に、乗った。"
    pause 0.8
}

# ビスケットの缶（番外編13）
h_cover() {
    narrate "押し入れの奥から、古いビスケットの缶が、ひとつ出てきた。蓋は、錆びて、少し固い。"
    narrate "開けると、かすかな音が鳴った。中には、小石と、折りたたんだ紙と、小さなノートが、入っている。"
    narrate "これは、カンチが、まだ「カンチ」と呼ばれる前の、少年のころの話。"
    pause 0.6
}

# 窓際の席（番外編13）
h_quiet_desk() {
    narrate "教室の、いちばん後ろの、窓際の席。それが、少年の、定位置だった。"
    narrate "黒板の文字を、ノートに写す。ときどき、手が止まって、窓の外の雲を、ぼんやり、追う。"
    narrate "先生に当てられると、少し遅れて、立ち上がる。答えは、わかっていた。ただ、声を出すまでに、時間がかかる子だった。"
    pause 0.5
}

# 川沿いの帰り道（番外編13）
h_river_walk() {
    narrate "学校から家へ帰るには、近道が、あった。けれど、少年は、いつも、川沿いの遠回りを選んだ。"
    narrate "川の水は、季節ごとに、色が違った。春は、薄い緑。夏は、深い青。秋は、少し、鈍い銀色。"
    narrate "理由を訊かれても、うまく、答えられなかった。ただ、水の流れを見ていると、胸のあたりが、静かになった。"
    pause 0.5
}

# 水切りの石（番外編13）
h_flat_stone() {
    narrate "河原で、平たい石を、探した。親指と人差し指で、ちょうど挟める大きさが、いい。"
    narrate "手首を、ひねって、低く投げる。石は、水面を、二度、跳ねて、沈んだ。"
    kanchi_says "もう一回。"
    narrate "三回、四回と数えるうちに、日が傾いた。いちばん、よく跳ねた石だけ、ポケットに入れて、持ち帰った。"
    pause 0.5
}

# 小さなノート（番外編13）
art_small_notebook() {
    art_enabled || return 0
    local lines=(
        "   ___________"
        "  |  _______  |"
        "  | |       | |"
        "  | |_______| |"
        "  |___________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_BLUE}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 小さなノート（番外編13）
h_first_notebook() {
    art_small_notebook
    narrate "お年玉の残りで、文具店に入った。棚の端に、手のひらほどの、小さなノートが、並んでいた。"
    narrate "表紙は、何の絵もない、紺色。値段を確かめて、レジに、そっと、置いた。"
    narrate "家に帰って、最初のページを開く。まだ、何も、書かない。白いままの紙が、いちばん、きれいに見えた。"
    pause 0.6
}

# 鉛筆を削る音（番外編13）
h_pencil_shavings() {
    narrate "夜、机の上に、新聞紙を広げて、鉛筆を削った。小刀が、木をなぞる音が、静かな部屋に、続く。"
    narrate "削りかすは、くるんと、薄い渦を巻いて、紙の上に、落ちる。木の香りが、ふわりと立った。"
    narrate "尖った芯を、指の腹で、そっと確かめる。まだ、何を書くかは、決めていなかった。"
    pause 0.5
}

# 消しゴムの交換（番外編13）
h_eraser_swap() {
    narrate "休み時間。隣の席の友だちが、消しゴムを、半分に、ちぎって差し出した。"
    narrate "少年も、自分の消しゴムを、半分に、折って、返した。角の形が、違う二つが、それぞれの筆箱に収まる。"
    narrate "なんの意味もない交換だった。それでも、筆箱を開けるたびに、少しだけ、安心した。"
    pause 0.5
}

# お下がりの自転車（番外編13）
h_hand_me_down_bike() {
    narrate "自転車は、兄の、お下がりだった。サドルが高くて、足が、ぎりぎり、つま先でしか、つかない。"
    narrate "ペダルを踏むたびに、チェーンが、小さく、軋む。ハンドルには、前の持ち主の、ビニールテープの跡が、残っていた。"
    narrate "それでも、風を切る感じは、新品と、同じだった。少年は、いつの間にか、自分のものだと、思うようになっていた。"
    pause 0.5
}

# 草いきれ（番外編13）
h_grass_smell() {
    narrate "夏の土手は、草いきれで、むせるようだった。少年は、背中を、草の上に、預けた。"
    narrate "目を閉じると、まぶたの裏が、明るいオレンジ色に、染まる。遠くで、蝉が、鳴いている。"
    narrate "このまま、眠ってしまえたら、いい。そう思っているうちに、本当に、少し、眠った。"
    pause 0.5
}

# トンボ（番外編13）
h_dragonfly() {
    narrate "人差し指を、すっと、空に向けて立てた。しばらくすると、一匹のトンボが、その先に、止まった。"
    narrate "羽が、日差しを通して、うすい緑色に、透けている。目が、こちらを、じっと見ている気がした。"
    narrate "動いたら、飛んでいってしまう。少年は、肩も、息も、固めたまま、時間が過ぎるのを、待った。"
    pause 0.6
}

# 橋の下の声（番外編13）
h_bridge_echo() {
    narrate "橋の下は、声がよく響いた。友だちが、大声で、自分の名前を叫ぶ。すこし遅れて、同じ声が、返ってくる。"
    narrate "少年は、口を開けたまま、しばらく、迷った。それから、小さな声で、「おーい」と、言ってみた。"
    narrate "返ってきた声は、思っていたより、ずっと、やさしかった。自分の声が、あんな声だったとは、知らなかった。"
    pause 0.5
}

# 返された答案（番外編13）
h_returned_test() {
    narrate "返された答案は、点数よりも先に、右上の端に書かれた、先生の小さな丸が、目に入った。"
    narrate "赤ペンで、「よく考えました」と、添えてある。間違えた問題の下には、同じ赤で、やさしい線が、引いてあった。"
    narrate "少年は、答案を、四つに折って、ノートの間に挟んだ。点数は、覚えていない。赤い丸だけを、よく覚えている。"
    pause 0.5
}

# 父の背中（番外編13）
h_father_back() {
    narrate "日曜の朝、父は、玄関で、靴を磨いていた。靴墨の匂いと、ブラシの音が、土間に、ひろがる。"
    narrate "背中が、思っていたより、広かった。声をかけようとして、やめた。邪魔をしてはいけない気がした。"
    narrate "父は、振り向かないまま、「ありがとう」とだけ言った。何に対してかは、少年にも、わからなかった。"
    pause 0.5
}

# 台所の電話（番外編13）
h_kitchen_phone() {
    narrate "台所の電話は、いつも、冷蔵庫の隣に、あった。電話帳の上に、赤い受話器が、静かに、置かれている。"
    narrate "少年は、友だちに電話をかけようと、番号を、頭の中で、五回、繰り返した。"
    narrate "受話器を取って、置いて、また取った。結局、翌日、学校で話すことに決めた。電話の前の廊下が、少し、冷たかった。"
    pause 0.5
}

# 祖父の腕時計（番外編13）
art_watch_face() {
    art_enabled || return 0
    local lines=(
        "     .-----."
        "    /  12   |"
        "   | 9  +  3|"
        "    |   6  /"
        "     '-----'"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 祖父の腕時計（番外編13）
h_grandfather_watch() {
    art_watch_face
    narrate "祖父は、古い腕時計を、はめていた。ガラスに、細かな傷が、いくつも走っている。"
    narrate "耳に当てると、かちかち、と、小さな音がした。少年は、目を閉じて、その音に、聞き入った。"
    kanchi_says "ずっと、動いてるんだね。"
    narrate "祖父は、「止まらないように、毎朝、ねじを巻いているんだよ」と答えた。止まらないのは、時計の力だけではないのだと、あとで、知った。"
    pause 0.6
}

# 祭りの灯籠（番外編13）
h_lantern_night() {
    narrate "祭りの夜。道の両側に、紙の灯籠が、ずらりと並んだ。中のろうそくが、風に、ゆらゆら、揺れている。"
    narrate "友だちは、屋台のほうへ、走っていった。少年は、灯籠の下に、ひとり、立ったまま、動かなかった。"
    narrate "灯りが、ひとつ、風で消えた。隣の灯りが、すこしだけ、明るくなった気がした。"
    pause 0.5
}

# 作文の賞（番外編13）
h_composition_prize() {
    narrate "夏休みの作文が、学校の代表に、選ばれた。題は、「川のこと」。川沿いの道の話を、三枚、書いた。"
    narrate "全校の前で、賞状を、受け取る。壇上は、思ったより高くて、足が、少し震えた。"
    narrate "席に戻ると、友だちが、小声で「よかったな」と言った。少年は、うつむいたまま、小さく、頷いた。顔が、熱かった。"
    pause 0.5
}

# 音読の順番（番外編13）
h_read_aloud() {
    narrate "国語の時間、教科書の音読が、前の席から、順番に、回ってきた。少年は、自分の番を、数えた。あと、三人。"
    narrate "心臓の音が、教室中に、聞こえるのではないかと、思った。指で、読む行を、ずっと、なぞっていた。"
    narrate "自分の番になると、声は、少し、かすれた。それでも、最後まで、読めた。読み終わると、静けさの中で、ほっと息をついた。"
    pause 0.5
}

# 新しい靴の痛み（番外編13）
h_new_shoes() {
    narrate "新しい靴は、白くて、まだ、少し、固かった。履いて歩くと、かかとが、じわじわ、痛んだ。"
    narrate "歩幅が、いつもより、小さくなる。道端のベンチで、靴を脱いで、かかとを、そっと撫でた。"
    narrate "痛みは、数日で、消えた。靴が、足に、なじんだというより、足が、靴に、なじんだのだと思った。"
    pause 0.5
}

# 雪の朝（番外編13）
h_snow_morning() {
    narrate "目が覚めると、窓の外が、いつもより、明るかった。雪が、一晩で、道を、すっかり、覆っていた。"
    narrate "誰も歩いていない道に、少年は、最初の足跡を、そっと、つけた。きゅっ、と、小さな音がする。"
    narrate "振り返ると、足跡が、一列、続いていた。それは、自分がここにいた、という、いちばん素直な証拠のように思えた。"
    pause 0.6
}

# 石油ストーブ（番外編13）
h_kerosene_heater() {
    narrate "教室の石油ストーブは、冬の、いちばんの、人気者だった。上に載ったやかんが、しゅんしゅん、と音を立てる。"
    narrate "休み時間になると、みんなが、ストーブのまわりに、集まった。少年は、一歩、後ろから、手のひらだけを、かざした。"
    narrate "背中は寒く、手のひらは熱い。その、ちぐはぐな温度が、冬の教室の、いちばん、冬らしいところだった。"
    pause 0.5
}

# 手袋を貸す（番外編13）
h_lend_gloves() {
    narrate "帰り道、友だちが、手袋を忘れたと言った。指先が、赤くなって、小刻みに震えている。"
    narrate "少年は、自分の手袋の、右だけを、外して、差し出した。"
    kanchi_says "半分こ、しよう。"
    narrate "二人は、手袋をした手と、素手の手を、互いのポケットの中で、くっつけて、歩いた。ポケットの中は、思ったより、あたたかかった。"
    pause 0.5
}

# 初詣の願い事（番外編13）
h_shrine_wish() {
    narrate "お正月の初詣。人の列は、神社の鳥居の外まで、続いていた。賽銭を、そっと、投げ入れる。"
    narrate "手を合わせて、目を閉じる。願うことは、いくつか、あった。けれど、ひとつだけに、しぼった。"
    narrate "友だちに、「何、お願いした？」と訊かれて、「内緒」と笑った。願いは、口に出すと、すこし、かたちが変わる気がしたのだ。"
    pause 0.5
}

# 壊れたラジオ（番外編13）
h_broken_radio() {
    narrate "物置で見つけた古いラジオは、電源を入れても、何も、鳴らなかった。少年は、ドライバーで、ねじを、ひとつずつ外した。"
    narrate "中には、小さな部品が、びっしり並んでいた。何が、何の役目をするのか、まったく、わからない。"
    narrate "元には、戻せなかった。それでも、ねじを、ひとつも、失くさなかったことだけが、少しだけ、誇らしかった。"
    pause 0.5
}

# 修学旅行のバス（番外編13）
h_school_trip_bus() {
    narrate "修学旅行のバスの中は、歌と、お菓子の袋の音で、騒がしかった。少年は、窓際で、静かに、外を見ていた。"
    narrate "見たことのない山が、流れていく。見たことのない川が、橋の下に、ひらけた。"
    narrate "どの川も、故郷の川とは、違う色をしていた。違う色の川に出会うたび、自分の川のことを、思い出した。"
    pause 0.5
}

# 学級委員の投票（番外編13）
h_class_vote() {
    narrate "学級委員を決める日。黒板に、候補の名前が、順番に、書かれていった。少年の名前は、いつの間にか、そこにあった。"
    narrate "票が、白いチョークの線になって、ひとつ、またひとつ、増えていく。数えるまでもなく、半分を、超えた。"
    narrate "押されたものの重さを、感じた。断ろうとして、断れなかった。声が出る前に、先生が、「よろしくね」と、微笑んだのだ。"
    pause 0.5
}

# 借りた本（番外編13）
h_borrowed_book() {
    narrate "図書室で借りた本の、最後のページには、貸出カードが、挟まっていた。前の借り主の名前が、いくつも、並んでいる。"
    narrate "少年は、自分の名前を、いちばん下に書いた。インクが、少し、にじんだ。"
    narrate "この本を、同じように、読んだ誰かが、いたのだ。顔も知らない、その人たちと、同じ場所に、立っている気がした。"
    pause 0.5
}

# 夜の勉強机（番外編13）
h_night_study() {
    narrate "夜の勉強机は、スタンドの光の輪の中だけが、世界の、すべてだった。"
    narrate "その外は、暗くて、何も見えない。階下から、テレビの音が、かすかに、聞こえてくる。"
    narrate "ページをめくる音だけが、規則正しく、続いた。眠気と、小さな決意が、同じ机の上に、並んでいた。"
    pause 0.5
}

# 屋根の上の星（番外編13）
h_telescope_stars() {
    narrate "冬の夜、祖父が、屋根に上がる梯子を、立てかけた。毛布を、二枚、抱えて、少年も、あとに続いた。"
    narrate "空は、見たことがないほど、澄んでいた。星が、数えきれないほど、散らばっている。"
    kanchi_says "あれ、なんて星？"
    narrate "祖父は、星の名前を、ひとつ、ひとつ、教えてくれた。名前を覚えるより、聞こえる声を、覚えていたかった。"
    pause 0.6
}

# 友だちの引っ越し（番外編13）
h_friend_moves() {
    narrate "いちばん仲の良かった友だちが、遠くへ、引っ越すことになった。出発の朝、少年は、家の前で、待っていた。"
    narrate "トラックの荷台に、段ボールが、積まれていく。見慣れた机も、本棚も、車の中へ、消えていった。"
    narrate "言いたいことは、たくさんあった。実際に口から出たのは、「元気で」だけだった。それも、少し、かすれていた。"
    pause 0.6
}

# 返事のない手紙（番外編13）
h_unanswered_letter() {
    narrate "引っ越した友だちに、手紙を、出した。三日待って、一週間待って、ふた月、待った。"
    narrate "郵便受けを開けるたびに、広告だけが、並んでいた。少年は、そのたびに、ちいさく、肩を落とした。"
    narrate "それでも、手紙を出したことは、後悔しなかった。返事が来ないことも、手紙の一部なのだと、あとで、わかった。"
    pause 0.5
}

# 床屋の椅子（番外編13）
h_barber_chair() {
    narrate "床屋の椅子は、高くて、座るたびに、足が宙に浮いた。大きな白い布が、首の下で、きゅっと、結ばれる。"
    narrate "鏡の中の自分は、いつもより、すこし、大人に見えた。理容師が、「少し、短くしようか」と訊く。"
    narrate "頷くと、はさみの音が、耳の横で、ちょきん、ちょきん、と鳴った。髪が、落ちるたびに、肩が、軽くなっていった。"
    pause 0.5
}

# 声変わり（番外編13）
h_voice_change() {
    narrate "ある朝、「おはよう」と言った自分の声が、いつもと、少し、違っていた。低くて、かすれていた。"
    narrate "母が、台所で、一瞬、手を止めた。それから、何も言わずに、味噌汁を、よそってくれた。"
    narrate "喉の奥に、知らない誰かが、棲みはじめたようだった。少年は、その声に慣れるまで、しばらく、あまり、喋らなかった。"
    pause 0.5
}

# はじめて降りた駅（番外編13）
h_first_station() {
    narrate "高校の見学で、はじめて、隣の町の駅に降りた。改札が、故郷の駅の、三倍は、広かった。"
    narrate "人の流れに、うまく乗れず、柱の影に、ひとり、立ち止まる。時刻表の文字が、細かくて、読みにくい。"
    narrate "それでも、駅の外へ出ると、空は、見慣れた色だった。どこへ行っても、空だけは、同じだと、思った。"
    pause 0.5
}

# 試験会場（番外編13）
h_exam_hall() {
    narrate "試験会場の教室は、知らない匂いがした。机の上に、受験番号の札が、貼られている。"
    narrate "鉛筆を、握りしめる。手のひらが、汗で、少し、すべった。窓の外で、鳥が、一声、鳴いた。"
    narrate "合図の鐘が、鳴った。紙をめくる音が、一斉に、重なる。その波の中に、少年も、静かに、入っていった。"
    pause 0.5
}

# 合格発表の掲示板（番外編13）
h_result_board() {
    narrate "合格発表の日。掲示板の前は、人でいっぱいだった。番号が、細かい字で、びっしり並んでいる。"
    narrate "少年は、自分の番号を、探した。指で、上から、一行ずつ、たどっていく。"
    narrate "あった。そう思った瞬間、周りの音が、遠のいた。声は出なかった。ただ、拳を、そっと、握りしめた。"
    pause 0.6
}

# 夕食の知らせ（番外編13）
h_dinner_news() {
    narrate "その晩の夕食は、いつもより、静かだった。少年は、箸を置いて、「あの、」と、言った。"
    narrate "母が、顔を上げた。父は、新聞を、折りたたんだ。祖父は、湯呑みを、ゆっくり、置いた。"
    kanchi_says "受かったよ。……行ってもいい？"
    narrate "誰も、すぐには、答えなかった。やがて、父が、「そうか」と、短く言った。その一言が、いちばん、長く胸に残った。"
    pause 0.6
}

# 荷造りのトランク（番外編13）
h_packing_trunk() {
    narrate "部屋の真ん中に、古いトランクが、置かれた。母が、押し入れから、出してくれたものだ。"
    narrate "少年は、着替えを、畳んで、入れた。教科書を、入れた。小さなノートを、入れかけて、手を止めた。"
    narrate "ノートは、トランクではなく、上着の内ポケットに、しまった。いちばん、手の届きやすい場所に、置いておきたかった。"
    pause 0.5
}

# 父の千円札（番外編13）
h_fathers_bill() {
    narrate "出発の前夜、父が、廊下で、少年を呼び止めた。何も言わず、ポケットに、折りたたんだ千円札を、押し込んだ。"
    narrate "「いらないよ」と言おうとして、やめた。父の手が、一瞬、肩に触れて、離れていった。"
    narrate "千円札は、ひどく、薄かった。それなのに、ずっしり、重かった。使わずに、ずっと、ノートに挟んでおいた。"
    pause 0.6
}

# はじめて買う切符（番外編13）
h_first_ticket() {
    narrate "駅の券売機の前で、少年は、路線図を、何度も、見上げた。行き先の駅名の下に、金額が、書いてある。"
    narrate "硬貨を入れる。ボタンを押す。ごとん、と、切符が、落ちてきた。小さな、厚紙の切符だった。"
    narrate "手のひらに、のせてみる。この一枚で、遠くへ行けるのだと思うと、薄い紙が、急に、頼もしく見えた。"
    pause 0.5
}

# ホームの母（番外編13）
h_platform_mother() {
    narrate "ホームには、母が、見送りに来ていた。祖父も、父も、家に残ったのだと、母は言った。"
    narrate "電車が、入ってくる。少年は、乗り込んで、ドアの内側に、立った。母は、手を、振らなかった。ただ、立っていた。"
    narrate "ドアが、閉まる。母の口が、ゆっくり、動いた。声は、ガラスに遮られて、届かなかった。それでも、何と言ったか、わかった気がした。"
    pause 0.6
}

# 車窓の川（番外編13）
h_river_goodbye() {
    narrate "電車は、ほどなく、鉄橋に差しかかった。窓の外に、見慣れた川が、ひろがる。"
    narrate "いつも、岸から見ていた川を、はじめて、上から見た。思ったよりも、細くて、長い。"
    narrate "水は、いつもと、同じ速さで、流れている。川は、少年が出ていくことを、まるで、気にしていないようだった。"
    pause 0.6
}

# 空っぽの部屋（番外編13）
h_last_room_look() {
    narrate "出発の朝、少年は、自分の部屋を、もう一度、見回した。机と、椅子と、カーテンだけが、残っていた。"
    narrate "壁の、ポスターを貼っていた跡が、四角く、白く、浮いている。"
    narrate "そこに、自分が、いたことの跡だった。電気を消すとき、スイッチの音が、いつもより、大きく聞こえた。"
    pause 0.6
}

# 窓際の座席（番外編13）
h_window_seat() {
    narrate "電車の座席は、窓際だった。少年は、額を、ガラスに、そっと、あてた。"
    narrate "見慣れた町並みが、少しずつ、遠ざかる。田んぼが、畑に変わり、畑が、住宅に変わった。"
    narrate "景色が、知らない色になっていく。それは、不安というより、静かな、予感だった。"
    pause 0.5
}

# トンネルの暗がり（番外編13）
h_tunnel_dark() {
    narrate "電車が、長いトンネルに入った。窓の外が、急に、真っ暗になった。"
    narrate "ガラスに、自分の顔が、映る。思っていたより、幼くて、思っていたより、緊張していた。"
    narrate "トンネルを抜けると、光が、一気に、車内に入ってきた。少年は、思わず、目を細めた。そのまぶしさを、忘れないでおこうと、思った。"
    pause 0.5
}

# ひとりの最初の夜（番外編13）
h_first_night_alone() {
    narrate "新しい部屋の、最初の夜。段ボールが、積まれたままの部屋で、少年は、布団を敷いた。"
    narrate "電気を消すと、知らない天井が、暗がりの中に、ぼんやり、浮かぶ。隣の部屋の、生活音が、壁越しに、かすかに聞こえた。"
    narrate "眠れなかった。寝返りを、何度も打ってから、ようやく、静かに、目を閉じた。ここが、これからの、自分の場所だった。"
    pause 0.6
}

# 家への電話（番外編13）
h_call_home() {
    narrate "三日目の夜、少年は、公衆電話の前に、立った。十円玉を、何枚か、握りしめている。"
    narrate "受話器の向こうで、母の声が、「もしもし」と言った。喉が、一瞬、詰まった。"
    kanchi_says "うん、元気。……ご飯、食べてる。"
    narrate "話すことは、それだけだった。受話器を置くと、十円玉は、まだ、二枚、手の中に、残っていた。"
    pause 0.6
}

# 最初の一行（番外編13）
h_new_notebook_page() {
    narrate "夜、少年は、上着の内ポケットから、あの小さなノートを、取り出した。紺色の表紙は、少し、擦れていた。"
    narrate "最初のページは、まだ、白いままだった。鉛筆を、そっと、紙の上に、置く。"
    narrate "何を書くか、決めていなかった。しばらく迷って、ひとことだけ、書いた。「ここは、遠い」。それから、少し足して、「でも、悪くない」。"
    pause 0.6
}

# 思い出す川（番外編13）
h_river_remembered() {
    narrate "ある日の帰り道、少年は、見知らぬ街の川の、橋の上で、足を止めた。濁った水が、ゆっくり、流れている。"
    narrate "故郷の川とは、似ても似つかなかった。それでも、流れていく水の音は、同じだった。"
    narrate "平たい石を、探しそうになって、やめた。かわりに、橋の欄干に、両肘をついて、しばらく、水面を、眺めていた。"
    pause 0.5
}

# ビスケットの缶（番外編13）
art_tin_can() {
    art_enabled || return 0
    local lines=(
        "    ._________."
        "    |_________|"
        "    |  ~ ~ ~  |"
        "    |_________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 缶の蓋を閉じる（番外編13）
h_tin_close() {
    art_tin_can
    narrate "缶の中には、いちばん跳ねた小石と、四つに折った答案と、紺色の小さなノートが、入っていた。"
    narrate "どれも、誰かに見せるためのものではなかった。それでも、確かに、そこに、少年の時間が、仕舞われている。"
    narrate "蓋を閉じる。小さな金属音が、静かな部屋に、ひとつ、響いた。"
    narrate "少年は、やがて、青年になる。そして、ある夏の日、新宿の街角で、ひとりの女性に、呼び止められる。"
    pause 0.8
}

# 開店前のカウンター（番外編14）
i_cover() {
    narrate "朝いちばんの、小さな喫茶店。シャッターを半分だけ上げて、マスターは、カウンターの端から、布巾をかけていった。"
    narrate "窓の外は、まだ薄暗い。通りを歩く人の足音が、ときどき、ガラス越しに、聞こえてくる。"
    narrate "これは、街角の喫茶店で、マスターが見ていた、ささやかな毎日の話。"
    pause 0.6
}

# 豆を挽く音（番外編14）
i_grind_beans() {
    narrate "コーヒー豆をミルに入れて、ハンドルを回す。ごりごり、と低い音が、まだ誰もいない店に、広がった。"
    narrate "挽きたての香りが立つと、マスターは、手を止めて、ほんの少しだけ、目を閉じた。"
    narrate "この匂いが、店のいちばんの看板だと、彼は思っていた。口に出しては、言わないけれど。"
    pause 0.5
}

# サイフォン（番外編14）
art_siphon() {
    art_enabled || return 0
    local lines=(
        "      ___"
        "     (   )"
        "      | |"
        "     _|_|_"
        "    |~~~~~|"
        "    |_____|"
        "      ||"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# サイフォンの湯気（番外編14）
i_siphon() {
    art_siphon
    narrate "ガラスのフラスコの湯が、ゆっくりと、上の球へ昇っていく。泡が、ひとつ、ふたつ、弾けた。"
    narrate "マスターは、木べらで、静かに、粉をなじませる。三十秒。それ以上でも、それ以下でもない。"
    narrate "決まった時間を、決まったとおりに待つこと。それが、彼の仕事の、半分だった。"
    pause 0.5
}

# 黒板のメニュー（番外編14）
art_chalk_menu() {
    art_enabled || return 0
    local lines=(
        "     ____________"
        "    |            |"
        "    |  Menu      |"
        "    |  ~~~~~~    |"
        "    |  ~~~~      |"
        "    |____________|"
        "      ||      ||"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_WHITE}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 黒板のメニュー（番外編14）
i_chalk_menu() {
    art_chalk_menu
    narrate "入口の脇に、小さな黒板を出す。白いチョークで、今日のコーヒーを、一行だけ、書いた。"
    narrate "文字は、少し、右上がり。毎朝、同じ手で書いているのに、同じ文字には、ならなかった。"
    narrate "雨の日は、黒板を、店の中へ入れる。濡れて消えてしまうのが、少し、惜しいから。"
    pause 0.5
}

# 定位置の席（番外編14）
i_regular_seat() {
    narrate "窓際の二番目の席は、いつのまにか、ひとりの常連の、定位置になっていた。"
    narrate "彼が来る時間に合わせて、マスターは、水を注ぐ。何も言わなくても、席は、空けてある。"
    narrate "もしも、その席に、別の誰かが座っていたら。そう考えて、マスターは、ほんの少し、困った顔をした。"
    pause 0.5
}

# 朝刊の向こう側（番外編14）
i_morning_paper() {
    narrate "朝刊を、大きく広げて、顔が見えなくなる客がいる。コーヒーが冷めるまで、新聞は、下ろされない。"
    narrate "マスターは、その新聞の端が、ときどき、小さく揺れるのを、見ていた。"
    narrate "人は、紙の向こうで、いろいろなことを、考えている。"
    pause 0.5
}

# カップを選ぶ（番外編14）
i_cup_choice() {
    narrate "棚には、柄の違うカップが、十ほど、並んでいる。誰にどれを出すかは、決めてあった。"
    narrate "いつも疲れた顔の客には、いちばん厚手のカップ。笑ってばかりの客には、薄くて、軽いカップ。"
    narrate "決めた理由は、誰にも、話したことがない。ただ、外れたことは、あまり、なかった。"
    pause 0.5
}

# 砂糖壺の欠け（番外編14）
i_sugar_jar() {
    narrate "テーブルの砂糖壺は、蓋が、少し欠けている。欠けたところから、ときどき、白い粒が、こぼれる。"
    narrate "拭いても、拭いても、同じ場所に、小さな粒が残った。"
    narrate "マスターは、新しい壺に替えようと、何年も、思っていた。まだ、替えていない。"
    pause 0.5
}

# 窓ガラスの雨粒（番外編14）
i_window_drops() {
    narrate "雨の日の窓ガラスは、外の街を、少しだけ、ぼかす。"
    narrate "雫が、ひとつ、ゆっくり、下へ伝って、別の雫と、くっついた。"
    narrate "客の少ない雨の午後は、マスターにとって、いちばん静かで、好きな時間だった。"
    pause 0.5
}

# 掲示板の貼り紙（番外編14）
i_notice_board() {
    narrate "入口の掲示板には、近所の貼り紙が、重なっている。ピアノ教室の生徒募集。迷い猫の知らせ。"
    narrate "ときどき、古い紙の上に、新しい紙が、貼られる。誰が貼ったのか、マスターは、いちいち、訊かない。"
    narrate "ある日、いちばん下の紙の端が、はがれて、黄色く、丸まっていた。ずいぶん前の、夏祭りの案内だった。"
    pause 0.5
}

# 昼どきの注文（番外編14）
i_lunch_rush() {
    narrate "昼どき。ナポリタンと、トーストと、アイスコーヒーが、ほとんど、同時に、入る。"
    narrate "フライパンの音と、氷の音と、客の話し声が、混ざる。マスターの手は、止まらない。"
    narrate "忙しいのは、嫌いじゃない。ただ、湯気の向こうに、客の顔が、見えなくなるのが、少しだけ、さびしかった。"
    pause 0.5
}

# 午後の静けさ（番外編14）
i_quiet_afternoon() {
    narrate "昼を過ぎると、嘘のように、店は、静かになる。"
    narrate "カップの触れ合う、小さな音。壁の時計の、秒針の音。それだけが、店の中で、動いている。"
    narrate "マスターは、カウンターの内側で、豆の袋を、ひとつ、開けた。開けただけで、また、閉じた。"
    pause 0.5
}

# カウンターを拭く（番外編14）
i_wipe_counter() {
    narrate "カウンターの木目は、長い年月で、少しずつ、色が濃くなった。"
    narrate "毎日、同じ方向に、同じ力で、拭く。拭くたびに、誰かの肘の跡が、薄く、消えていく。"
    narrate "それでも、翌日には、また、新しい跡が、ついた。"
    pause 0.5
}

# 五分遅れの柱時計（番外編14）
i_late_clock() {
    narrate "壁の柱時計は、いつも、五分、遅れている。直しても、またすぐ、遅れる。"
    narrate "客の何人かは、それを知っていて、帰る時間を、五分、足して、考えるらしい。"
    narrate "マスターは、時計を、直さないことにした。五分は、店の、おまけのようなものだから。"
    pause 0.5
}

# トーストの匂い（番外編14）
i_toast_smell() {
    narrate "食パンを、厚めに切って、焼く。バターが、じゅわっと溶けて、匂いが、窓の外まで、流れる。"
    narrate "その匂いに、誘われて、入ってくる客が、いる。看板よりも、よほど、たしかな呼び込みだった。"
    narrate "焼き色は、きつね色。ほんの少し、焦げたところが、好きだという客も、いた。"
    pause 0.5
}

# ノートを広げる学生（番外編14）
i_student_notes() {
    narrate "一杯のコーヒーで、二時間、ノートを広げている学生が、いる。"
    narrate "マスターは、水を、そっと、足す。追加の注文は、求めない。"
    narrate "彼が、窓の外を見て、小さく伸びをするとき、マスターは、自分の若いころを、少しだけ、思い出した。"
    pause 0.5
}

# レジ横の黒電話（番外編14）
i_black_phone() {
    narrate "レジの横の黒電話は、めったに、鳴らない。鳴るのは、予約か、間違い電話か、誰かの家族からか。"
    narrate "その日、電話は、昼前に、一度だけ、鳴った。「待ち合わせの人は、いませんか」という、問い合わせだった。"
    narrate "マスターは、店内を、ゆっくり、見渡して、受話器に、答えた。「いらっしゃいますよ」と。"
    pause 0.5
}

# 注文を間違えた日（番外編14）
i_wrong_order() {
    narrate "ミルクティーを頼まれて、コーヒーを出してしまった。気づいたのは、客が、ひと口、飲んだあとだった。"
    narrate "謝ると、客は、首を振って、笑った。「たまには、違うのも、いいですよ」"
    narrate "それでも、マスターは、その日の帰り道、ずっと、そのことを、考えていた。"
    pause 0.5
}

# 道を尋ねた青年（番外編14）
i_first_pair() {
    narrate "夕方、道を尋ねて入ってきた青年が、いた。地図を、片手に、少し、困った顔をして。"
    narrate "そのすぐあとに、大きな声で、笑いながら、女の人が、入ってきた。"
    narrate "ふたりは、初めて会ったとは、思えないほど、自然に、同じテーブルに、座った。マスターは、水を、ふたつ、置いた。"
    pause 0.6
}

# 傘立ての一本（番外編14）
i_umbrella_stand() {
    narrate "傘立ての底に、一本だけ、持ち主の来ない傘が、残っていた。"
    narrate "取りに来ないまま、季節が、ひとつ、過ぎた。マスターは、それを、捨てずに、奥へ、しまった。"
    narrate "いつか、取りに来る。そう、決めたわけでもないのに、傘は、乾いたまま、そこに、あった。"
    pause 0.5
}

# エプロンのポケット（番外編14）
i_apron_pocket() {
    narrate "エプロンのポケットには、いつも、小さな鉛筆と、メモが、入っている。"
    narrate "客の好みを、ときどき、書きとめる。「砂糖なし」「熱め」「ミルクは後で」。"
    narrate "メモは、ひと月で、くしゃくしゃになる。それでも、捨てるのは、いつも、最後にした。"
    pause 0.5
}

# 氷の音（番外編14）
i_ice_sound() {
    narrate "夏の午後、グラスの氷が、からん、と鳴った。"
    narrate "それだけで、店の中の空気が、少し、涼しくなる気がした。"
    narrate "マスターは、氷を、手で、砕く。砕けるときの、小さな音が、好きだった。"
    pause 0.5
}

# 扇風機の首ふり（番外編14）
i_fan_turn() {
    narrate "古い扇風機が、ゆっくり、首を振っている。風が、右から、左へ、流れていく。"
    narrate "風が、新聞の端を、ぱたぱたと、めくる。客は、気づかないふりをして、押さえた。"
    narrate "その何気ない仕草を、マスターは、毎日、同じように、見ていた。"
    pause 0.5
}

# 西日の入る席（番外編14）
i_west_sun() {
    narrate "午後になると、いちばん奥の席にだけ、西日が、差し込む。"
    narrate "その席に座る客は、決まって、少し、眩しそうに、目を細める。"
    narrate "ブラインドを、下ろしましょうか、と訊く。たいていは、「このままで」と、返ってくる。眩しいのも、悪くないらしい。"
    pause 0.5
}

# メニューを見つめる青年（番外編14）
i_menu_stare() {
    narrate "メニューを、長いこと、見つめている青年が、いた。決めかねているのではないらしい。"
    narrate "何度も、同じ行を、読み返している。まるで、そこに、誰かの名前でも、書いてあるように。"
    narrate "マスターは、ゆっくり、水を注ぎに行った。「決まりました？」と訊くには、まだ、早い気がして。"
    pause 0.5
}

# 笑い声のテーブル（番外編14）
i_laugh_table() {
    narrate "窓際のテーブルから、笑い声が、聞こえる。ひとりの声が、もうひとりの声を、押し上げるように。"
    narrate "つられて、隣の客が、顔を上げる。店の空気が、ほんの少し、明るくなる。"
    narrate "笑い声のある日は、レジの釣り銭も、不思議と、数え間違えない。マスターは、そう思っていた。"
    pause 0.5
}

# 訊かないことにしている（番外編14）
i_never_ask() {
    narrate "客が、どこから来たのか。誰を、待っているのか。マスターは、訊かないことにしている。"
    narrate "訊かなくても、カップの持ち方や、椅子の引き方で、だいたい、わかる。"
    inner_voice "わからないことは、わからないままに、しておく。それも、この店の、決まりのひとつだ。"
    pause 0.5
}

# おまけのクッキー（番外編14）
i_extra_cookie() {
    narrate "コーヒーのソーサーに、小さなクッキーを、ひとつ、添えた。メニューには、書いていない。"
    narrate "泣いたあとのような目をしている客にだけ、出すことにしている。"
    narrate "客は、気づいても、何も言わず、ゆっくりと、かじった。それで、よかった。"
    pause 0.5
}

# 閉店の札（番外編14）
art_closed_plate() {
    art_enabled || return 0
    local lines=(
        "       ||"
        "    ___||___"
        "   | CLOSED |"
        "   |________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 閉店の札（番外編14）
i_closed_plate() {
    art_closed_plate
    narrate "夕方六時。入口の札を、「営業中」から、「準備中」へ、裏返す。"
    narrate "カタン、と小さな音。外の世界と、店の中の世界が、そこで、ひとつ、区切られる。"
    narrate "ドアの向こうの足音は、まだ、続いていた。マスターは、しばらく、札の裏表を、見比べていた。"
    pause 0.5
}

# 椅子を上げる（番外編14）
i_chairs_up() {
    narrate "テーブルの上に、椅子を、逆さに、上げていく。四本の脚が、空を向いて、並ぶ。"
    narrate "上げ終わると、店は、急に、広く見えた。昼間の話し声が、床に、薄く、残っている気がした。"
    narrate "ひとつだけ、窓際の椅子を、上げずに、そのままにした。理由は、特になかった。"
    pause 0.5
}

# 皿を洗う音（番外編14）
i_dishes() {
    narrate "水の音と、陶器の触れ合う音。夜の店の、いちばん、落ち着く時間だった。"
    narrate "ひとつずつ、泡を流して、布巾で、拭く。縁の欠けたカップを、手に取って、少し、見つめた。"
    narrate "欠けは、いつ、できたのだろう。思い出せない。思い出せないことが、増えた。"
    pause 0.5
}

# 低く流れるラジオ（番外編14）
i_radio_jazz() {
    narrate "閉店後の店で、ラジオだけが、低く鳴っている。ジャズの、古い曲。"
    narrate "曲の名前は、知らない。ただ、昔から、この時間には、この音がある。"
    narrate "音量を、ほんの少し、絞った。遠くで、誰かが、ひとり言を言っているくらいの、大きさに。"
    pause 0.5
}

# 帳簿の余白（番外編14）
i_ledger() {
    narrate "小さなノートに、今日の売り上げを、書く。ブレンドが、四十杯。トーストが、十二枚。"
    narrate "数字は、正直だった。笑っていた客も、黙っていた客も、同じ一杯に、数えられる。"
    narrate "数字に入らないものは、余白に、小さく、鉛筆で、書く。「窓際、雨」とか、「新しい客、青年」とか。"
    pause 0.5
}

# 急に冷えた朝（番外編14）
i_cold_morning() {
    narrate "ある朝、急に、息が、白くなった。ドアを開けると、冷たい空気が、店に、流れ込んだ。"
    narrate "最初の客は、マフラーに、顔をうずめて、入ってきた。「寒いですね」と、それだけ言って、席に着く。"
    narrate "マスターは、いつもより、少しだけ、熱いコーヒーを、淹れた。"
    pause 0.5
}

# 壁のフック（番外編14）
i_coat_hooks() {
    narrate "入口の壁に、フックが、五つ。冬になると、コートや、マフラーが、順番に、かかる。"
    narrate "いちばん端のフックには、いつも、同じ、紺色のマフラーが、かかっていた。"
    narrate "持ち主の顔は、はっきり、思い出せない。ただ、そのマフラーが、かかっているだけで、店が、少し、あたたまる気がした。"
    pause 0.5
}

# 湯気の向こうの横顔（番外編14）
i_steam_profile() {
    narrate "カップの湯気の向こうに、客の横顔が、ぼんやり、見える。"
    narrate "笑っているのか、泣いているのか、湯気が、ちょうど、隠してくれる。"
    narrate "マスターは、そういう席を、わざと、ひとつ、窓際に、残してある。"
    pause 0.5
}

# 忘れ物の手袋（番外編14）
i_lost_glove() {
    narrate "片方だけの手袋が、テーブルの下に、落ちていた。小さな、赤い手袋。"
    narrate "拾って、カウンターの端に、置いておく。誰かが、取りに来るかもしれない。"
    narrate "三日経っても、現れなかった。四日目に、マスターは、手袋を、棚の、いちばん見えるところへ、移した。"
    pause 0.5
}

# 新しいカップ（番外編14）
i_new_cups() {
    narrate "春、問屋から、新しいカップが、届いた。真っ白な、縁の薄い、軽い器。"
    narrate "古いカップと、並べてみる。新しいほうが、きれいなのは、わかっている。それでも、手が、古いほうへ、伸びた。"
    narrate "ふたつ、使い分けることにした。新しいカップは、新しい客のために。"
    pause 0.5
}

# ひとりで来る女の子（番外編14）
i_alone_girl() {
    narrate "ある日から、同じ女の子が、ひとりで、来るようになった。窓際の、同じ席。"
    narrate "注文は、いつも、同じ。砂糖を、ひとつだけ入れて、ゆっくり、かきまぜる。"
    narrate "彼女は、ドアのほうを、ときどき、振り返る。誰かが、来るのを、待っているのか。それとも、来ないことを、確かめているのか。"
    pause 0.6
}

# 来なくなった席（番外編14）
i_empty_seat() {
    narrate "女の子は、ある日を境に、来なくなった。窓際の席は、また、空いた。"
    narrate "水を、置く。コースターを、置く。マスターは、いつもの動作を、ひとつも、省かなかった。"
    narrate "誰も座っていない席に、午後の光が、静かに、積もった。"
    inner_voice "また、来るかもしれない。来なくても、席は、ここにある。"
    pause 0.6
}

# 壁の絵葉書（番外編14）
i_postcard_wall() {
    narrate "壁に、一枚だけ、絵葉書が、貼ってある。海の写真。差出人の名前は、読めないほど、小さい。"
    narrate "誰かが、旅先から、マスターに宛てて、書いたものだ。短い言葉が、ひとつだけ。"
    narrate "「ごちそうさまでした」。それだけの言葉を、マスターは、毎朝、一度は、見る。"
    pause 0.5
}

# 店先の落ち葉（番外編14）
i_fallen_leaves() {
    narrate "店の前に、落ち葉が、積もる。掃いても、掃いても、風が、また、運んでくる。"
    narrate "箒を、ゆっくり、動かす。乾いた音が、朝の通りに、小さく、響いた。"
    narrate "掃き終えたあとの、少しだけ、きれいになった地面を、マスターは、しばらく、眺めた。"
    pause 0.5
}

# 釣り銭の小銭（番外編14）
i_coins() {
    narrate "釣り銭を、渡すとき、客の手のひらに、小銭を、そっと、置く。"
    narrate "冷たい硬貨と、あたたかい手。それが、ふれあう、一瞬が、好きだった。"
    narrate "十円玉が、足りなくなる日が、ときどき、ある。そんな日は、なぜか、客が、多い。"
    pause 0.5
}

# ラストオーダー（番外編14）
i_last_order() {
    narrate "閉店の三十分前。マスターは、ラストオーダーを、訊きに、回る。"
    narrate "ほとんどの客は、首を振る。けれど、ひとりだけ、「もう一杯」と、小さく、答えた。"
    narrate "もう少し、ここにいたい。そういう顔を、していた。マスターは、頷いて、豆を、挽き直した。"
    pause 0.5
}

# へこんだ注ぎ口（番外編14）
i_milk_pitcher() {
    narrate "銀色の小さなミルクピッチャーは、注ぎ口が、少し、へこんでいる。"
    narrate "そこから注ぐと、ミルクは、ほんの少し、斜めに、落ちる。"
    narrate "直そうと思えば、直せる。けれど、へこんだ口から、注ぐ音が、店の、音のひとつに、なっていた。"
    pause 0.5
}

# 若いころの自分（番外編14）
i_young_self() {
    narrate "客の青年が、慌てて、カップを倒した。マスターは、布巾を持って、静かに、近づく。"
    narrate "「すみません」と、頭を下げる顔が、昔の自分に、少し、似ていた。"
    narrate "大丈夫ですよ、と答えながら、床を拭いた。拭きながら、遠い日の、ひとつの失敗を、思い出していた。"
    pause 0.5
}

# 春の風がドアを押す（番外編14）
i_spring_door() {
    narrate "春の風が、ドアを、少しだけ、押し開けた。ベルが、ちりん、と鳴る。"
    narrate "誰も、入ってこない。ただ、風が、花びらを、ひとひら、床に、落として、去っていった。"
    narrate "マスターは、その花びらを、掃かずに、一日、そのままに、しておいた。"
    pause 0.5
}

# ドアベルの音（番外編14）
i_door_bell() {
    narrate "ドアベルは、客ごとに、少しずつ、違う音で、鳴る。勢いよく開ければ、高く。そっと開ければ、低く。"
    narrate "マスターは、音だけで、誰が、来たか、わかるようになった。"
    narrate "その日、聞いたことのない、控えめな音が、ひとつ、鳴った。新しい客だった。"
    pause 0.5
}

# いつもの一杯（番外編14）
i_usual_coffee() {
    narrate "「いつもの」で、通じる客が、何人か、いる。名前を、知らなくても、一杯は、決まっている。"
    narrate "それは、不思議な、つながりだった。名前より、注文のほうが、先に、覚えられる。"
    inner_voice "誰の名前も、知らない。けれど、誰の「いつもの」も、忘れたことはない。"
    pause 0.5
}

# 灯りを落とす（番外編14）
i_last_light() {
    narrate "最後に、レジの上の、小さなランプだけを、残して、他の灯りを、消した。"
    narrate "店は、暗がりの中に、静かに、溶けていく。カウンターの木目だけが、ぼんやり、光っている。"
    narrate "明日も、豆を挽く。同じ手で。同じ時刻に。そう思って、マスターは、ランプを、消した。"
    silence 3
    pause 0.8
}

# 日誌の表紙（番外編15）
j_cover() {
    narrate "駅員室の、いちばん下の引き出しに、黒い表紙の、日誌が、しまってある。"
    narrate "その日の天気と、遅れた列車と、忘れ物。決まった欄に、決まった字で、書き込んでいく。"
    narrate "これは、ある駅の、ひとりの駅員が、書き残していた、日誌の話。"
    pause 0.6
}

# 始発前の点検（番外編15）
j_first_check() {
    narrate "始発の三十分前。駅員は、懐中電灯を持って、ホームの端から端まで、歩く。"
    narrate "ブロックの欠け。ベンチの緩み。屋根の雨漏り。小さな異変を、ひとつずつ、見つけていく。"
    narrate "日誌の最初の行には、いつも、同じ言葉を、書いた。「異常なし」。それが、いちばん、うれしい言葉だった。"
    pause 0.5
}

# ホームの灯り（番外編15）
art_station_lamp() {
    art_enabled || return 0
    local lines=(
        "      .-."
        "     ( o )"
        "      '-'"
        "       |"
        "       |"
        "      _|_"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ちらつくホームの灯り（番外編15）
j_lamp_check() {
    art_station_lamp
    narrate "夜明け前、ホームの灯りが、ひとつだけ、ちらついていた。"
    narrate "梯子を立てて、電球を、替える。新しい光が、ぱっと、ホームを、白く照らした。"
    narrate "日誌には、「電球交換、一」と、書いた。一行で終わる、小さな仕事だった。"
    pause 0.5
}

# 朝露のレール（番外編15）
j_dew_rails() {
    narrate "夜の間に降りた露が、レールの上で、細かく、光っていた。"
    narrate "最初の列車が、通ると、その光は、一瞬で、消える。"
    narrate "駅員は、毎朝、その光を、少しだけ、見てから、日誌を、書き始める。光のことは、日誌には、書かない。"
    pause 0.5
}

# 笛の音（番外編15）
j_whistle() {
    narrate "出発の合図の笛を、一度、鋭く、吹く。短く、高く。"
    narrate "ホームの空気が、ぴんと、張る。ドアが、閉まる。列車が、ゆっくり、動き出す。"
    narrate "笛を吹くたびに、駅員は、少しだけ、息を、止める。毎日、同じ、緊張が、ある。"
    pause 0.5
}

# 改札機（番外編15）
art_ticket_gate() {
    art_enabled || return 0
    local lines=(
        "     ______    ______"
        "    |      |  |      |"
        "    | -->  |  | -->  |"
        "    |______|  |______|"
        "     ||  ||    ||  ||"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_CYAN}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 改札機の回転（番外編15）
j_gate_rotation() {
    art_ticket_gate
    narrate "改札の、回転する、小さな音。人は、ひとりずつ、通り抜けていく。"
    narrate "駅員は、窓口から、その音を、数えるともなく、聞いている。"
    narrate "たくさんの足音の中から、急いでいるもの、迷っているもの、帰りたくないものを、聞き分けられる気がした。"
    pause 0.5
}

# 放送の原稿（番外編15）
j_announce_script() {
    narrate "駅の放送の原稿は、何年も、同じ文面だ。「白線の内側まで、お下がりください」。"
    narrate "それでも、読むたびに、声の調子は、少しずつ、違った。"
    narrate "朝は、はっきりと。夕方は、やわらかく。夜は、静かに。誰も、気づかないくらいの違いで。"
    pause 0.5
}

# 遺失物の傘（番外編15）
art_lost_umbrella_rack() {
    art_enabled || return 0
    local lines=(
        "     ?    ?    ?    ?"
        "     |    |    |    |"
        "     |    |    |    |"
        "   [__ lost and found __]"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 遺失物の台帳（番外編15）
j_lost_umbrella() {
    art_lost_umbrella_rack
    narrate "遺失物の棚には、傘が、十本近く、並んでいる。持ち主を、待つ傘たちだ。"
    narrate "台帳には、日付と、特徴と、拾った場所を、書く。「紺、長傘、柄に白いテープ」。"
    narrate "取りに来る人は、いつも、少し、恥ずかしそうに、笑った。それが、うれしくて、駅員は、傘を、丁寧に、畳んで、しまっていた。"
    pause 0.5
}

# 時刻表の貼り替え（番外編15）
j_timetable_swap() {
    narrate "ダイヤ改正の日。壁の時刻表を、古い紙から、新しい紙に、貼り替える。"
    narrate "数字が、ほんの少し、変わる。三分早く。二分遅く。たった、それだけで、誰かの朝の習慣が、変わる。"
    narrate "貼り終えて、少し離れて、眺めた。紙の端が、まっすぐ、揃っているのを、確かめて、日誌を、閉じた。"
    pause 0.5
}

# 足音を聞き分ける（番外編15）
j_footstep_ear() {
    narrate "朝の通勤の時間、階段を、降りてくる足音には、それぞれの、速さがある。"
    narrate "定期入れを、取り出す音。靴底の、こつん、という響き。ひとつ、ひとつが、違う。"
    narrate "駅員は、顔を見なくても、毎日、同じ時間の、同じ足音の人を、おぼえていた。名前は、知らないままで。"
    pause 0.5
}

# 切符を握る子ども（番外編15）
j_child_ticket() {
    narrate "小さな男の子が、切符を、両手で、握りしめて、改札に、やってきた。"
    narrate "背伸びをして、機械に、差し込む。かちゃん、と音がして、切符が、出てくる。"
    narrate "男の子は、誇らしげに、母親の顔を、見上げた。駅員は、窓口の中で、目を細めた。日誌には、書かなかった。"
    pause 0.5
}

# ひとつの荷物を二人で（番外編15）
j_shared_bag() {
    narrate "大きな紙袋を、ふたりで、持って、階段を、降りてくる人たちが、いた。"
    narrate "ひとりが、持ち手の、片側を。もうひとりが、反対側を。足並みが、少しずつ、揃っていく。"
    narrate "階段の途中で、ふたりは、立ち止まって、笑った。何が、おかしかったのかは、わからない。ただ、よい光景だった。"
    pause 0.5
}

# 三つのチャイム（番外編15）
j_chime() {
    narrate "構内放送の前に、短い、チャイムが、鳴る。三つの音が、ゆっくり、下がっていく。"
    narrate "誰も、その音の、並びを、気にしない。それでも、駅員は、毎日、その音を、聞いて、仕事を、始める。"
    narrate "チャイムは、朝の合図でもあり、一日の、区切りでもあった。"
    pause 0.5
}

# 正午のベンチ（番外編15）
j_noon_bench() {
    narrate "正午のホームは、少し、人が、少ない。ベンチに、パンを、食べる人が、座っている。"
    narrate "鳩が、足元に、集まってくる。パンくずが、ほんの少し、落ちた。"
    narrate "のんびりした時間だった。駅員は、日誌に、「静か」と、一言、書いた。"
    pause 0.5
}

# 清掃のカート（番外編15）
j_cleaning_cart() {
    narrate "清掃のおじさんが、カートを、押して、ホームを、ゆっくり、通る。"
    narrate "空き缶と、紙くずと、風に飛ばされた、チラシ。ひとつずつ、拾っていく。"
    narrate "駅が、毎朝、きれいなのは、この人の、おかげだと、駅員は、思っている。日誌に、名前を、書いてもいいか、まだ、迷っている。"
    pause 0.5
}

# 自販機の補充（番外編15）
j_vending_refill() {
    narrate "自販機の、補充の人が、来た。冷たい缶と、温かい缶を、入れ替える。"
    narrate "季節が変わると、缶の並びが、変わる。夏は、冷たいものが、前に。冬は、温かいものが、前に。"
    narrate "ほんの少しの、並びの違いで、季節が、駅に、来たことを、知る。"
    pause 0.5
}

# いつもの二人連れ（番外編15）
j_pair_regular() {
    narrate "いつ頃からか、同じ時間に、同じホームに、並んで立つ、ふたり連れが、いた。"
    narrate "ひとりは、よく、笑う。もうひとりは、その笑い声に、少し、遅れて、笑う。"
    narrate "名前も、行き先も、知らない。それでも、駅員は、そのふたりが、改札を、通る音を、毎日、聞き分けていた。"
    pause 0.6
}

# ひとりで降りる青年（番外編15）
j_man_alone() {
    narrate "終電近く、ひとりで、改札を、通る青年が、いた。肩に、鞄を、斜めに、かけて。"
    narrate "切符を、渡すとき、少しだけ、頭を、下げた。それだけで、疲れているのが、わかった。"
    narrate "駅員は、「お疲れさまです」と、小さく、声をかけた。青年は、驚いたように、顔を上げて、微笑んだ。"
    pause 0.5
}

# 階段を駆け上がる音（番外編15）
j_stair_run() {
    narrate "発車間際、階段を、駆け上がってくる、足音が、聞こえた。"
    narrate "息を切らして、ホームに、飛び込む。ドアが、ぎりぎりで、閉まった。"
    narrate "間に合った人の、うれしそうな顔と、間に合わなかった人の、ぼんやりした顔を、駅員は、同じくらい、よく、覚えている。"
    pause 0.5
}

# 最終列車の車内点検（番外編15）
j_last_car_check() {
    narrate "最終列車が、ホームに、入る。乗客が、すべて、降りたあと、車内を、見回る。"
    narrate "網棚の、紙袋。座席の、新聞。窓際の、缶コーヒー。ときどき、誰かの、小さな、忘れ物。"
    narrate "ひとつも、見つからない夜は、少し、さびしい。忘れ物は、誰かが、そこにいた、証しなのだ。"
    pause 0.5
}

# 夜の見回り（番外編15）
j_night_round() {
    narrate "終電のあと、ホームの灯りを、半分だけ、落とす。"
    narrate "誰もいない駅は、昼とは、別の場所に、見える。静かで、広くて、少し、息をひそめている。"
    narrate "駅員は、足音を、立てないように、歩く。この時間の駅を、起こしたくなかった。"
    pause 0.5
}

# 線路脇の猫（番外編15）
j_stray_cat() {
    narrate "線路脇の、草むらに、白い猫が、いるのを、見つけた。"
    narrate "電車が、来るたびに、すっと、姿を、隠す。通り過ぎると、また、出てくる。"
    narrate "駅員は、日誌の余白に、「猫、一」と、鉛筆で、書いた。業務とは、関係ない。けれど、消さなかった。"
    pause 0.5
}

# 雨のホーム（番外編15）
j_rain_platform() {
    narrate "雨の日の、ホームには、傘の、水滴の音が、増える。"
    narrate "乗客の靴の先が、濡れて、黒く光っている。電車の窓は、曇る。"
    narrate "そんな日は、駅員の声も、少し、小さくなる。雨に、溶けるように、アナウンスを、読む。"
    pause 0.5
}

# 濡れた床の注意札（番外編15）
j_wet_floor() {
    narrate "階段に、「足元注意」の札を、置いた。雨で、濡れた床は、思ったより、滑る。"
    narrate "傘を、閉じる人。傘を、持ち直す人。その全員に、「お気をつけて」と、声をかけた。"
    narrate "誰も、転ばない日は、それだけで、日誌の、いい日になる。"
    pause 0.5
}

# 雪の日の運行表（番外編15）
j_snow_table() {
    narrate "朝から、雪が、降っていた。運行表の、数字が、ひとつずつ、赤く、書き換えられていく。"
    narrate "遅延。遅延。運転見合わせ。待つ人の、息が、白く、重なる。"
    narrate "駅員は、何度も、頭を下げた。雪は、誰のせいでもない。それでも、頭を下げることが、仕事だった。"
    pause 0.5
}

# 駅員室の湯のみ（番外編15）
j_cup_shelf() {
    narrate "駅員室の棚には、湯のみが、六つ、並んでいる。それぞれ、持ち主が、決まっている。"
    narrate "誰かが、休みの日は、その湯のみだけ、棚の上で、静かに、伏せられている。"
    narrate "戻ってきた日に、湯のみが、起こされる。それが、駅員室の、ささやかな、「おかえり」だった。"
    pause 0.5
}

# 魔法瓶のお茶（番外編15）
j_thermos() {
    narrate "先輩の、緑色の魔法瓶には、いつも、熱い、番茶が、入っている。"
    narrate "寒い夜、「飲むか」と、短く、言って、蓋に、注いでくれる。"
    narrate "湯気が、鼻先に、ふわり、広がった。ありがとうございます、と言うまで、少し、時間が、かかった。"
    pause 0.5
}

# かじかむ手（番外編15）
j_cold_hands() {
    narrate "冬の夜、ホームで、笛を持つ手は、かじかんで、感覚が、薄くなる。"
    narrate "手袋を、はめると、笛の、細かい動きが、できない。だから、素手で、吹く。"
    narrate "指の先が、赤くなる。それでも、日誌の字は、まっすぐに、書けた。手の寒さが、字を、きちんと、させるのだ。"
    pause 0.5
}

# 構内に舞う花びら（番外編15）
j_petals() {
    narrate "春、駅の外の桜が、風に、乗って、ホームに、舞い込んでくる。"
    narrate "白い花びらが、レールの上に、ふわりと、落ちる。列車が、通り過ぎると、また、空へ、舞い上がる。"
    narrate "掃除の手を、止めて、駅員は、しばらく、見ていた。春は、毎年、同じように、来る。それが、少し、ありがたかった。"
    pause 0.5
}

# 新人の初日（番外編15）
j_new_staff() {
    narrate "春、新しい駅員が、ひとり、入ってきた。制服の袖が、まだ、長い。"
    narrate "笛の吹き方を、教える。深く、息を吸って、短く、強く。最初の音は、かすれた。"
    narrate "「大丈夫、最初は、みんな、そうだ」と、言った。自分も、同じだったことを、思い出して。"
    pause 0.5
}

# 先輩の一言（番外編15）
j_senior_advice() {
    narrate "「駅員は、見ているだけでいいんだ」と、先輩が、言った。"
    narrate "意味が、よく、わからなかった。見ているだけで、何が、できるのかと。"
    inner_voice "何年か経って、ようやく、わかった。見ているだけで、守れるものが、あるのだと。"
    pause 0.5
}

# 日誌のペン（番外編15）
j_logbook_pen() {
    narrate "日誌には、決まった、黒のボールペンを、使う。何度か、替えたが、同じ型。"
    narrate "インクが、薄くなってきたら、替えどき。文字が、読みにくくなる前に、替える。"
    narrate "後から、読み返す人が、いるかもしれない。いなくても、いい。ただ、きちんと、書いておきたかった。"
    pause 0.5
}

# 夏のホームの陽炎（番外編15）
j_heat_haze() {
    narrate "夏の昼、ホームの先の、レールの上に、陽炎が、揺れている。"
    narrate "遠くの景色が、水に映ったように、ゆがむ。電車が、その中から、ゆっくり、現れる。"
    narrate "駅員は、帽子の庇を、少し、下げた。汗が、首筋を、伝っていく。夏は、駅員にとって、長い、季節だった。"
    pause 0.5
}

# ホームの打ち水（番外編15）
j_water_sprinkle() {
    narrate "夕方、ホームの、端に、水を、撒く。柄杓で、ひとすくい、ふたすくい。"
    narrate "乾いた、コンクリートが、濃い色に、変わる。涼しい風が、ほんの少し、起こる。"
    narrate "待っている人たちが、ほっと、した顔になる。駅員の、小さな、夏の仕事だった。"
    pause 0.5
}

# 待合室の扇風機（番外編15）
j_station_fan() {
    narrate "待合室の、古い扇風機は、音が、大きい。それでも、夏は、手放せない。"
    narrate "老婦人が、扇風機の前に、座って、目を閉じていた。風が、白い髪を、ゆっくり、揺らす。"
    narrate "駅員は、窓口から、その姿を、見て、扇風機の、音を、少し、いとおしく、思った。"
    pause 0.5
}

# 駅前の蝉の声（番外編15）
j_cicada_voice() {
    narrate "駅前の、街路樹から、蝉の声が、降ってくる。"
    narrate "電車の音も、人の声も、その中に、飲み込まれていく。"
    narrate "夕方、蝉の声が、ふっと、途切れる瞬間が、ある。そのあとの、静けさを、駅員は、好きだった。"
    pause 0.5
}

# 花火大会の夜（番外編15）
j_fireworks_night() {
    narrate "花火大会の夜。駅は、浴衣の人たちで、いっぱいになった。"
    narrate "下駄の音。うちわの風。誰かが、笑う声。ホームの、誘導に、駅員は、何度も、頭を下げた。"
    narrate "空に、遠くで、花火が、ひとつ、咲く。音が、少し、遅れて、届く。ほんの一瞬、全員が、同じほうを、向いた。"
    pause 0.5
}

# 挟んだ一枚の葉（番外編15）
j_fall_leaf() {
    narrate "秋、線路の上に、落ち葉が、積もる。滑りやすいので、徐行になる。"
    narrate "駅員は、箒で、ホームの端を、掃く。赤い葉と、黄色い葉が、混じって、足元に、集まる。"
    narrate "ひと葉、拾って、日誌の間に、挟んだ。栞のように。誰にも、見せない。"
    pause 0.5
}

# 台風の運転見合わせ（番外編15）
j_typhoon_stop() {
    narrate "台風の日。運転見合わせの、貼り紙を、改札に、貼る。"
    narrate "風の音が、屋根を、叩く。待合室に、人が、増えていく。"
    narrate "「いつ、動きますか」と、何度も、訊かれた。「わかりません」と、答えるたびに、胸の奥が、少し、痛んだ。"
    pause 0.5
}

# 待つ人たちの沈黙（番外編15）
j_waiting_silence() {
    narrate "運転見合わせの、待合室は、不思議なほど、静かだった。"
    narrate "誰も、声を、荒げない。それぞれが、窓の外の、雨を、見ている。"
    narrate "待つことの、重さと、やさしさを、駅員は、そこで、同時に、見た気がした。"
    pause 0.5
}

# 落とされた封筒（番外編15）
j_dropped_envelope() {
    narrate "ホームの、ベンチの下に、白い封筒が、落ちていた。宛名は、書いてある。切手も、貼ってある。"
    narrate "投函する前だったのだろうか。それとも、投函するのを、迷っていたのだろうか。"
    narrate "封筒は、遺失物の引き出しに、しまった。宛名の字が、とても、ていねいだった。"
    narrate "三日後、持ち主が、取りに来た。「出せなかったんです」と、恥ずかしそうに、言った。"
    pause 0.5
}

# ホームの赤いポスト（番外編15）
j_platform_post() {
    narrate "ホームの端に、赤い、小さなポストが、ある。使う人は、少ない。"
    narrate "それでも、毎日、集荷の人が、来る。中身は、たいてい、数通。"
    narrate "宛先に、届くまでの道を、駅員は、少し、想像した。駅は、手紙の、始発駅でもあるのだ。"
    pause 0.5
}

# 見送りの手（番外編15）
j_wave_goodbye() {
    narrate "ホームの端で、手を振る人が、いる。列車の窓から、手を振り返す人が、いる。"
    narrate "窓が、遠ざかっていく。手の大きさが、少しずつ、小さくなる。"
    narrate "列車が、見えなくなっても、手は、しばらく、下りない。駅員は、目をそらして、レールを、確認する、ふりをした。"
    pause 0.5
}

# 帰ってきた人の顔（番外編15）
j_returning_face() {
    narrate "出ていく人の、顔は、いろいろだ。けれど、帰ってきた人の顔は、不思議と、同じように、見える。"
    narrate "ほっとした、少し、疲れた、でも、どこか、やわらかい顔。"
    narrate "改札を、通り抜けるとき、小さく、息を吐く。「ただいま」と、誰にともなく、言うように。"
    pause 0.5
}

# 待ち合わせの柱（番外編15）
j_meeting_pillar() {
    narrate "改札の前の、太い柱の前は、待ち合わせの、場所だ。"
    narrate "同じ人が、同じ柱に、寄りかかって、同じ方向を、見ている。やがて、誰かが、駆けてくる。"
    narrate "その瞬間の、顔を、駅員は、よく、見る。誰かを待つ顔は、待たれる人に、見せる顔とは、少し、違うのだ。"
    pause 0.5
}

# 霜の朝（番外編15）
j_morning_frost() {
    narrate "霜の降りた朝、ホームの、屋根の端が、白く、光っていた。"
    narrate "息を吸うと、鼻の奥が、つんと、痛い。遠くで、始発の、音が、聞こえる。"
    narrate "日誌に、「霜」と、一言、書いた。それだけで、その朝の、すべてが、伝わる気がした。"
    pause 0.5
}

# 日誌（番外編15）
art_logbook() {
    art_enabled || return 0
    local lines=(
        "     ______________"
        "    |  LOG BOOK    |"
        "    |  ----------  |"
        "    |  ----------  |"
        "    |  ______      |"
        "    |______________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 書けなかった欄（番外編15）
j_blank_column() {
    art_logbook
    narrate "日誌の、「特記事項」の欄を、その日、駅員は、空白のまま、残した。"
    narrate "書くべきことは、あった。ふたり連れのうちの、ひとりを、見送ったあとの、ホーム。"
    narrate "事実だけを、書けば、「乗客一名、降車せず」。それでは、足りない気がして、ペンを、置いた。"
    silence 3
    pause 0.6
}

# 青に変わる信号（番外編15）
j_signal_green() {
    narrate "ホームの端の、信号が、赤から、青に、変わる。"
    narrate "その、ほんの一瞬、駅全体が、息を、吸い込むような気が、した。"
    narrate "列車が、ゆっくり、動き始める。駅員は、敬礼する。誰に見られなくても、毎回、同じように。"
    pause 0.5
}

# 今日の締め（番外編15）
j_daily_close() {
    narrate "夜、日誌の最後に、署名をする。名前を、書いて、日付を、書いて、判を押す。"
    narrate "ほとんど、同じ一日の、繰り返し。けれど、ひとつとして、同じ日は、ない。"
    inner_voice "ページを閉じる。黒い表紙が、手のひらに、やわらかく、馴染んだ。"
    pause 0.5
}

# 明日の始発（番外編15）
j_final() {
    narrate "最後に、時刻表を、もう一度、確認する。明日の、始発は、五時、十二分。"
    narrate "ホームの灯りが、ひとつずつ、消えていく。消える前に、もう一度だけ、ホームを、振り返った。"
    narrate "誰もいない駅の、静けさ。それは、明日の、にぎわいの、前の、息継ぎのようだった。駅員は、鍵を、かけて、帰っていった。"
    silence 3
    pause 0.8
}

# 白い一枚（番外編16）
k_cover() {
    narrate "ここに、一枚の葉書がある。まだ、何も書かれていない、白い面を、上に向けて。"
    narrate "これから、この一枚が、ある手から、ある手へ、旅をする。"
    narrate "誰かの言葉を、運ぶために。"
    pause 0.6
}

# 文房具店の棚（番外編16）
k_stationery_shelf() {
    narrate "小さな文房具店の、低い棚に、葉書の束が、立てかけてある。"
    narrate "いちばん手前の一枚だけが、少し、日に焼けていた。"
    narrate "それを選ぶ人は、あまりいない。けれど、その日は、選ばれた。"
    pause 0.5
}

# 紙の手ざわり（番外編16）
k_paper_feel() {
    narrate "指先で、葉書の縁を、なぞる。少しざらりとして、でも、角は、きちんと立っている。"
    narrate "この紙の上なら、気持ちを、こぼさずに置ける気がした。"
    pause 0.5
}

# ペンを選ぶ（番外編16）
k_pen_choice() {
    narrate "黒にするか、青にするか。書く人は、しばらく、ペン立ての前で、迷った。"
    narrate "結局、少しだけ、滲みにくい、細い青を選んだ。"
    narrate "黒は、強すぎる気がして。それが、理由のすべてだった。"
    pause 0.5
}

# 最初の一行（番外編16）
k_first_line() {
    narrate "机に葉書を置いて、ペンのキャップを外す。けれど、最初の一行が、どうしても、落ちてこない。"
    narrate "天気のことから書こうか。元気かどうか、から書こうか。"
    narrate "ペン先が、紙の上で、わずかに浮いたまま、止まっていた。"
    pause 0.6
}

# 消した跡（番外編16）
k_crossed_out() {
    narrate "一度書いた文字を、線で消した。消したあとが、薄く、残った。"
    narrate "新しい葉書を買い直そうかと思って、やめた。消した跡も、気持ちのうちだと思ったから。"
    pause 0.5
}

# 筆跡のくせ（番外編16）
k_handwriting() {
    narrate "「の」の最後を、少し跳ねさせる。急ぐと、右に傾く。何年も、変わらない、くせ。"
    narrate "この字を見れば、読む人は、すぐに誰からか、わかってしまうだろう。"
    pause 0.5
}

# 短い言葉（番外編16）
k_short_words() {
    narrate "葉書の余白は、思ったより、狭かった。長い言葉は、入らない。"
    narrate "だから、いちばん言いたいことだけを、残すことにした。短く、でも、嘘のないように。"
    pause 0.5
}

# 書かなかったこと（番外編16）
k_unsaid() {
    narrate "書こうとして、書かなかった言葉が、ある。ペン先まで来て、引き返した言葉が。"
    narrate "それは、葉書の外に、残された。紙には載らない、もうひとつの手紙として。"
    silence 2
    pause 0.5
}

# 宛名（番外編16）
k_address() {
    narrate "宛名を書く手が、少しだけ、ゆっくりになる。名前の一文字ずつ、確かめるように。"
    narrate "間違えたら、届かない。それ以上に、間違えたくない、気持ちがあった。"
    pause 0.5
}

# 切手（番外編16）
art_stamp() {
    art_enabled || return 0
    local lines=(
        "   o-o-o-o-o-o-o-o"
        "   o             o"
        "   o    ( o>     o"
        "   o      //     o"
        "   o             o"
        "   o-o-o-o-o-o-o-o"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_PINK}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 切手を選ぶ（番外編16）
k_stamp_choose() {
    art_stamp
    narrate "窓口で、切手を選ぶ。花の絵と、鳥の絵。少しだけ考えて、小さな鳥の絵にした。"
    narrate "理由は、うまく言えない。ただ、遠くまで飛べそうな気がした。"
    pause 0.6
}

# 切手を貼る（番外編16）
k_stamp_press() {
    narrate "切手の裏を、ほんの少し、湿らせて、右上の角に、そっと貼る。"
    narrate "斜めにならないように、息を止めて。指で押さえると、小さな鳥が、紙にとまった。"
    pause 0.5
}

# 手のなかの温度（番外編16）
k_warm_hands() {
    narrate "葉書を、すぐには出さずに、しばらく、両手で持っていた。"
    narrate "紙が、手の温度を、少しずつ、吸っていく。まるで、気持ちまで、写り込むように。"
    pause 0.5
}

# 投函へ（番外編16）
k_walk_out() {
    narrate "靴を履いて、外へ出る。ポストまで、歩いて三分。いつもの道なのに、今日は、長い。"
    narrate "夕方の風が、胸ポケットの葉書を、そっと押した。"
    pause 0.5
}

# ポスト（番外編16）
art_post_box() {
    art_enabled || return 0
    local lines=(
        "       ______"
        "      |      |"
        "    __|______|__"
        "   |  ________  |"
        "   | |________| |"
        "   |    POST    |"
        "   |____________|"
        "       |    |"
        "      _|____|_"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_HEART}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ポストの前（番外編16）
k_post_box() {
    art_post_box
    narrate "赤い箱が、角のところに、黙って立っている。何通もの言葉を、のみ込んできた箱。"
    narrate "その前で、葉書を取り出して、もう一度だけ、宛名を見た。"
    pause 0.6
}

# 半分だけ（番外編16）
k_half_slot() {
    narrate "投函口に、葉書を、半分だけ、差し込む。そこで、手が、止まった。"
    narrate "半分は外、半分は中。まだ、引き返せる、位置。"
    silence 3
    pause 0.5
}

# 手を離す（番外編16）
k_let_go() {
    narrate "指を、離した。とん、と小さな音がして、葉書は、暗がりへ落ちた。"
    narrate "もう、戻らない。そう思うと、胸のあたりが、すっと軽くなった。"
    pause 0.6
}

# 箱のなか（番外編16）
k_inside_box() {
    narrate "ポストの中は、暗くて、少しひんやりしている。先に入っていた、封筒の上に、葉書は、静かに重なった。"
    narrate "誰かの、お礼。誰かの、請求書。誰かの、ひとこと。みんな、同じ暗がりで、朝を待つ。"
    pause 0.5
}

# 夜の街角（番外編16）
k_night_street() {
    narrate "夜になって、ポストの前を、いくつもの人が、通りすぎていく。立ち止まる人は、いない。"
    narrate "箱の中の言葉たちだけが、ひっそり、目を覚ましていた。"
    pause 0.5
}

# 集配の朝（番外編16）
k_collect_morning() {
    narrate "朝いちばんに、小さな車が、角に停まる。降りてきた人は、帽子を直してから、鍵を取り出した。"
    narrate "この時間の街は、まだ、新聞配達と、鳩しか、起きていない。"
    pause 0.5
}

# 鍵の音（番外編16）
k_key_turn() {
    narrate "かちり、と鍵の回る音。扉が開いて、朝の光が、箱の中の言葉たちに、初めて、触れた。"
    narrate "葉書は、光の中で、小鳥の切手を、少しだけ、きらりとさせた。"
    pause 0.5
}

# 袋のなか（番外編16）
k_into_bag() {
    narrate "手が、ひとまとめに、手紙を掬い上げる。葉書は、封筒と、封筒のあいだに、すべり込んだ。"
    narrate "厚い紙の匂いと、少しの、インクの匂い。袋の中は、言葉の匂いがした。"
    pause 0.5
}

# 集配車（番外編16）
art_mail_van() {
    art_enabled || return 0
    local lines=(
        "      ______________"
        "     |              |__"
        "     |    MAIL      |__|"
        "     |______________|__|"
        "       (o)      (o)"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 集配車（番外編16）
k_mail_van() {
    art_mail_van
    narrate "袋は、小さな車の荷台へ積まれる。扉が閉まり、エンジンが、低く唸った。"
    narrate "街の外れの、大きな建物へ。夜の続きのような、朝の道を。"
    pause 0.5
}

# 朝の道（番外編16）
k_morning_road() {
    narrate "車は、まだ誰もいない交差点を、ゆっくり曲がる。信号は、誰のためでもなく、青に変わった。"
    narrate "荷台の袋の中で、葉書は、小さく、揺れていた。"
    pause 0.5
}

# 大きな建物（番外編16）
k_big_building() {
    narrate "街の外れに、窓の少ない、大きな建物がある。昼でも、夜でも、中の灯りは、消えない。"
    narrate "全国の言葉が、一度、ここに集まる。そして、また、散っていく。"
    pause 0.5
}

# 区分室の夜（番外編16）
k_sorting_room() {
    narrate "広い部屋に、白い灯りが、ずらりと並んでいる。袋が、ひとつずつ、開けられていく。"
    narrate "ここには、昼も夜もない。あるのは、紙の擦れる音と、規則正しい機械の唸りだけ。"
    pause 0.5
}

# 仕分けの機械（番外編16）
k_machine() {
    narrate "ベルトの上を、葉書が、流れていく。細い光が、宛名の上を、一瞬で、なぞる。"
    narrate "人の手ではとても追いつかない速さで、言葉は、行き先ごとに、振り分けられた。"
    pause 0.5
}

# 消印（番外編16）
k_postmark() {
    narrate "ぱん、と小さな音。切手の上に、丸い印が、押された。日付と、場所だけが、そこに残る。"
    narrate "これで、この葉書は、正式な、旅人になった。"
    pause 0.5
}

# 隣り合う手紙（番外編16）
k_neighbors() {
    narrate "同じ箱の中に、いろいろな手紙が、並んでいた。分厚い封筒。薄い封筒。かわいい絵の葉書。"
    narrate "誰も、お互いの中身を、知らない。ただ、同じ方向へ、運ばれていく。"
    pause 0.5
}

# 夜勤の湯のみ（番外編16）
k_night_worker() {
    narrate "作業台の端に、湯のみが、ひとつ置いてある。湯気は、もう、ほとんど立っていない。"
    narrate "夜勤の人は、時々、手を止めては、ひと口だけ、お茶を飲んだ。"
    narrate "誰かの大切な言葉を、毎晩、何千通も、触る仕事。それを、自慢には、していなかった。"
    pause 0.5
}

# 違う箱へ（番外編16）
k_wrong_tray() {
    narrate "葉書は、一度だけ、違う箱へ、滑り込みかけた。機械の読み取りが、ほんの少し、かすれていたから。"
    narrate "宛名の字が、急いで書いた、あの「の」の跳ねで、少し、読みづらくなっていた。"
    pause 0.5
}

# 気づく手（番外編16）
k_noticed() {
    narrate "ひとりの手が、すっと伸びて、その葉書を、取り上げた。目で、宛名を、ゆっくり確かめる。"
    narrate "「ここじゃない」と、小さくつぶやいて、正しい箱へ、そっと置き直した。"
    pause 0.6
}

# 正しい箱（番外編16）
k_back_on_track() {
    narrate "葉書は、他の言葉たちと、同じ向きで、並び直した。何事も、なかったように。"
    narrate "誰も、お礼を言わない。誰も、気づかない。けれど、その一瞬が、旅の運命を、決めた。"
    pause 0.5
}

# 夜明け前（番外編16）
k_before_dawn() {
    narrate "区分室の窓の外が、うっすらと、青くなってくる。夜の仕事が、少しずつ、朝の仕事に、変わっていく。"
    narrate "箱に詰められた言葉たちは、積み込みを、待っていた。"
    pause 0.5
}

# トラックの荷台（番外編16）
k_truck() {
    narrate "大きなトラックが、建物の前に、横付けされる。箱が、順番に、積まれていった。"
    narrate "荷台の扉が、閉まる。暗がりの中で、紙と紙が、かすかに、こすれ合った。"
    pause 0.5
}

# 長い道（番外編16）
k_long_road() {
    narrate "トラックは、夜明けの道を、走り出す。川を越え、橋を越え、まだ眠っている街を、いくつも抜けていく。"
    narrate "荷台の暗がりの中で、葉書は、外の景色を、一度も見なかった。それでも、確かに、近づいていた。"
    pause 0.5
}

# 線路のそば（番外編16）
k_beside_rails() {
    narrate "道は、ときどき、線路と並んだ。朝の電車が、反対側を、すれ違っていく。"
    narrate "車窓の人たちは、トラックの荷台に、何が入っているかなんて、知らない。"
    pause 0.5
}

# 別の街の区分室（番外編16）
k_other_town_room() {
    narrate "昼前に、トラックは、別の街の、小さな建物へ着いた。ここでも、袋が開けられ、また、仕分けが、始まる。"
    narrate "見知らぬ手が、見知らぬ葉書を、ひとつずつ、並べていく。"
    pause 0.5
}

# 朝の鞄（番外編16）
k_morning_bag() {
    narrate "配達の人が、革の鞄に、手紙を入れていく。順番は、道順に合わせて、前から、後ろへ。"
    narrate "葉書は、鞄の中ほどに、落ち着いた。もうすぐ、目的の通りだ。"
    pause 0.5
}

# 配達の人（番外編16）
k_carrier() {
    narrate "鞄を斜めにかけた人が、ヘルメットの紐を、きゅっと締める。空は、薄い雲で、白かった。"
    narrate "この街の道を、目をつぶっても、歩けるくらい、知っている人だった。"
    pause 0.5
}

# 決まった道順（番外編16）
k_route() {
    narrate "角を曲がって、坂を上って、三軒目の門を、通り過ぎる。毎日、同じ道。でも、手紙は、毎日、違う。"
    narrate "同じ道に、違う言葉を、運ぶ。それが、この人の、朝の仕事だった。"
    pause 0.5
}

# 自転車の軋み（番外編16）
k_bicycle() {
    narrate "ペダルを踏むたびに、古い自転車が、きい、と鳴いた。鞄の中の葉書が、その音に合わせて、小さく揺れる。"
    narrate "坂の途中で、ちょっとだけ、息を整える。そしてまた、漕ぎ出した。"
    pause 0.5
}

# 階段の途中（番外編16）
k_stairs() {
    narrate "古い集合住宅の、階段を、一段ずつ上っていく。途中の踊り場で、窓から、朝の光が、斜めに差した。"
    narrate "表札を、ひとつずつ、確かめながら。名前の文字が、宛名と、重なっていく。"
    pause 0.5
}

# 吠える犬（番外編16）
k_dog() {
    narrate "ある家の庭で、小さな犬が、元気よく吠えた。配達の人は、慣れた様子で、ひと声かけて、通り過ぎる。"
    narrate "犬も、手紙の仲間のひとり。毎朝、同じ時間に、同じ挨拶を、交わしていた。"
    pause 0.5
}

# 雨のビニール（番外編16）
k_rain_cover() {
    narrate "もし雨が降っていたら、手紙は、薄いビニールの袋に包まれる。今朝は、降らなかった。"
    narrate "けれど、空の端は、少し灰色で、午後から降りそうな、気配が、あった。"
    pause 0.5
}

# 郵便受け（番外編16）
art_letterbox() {
    art_enabled || return 0
    local lines=(
        "       ________"
        "      |  ____  |"
        "      | |____| |"
        "      |________|"
        "         ||"
        "         ||"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 郵便受け（番外編16）
k_letterbox() {
    art_letterbox
    narrate "目的の家の前に、古い郵便受けが、ある。少し錆びていて、蓋の蝶番が、きしむ。"
    narrate "ここまで、長い旅だった。最後の数センチだけが、残った。"
    pause 0.6
}

# 滑り込む音（番外編16）
k_slip_in() {
    narrate "蓋が、ことり、と開いて、葉書が、すっと中へ落ちた。軽い音が、箱の底に、小さく響いた。"
    narrate "配達の人は、蓋を、そっと戻して、次の家へと、歩き出す。"
    pause 0.5
}

# 遠くの扉（番外編16）
k_door_far() {
    narrate "それから少しして、家のどこかで、扉の開く音が、した。足音が、廊下を、近づいてくる。"
    narrate "郵便受けの前で、足音が、止まった。"
    silence 2
    pause 0.5
}

# 拾い上げる手（番外編16）
k_pick_up() {
    narrate "指先が、蓋を持ち上げて、中の葉書を、そっと、つまみ上げた。"
    narrate "切手の、小さな鳥。ゆっくり、裏返す。見覚えのある、右に傾いた文字が、そこにあった。"
    pause 0.6
}

# 読む（番外編16）
k_read_it() {
    narrate "その人は、玄関の上がり口に腰かけて、一行ずつ、ゆっくりと読んだ。短い言葉だった。"
    narrate "読み終えても、しばらく、動かなかった。窓の外で、ようやく、雨が降り始めた。"
    narrate "葉書は、その人の手の中で、やっと、旅を終えた。"
    narrate "そして、窓辺の、よく見える場所に、立てかけられた。"
    silence 3
    pause 0.8
}

# 紺色の一本（番外編17）
l_cover() {
    narrate "ここに、一本の傘がある。紺色の布を、きちんと巻いて、まだ誰も、開いたことのない傘が。"
    narrate "これから、この傘が、いくつもの雨を、通りぬけていく。"
    narrate "誰かの肩の上を、そっと守りながら。"
    pause 0.6
}

# 布の裁断（番外編17）
l_cloth() {
    narrate "まだ傘になる前、紺色の布は、長い巻きの形で、作業台に広げられていた。"
    narrate "裁ち鋏が、布を、いくつもの三角に、分けていく。ひとつひとつが、雨を受ける、小さな空になる。"
    pause 0.5
}

# 骨を組む（番外編17）
l_ribs() {
    narrate "細い骨が、中心の軸に、ひとつずつ、つながれていく。ぱち、ぱち、と小さな音が、規則正しく響く。"
    narrate "この骨の一本一本が、風の日に、傘を支える。目に見えない、ところの仕事。"
    pause 0.5
}

# 縫い合わせ（番外編17）
l_sewn() {
    narrate "布と骨が、細い糸で、ていねいに縫い合わされる。糸の色は、布に合わせた、深い紺。"
    narrate "縫い目は、よく見ないと、わからない。それでいい、と作った人は、思った。"
    pause 0.5
}

# 箱詰め（番外編17）
l_box() {
    narrate "出来上がった傘は、きちんと巻かれて、薄い紙に包まれ、箱の中に、並べられた。"
    narrate "箱の蓋が、閉じられる。ここから先は、傘自身の、旅になる。"
    pause 0.5
}

# 紺色の傘（番外編17）
art_navy_umbrella() {
    art_enabled || return 0
    local lines=(
        "          _"
        "       .-~~~-."
        "     .~~~~~~~~~."
        "    ~~~~~~~~~~~~~"
        "          |"
        "          |"
        "          |"
        "          |_"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_NIGHT}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 店の棚（番外編17）
l_shelf() {
    art_navy_umbrella
    narrate "箱は、やがて、街の小さな店の、傘立てに、立てられた。値札が、柄のところに、ぶら下がっている。"
    narrate "傘は、店の窓から、道行く人たちを、見ていた。空は、まだ、晴れていた。"
    pause 0.6
}

# 値札（番外編17）
l_price_tag() {
    narrate "値札には、少し丸い字で、金額が書いてある。何度も、書き直した跡が、ある。"
    narrate "高すぎないか、安すぎないか。店の人は、傘にも、人にも、ちょうどいい値段を、探していた。"
    pause 0.5
}

# 晴れた日々（番外編17）
l_waiting() {
    narrate "晴れた日が、続いた。傘は、棚の端で、静かに、待っていた。"
    narrate "雨が降らなければ、傘は、必要とされない。それは、少しだけ、さびしいことだった。"
    pause 0.5
}

# 雨の気配（番外編17）
l_rain_sign() {
    narrate "ある朝、店の人が、空を見上げて、言った。「今日は、降りそうだね」。"
    narrate "傘は、その一言で、ぴんと、背筋を伸ばした気がした。"
    pause 0.5
}

# 選ばれる（番外編17）
l_chosen() {
    narrate "雨が、ぽつりと落ち始めた頃、ひとりの人が、店に駆け込んできた。濡れた肩を、手で払いながら。"
    narrate "いくつか並んだ傘の中から、紺色の一本に、手が伸びた。「これにします」。"
    pause 0.6
}

# ためし開き（番外編17）
l_test_open() {
    narrate "店先で、一度だけ、傘が、ぱん、と開かれた。深い紺の空が、その人の頭の上に、広がった。"
    narrate "傘は、初めて、風を受けた。思っていたよりも、ずっと、軽やかだった。"
    pause 0.5
}

# 紙袋（番外編17）
l_paper_bag() {
    narrate "支払いを済ませると、傘は、薄い紙袋に入れられた。「そのまま、差していきます」と、その人は言った。"
    narrate "袋は、いらないという意味。店の人は、少し笑って、紙袋を、引っ込めた。"
    pause 0.5
}

# 最初の一歩（番外編17）
l_first_step() {
    narrate "店の外は、細い雨だった。傘が開かれて、ぽつ、ぽつ、と布を叩く音が、始まる。"
    narrate "傘にとって、それが、生まれて初めての、雨の音だった。"
    pause 0.6
}

# 新しい布（番外編17）
l_new_smell() {
    narrate "新しい布の匂いが、雨の匂いと、混じった。それは、少しだけ、特別な、午後の匂いだった。"
    narrate "持ち主は、傘の柄を、軽く握り直した。手のひらに、ひんやりした、木の感触。"
    pause 0.5
}

# 雫を払う（番外編17）
l_shake() {
    narrate "家に着いて、傘の雫を、ぱたぱたと、玄関先で払う。雫は、タイルの上に、小さな丸を、いくつも描いた。"
    narrate "傘は、ほっと、息をつくように、閉じられた。"
    pause 0.5
}

# 玄関の鉤（番外編17）
art_umbrella_hook() {
    art_enabled || return 0
    local lines=(
        "    ________________"
        "   |   o      o     |"
        "   |   |      |     |"
        "   |   J      J     |"
        "   |________________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 玄関の鉤（番外編17）
l_hook() {
    art_umbrella_hook
    narrate "傘は、玄関の壁の、鉤にかけられた。ほかの上着や、帽子と、並んで。"
    narrate "その家の、一員になった、最初の夜だった。"
    pause 0.5
}

# 傘立ての隣人（番外編17）
l_hall_neighbors() {
    narrate "傘立ての中には、古い黒い傘と、骨の一本曲がった、透明な傘が、先にいた。"
    narrate "彼らは、新しい紺色の傘を、無言で、迎えた。長く使われた者同士の、挨拶のように。"
    pause 0.5
}

# 乾かす夜（番外編17）
l_dry() {
    narrate "夜、傘は、少しだけ開いたまま、風通しのいい場所で、乾かされた。布が、ゆっくり、元の張りを取り戻していく。"
    narrate "窓の外では、雨が、まだ、静かに降っていた。"
    pause 0.5
}

# 朝の空（番外編17）
l_morning_sky() {
    narrate "毎朝、持ち主は、玄関を出る前に、空を見上げる。それから、傘を、持つか、持たないか、決める。"
    narrate "傘は、いつも、その瞬間を、緊張して、待っていた。"
    pause 0.5
}

# 持たれる日（番外編17）
l_carried() {
    narrate "曇りの朝は、傘は、鞄の隣に、並んで歩いた。降らなければ、一度も、開かれない。"
    narrate "それでも、持たれているだけで、傘は、少し誇らしかった。"
    pause 0.5
}

# ひとつの傘の下（番外編17）
l_shared() {
    narrate "ある雨の日、持ち主は、傘を、ふたりのあいだに、差し出した。肩が、少しだけ、触れそうな距離で。"
    narrate "傘は、いつもより、少しだけ、ゆっくり、歩いた気がした。"
    pause 0.6
}

# 濡れた肩（番外編17）
l_wet_shoulder() {
    narrate "傘が、片側に傾いていた。濡れていたのは、持つ人の、肩の方だった。"
    narrate "傘は、何も言えなかった。ただ、骨の一本一本に、力を込めた。"
    pause 0.5
}

# 風の日（番外編17）
l_wind() {
    narrate "強い風が、吹いた日、傘は、一度だけ、ばさり、と裏返った。骨が、きしんで、悲鳴を上げた。"
    narrate "持ち主は、慌てて、柄を握り直す。「大丈夫」と、小さく、傘に向かって言った。"
    pause 0.5
}

# 直す手（番外編17）
l_hand_fix() {
    narrate "裏返った傘を、持ち主は、両手で、そっと元に戻した。骨の位置を、ひとつずつ、確かめながら。"
    narrate "傘は、少し歪んだまま、それでも、また、開こうとした。"
    pause 0.5
}

# 畳み直し（番外編17）
l_fold_again() {
    narrate "雨が止んで、傘は、丁寧に畳み直される。布のひだを、指でなぞって、留めの紐を、ぱちんと留める。"
    narrate "きちんと畳まれることが、傘にとって、いちばんの、ねぎらいだった。"
    pause 0.5
}

# 電車の網棚（番外編17）
l_train() {
    narrate "ある夕方、傘は、電車の網棚に、ほかの荷物と、一緒に乗せられた。窓の外は、少し、暗くなっていた。"
    narrate "レールの音が、一定のリズムで、足元から、伝わってくる。"
    pause 0.5
}

# まどろみ（番外編17）
l_dozing() {
    narrate "疲れた持ち主は、座席で、うとうと、目を閉じた。傘は、網棚の上から、その寝顔を、見下ろしていた。"
    narrate "電車は、ゆっくり、何度も、止まっては、また、走り出す。"
    pause 0.5
}

# 降りたあと（番外編17）
l_forgotten() {
    narrate "駅に着いて、持ち主は、慌てて、立ち上がった。鞄を、胸に抱えて、扉の向こうへ、降りていく。"
    narrate "網棚の傘は、そこに、残された。「あっ」と気づいたのは、扉が閉まったあとだった。"
    silence 3
    pause 0.5
}

# 閉まった扉（番外編17）
l_door_closed() {
    narrate "ホームから、持ち主が、振り返った。けれど、電車は、もう、動き出していた。"
    narrate "窓の中の傘が、遠ざかる。持ち主の手が、一瞬、空を、つかんだ。"
    pause 0.6
}

# 終点（番外編17）
l_terminal() {
    narrate "電車は、そのまま、終点まで走った。最後の駅で、乗客は、全員、降りた。"
    narrate "車内に、人の気配が、なくなる。網棚の上の傘だけが、静かに、残っていた。"
    pause 0.5
}

# 拾い上げる手（番外編17）
l_attendant_hand() {
    narrate "車内を見回っていた駅員が、網棚の傘に、気づいた。手袋の手が、そっと伸びて、傘を、持ち上げた。"
    narrate "「忘れ物だな」と、ひとり言のように、つぶやいた。"
    pause 0.5
}

# 荷札（番外編17）
l_tag() {
    narrate "傘の柄に、白い荷札が、結ばれた。日付と、場所と、車両の番号。几帳面な字が、そこに並ぶ。"
    narrate "名前のない傘は、ここで、初めて、「忘れ物」という、名前を、もらった。"
    pause 0.5
}

# 忘れ物の棚（番外編17）
art_lost_found_shelf() {
    art_enabled || return 0
    local lines=(
        "   +----------------------+"
        "   |  [h]    (g)     |    |"
        "   +----------------------+"
        "   |   |      |      [_]  |"
        "   +----------------------+"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 忘れ物の棚（番外編17）
l_lost_shelf() {
    art_lost_found_shelf
    narrate "駅員室の奥に、忘れ物を並べた、細長い棚がある。傘は、その一番下の段に、立てかけられた。"
    narrate "ここに来た傘たちは、持ち主の、迎えを、待っている。"
    pause 0.6
}

# 棚の隣人たち（番外編17）
l_shelf_neighbors() {
    narrate "棚には、片方だけの手袋や、薄い手帳や、名前の入った、水筒が、並んでいた。"
    narrate "みんな、静かだった。静かに、誰かが、戸口を、叩く音を、待っていた。"
    pause 0.5
}

# 数える日（番外編17）
l_counting_days() {
    narrate "三日。一週間。十日。駅員は、荷札の日付を見て、指折り、日数を、数える。"
    narrate "傘は、扉が開くたびに、少しだけ、身を乗り出した。けれど、来るのは、ほかの人ばかりだった。"
    pause 0.5
}

# 窓の雨（番外編17）
l_window_rain() {
    narrate "ある日、駅員室の窓に、雨が、当たり始めた。傘は、その音を、棚の隅で、聞いていた。"
    narrate "傘なのに、雨の中に、立てない。それが、いちばん、さびしい日だった。"
    silence 2
    pause 0.5
}

# 棚の整理（番外編17）
l_cleaning() {
    narrate "月の終わりに、駅員は、棚の整理を始めた。引き取り手のない物は、決まりで、別の場所へ、送られる。"
    narrate "傘の荷札を、じっと見つめて、その手が、止まった。まだ、新しい布だった。"
    pause 0.5
}

# ひとりの客（番外編17）
l_stranger() {
    narrate "そのとき、駅員室の扉が、からりと開いた。通りがかりの、見知らぬ人が、立っていた。"
    narrate "「その傘、まだ、ありますか」。声は、少し、息が上がっていた。"
    pause 0.6
}

# 持ち主ではない（番外編17）
l_not_owner() {
    narrate "その人は、持ち主では、なかった。けれど、棚の傘を、見て、なぜか、足を止めたらしい。"
    narrate "「前に、似た傘を、持っている人を、見たことがあって」。理由は、それだけだった。"
    pause 0.5
}

# 預かる手（番外編17）
l_kindness() {
    narrate "駅員は、少し考えてから、うなずいた。「連絡先を、書いてもらえますか」。"
    narrate "その人は、荷札の端に、小さな字で、自分の名前と、番号を書いた。傘は、もう一度、人の手に、渡った。"
    pause 0.6
}

# また外へ（番外編17）
l_walking_again() {
    narrate "駅の外は、細かい雨だった。見知らぬ人は、紺色の傘を、ぱん、と開く。久しぶりの、雨の音。"
    narrate "傘は、思わず、骨をすべて、ぴんと、張った。"
    pause 0.6
}

# 折れていた骨（番外編17）
l_broken_rib() {
    narrate "歩きだして、すぐに、気がついた。骨が、一本、曲がっている。あの、風の日の、傷だった。"
    narrate "見知らぬ人は、傘の内側を、見上げて、小さく、つぶやいた。「直そう」。"
    pause 0.5
}

# 小さな修理店（番外編17）
l_repair_shop() {
    narrate "商店街の、奥の、小さな修理店。傘や、靴や、かばんが、天井まで、積んである。"
    narrate "店主は、老眼鏡を、額に上げて、傘の骨を、ゆっくり、指でたどった。"
    pause 0.5
}

# 道具の音（番外編17）
l_tools() {
    narrate "ペンチの先が、細い骨を、そっと挟む。小さな金具が、かちり、と、新しい骨を、つなぐ。"
    narrate "壊れたものを、直す音は、不思議と、安心する音だった。"
    pause 0.5
}

# 継いだ骨（番外編17）
art_mended_rib() {
    art_enabled || return 0
    local lines=(
        "       .-~~~~~-."
        "     .~~~~~~~~~~~."
        "    ~~~~~~[#]~~~~~~"
        "         / |"
        "          |"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# つなぎ足した骨（番外編17）
l_mended() {
    art_mended_rib
    narrate "一本だけ、骨の色が、ほんの少し、違う。そこだけ、銀色の金具が、光っている。"
    narrate "それは、傷の跡であり、同時に、もう一度、立ち上がった、印でもあった。"
    pause 0.6
}

# 縫い直し（番外編17）
l_rethread() {
    narrate "破れかけていた縫い目も、一針ずつ、縫い直された。糸の色は、布に合わせて、深い紺。"
    narrate "店主は、最後に、糸の端を、指で、きゅっと結んだ。「これで、十年は、もつよ」。"
    pause 0.5
}

# もう一度、開く（番外編17）
l_open_check() {
    narrate "修理が終わって、傘は、店の中で、ぱん、と開かれた。縫い目も、骨も、まっすぐに、広がった。"
    narrate "天井の電球の光が、紺色の布を、透かして、柔らかく、揺れた。"
    pause 0.6
}

# 添え書き（番外編17）
l_note() {
    narrate "預かった人は、荷札の裏に、小さな紙を、結んだ。「見つけた人より」と、ひとことだけ。"
    narrate "傘を、持ち主へ、返すために、駅員室へ、持っていくことにした。"
    pause 0.5
}

# 戻る日（番外編17）
l_return() {
    narrate "数日後、ひとりの人が、駅員室の扉を、叩いた。「忘れ物を、探しているんですが」。息が、少し、白かった。"
    narrate "駅員は、棚の下の段から、紺色の傘を、取り出した。「これですか」。"
    pause 0.6
}

# もう一度、雨のなかへ（番外編17）
l_end() {
    narrate "持ち主は、傘を、受け取って、柄を、ぎゅっと握った。それから、荷札の添え書きを、じっと見つめた。"
    narrate "傘は、直された骨で、少しだけ、背筋を伸ばした。窓の外では、雨が、静かに降り始める。"
    narrate "傘は、また、開かれた。ぱん、と、軽い音を立てて。次の雨の、中へ。"
    silence 3
    pause 0.8
}

# まだ暗い時間（番外編18）
n_cover() {
    narrate "夜と朝のあいだに、細い隙間のような時間がある。"
    narrate "その隙間を、毎日、自転車で走りぬけていく人がいる。"
    narrate "これは、ある一年の、新聞配達の朝の話。"
    pause 0.6
}

# 目覚ましの音（番外編18）
n_alarm() {
    narrate "午前三時五十分。街じゅうが、まだ眠っている。"
    narrate "目覚ましの音だけが、小さな部屋を、先に起こした。"
    silence 2
    narrate "手探りで止めた指先が、闇のなかで、少しのあいだ、動かなかった。"
    pause 0.5
}

# 冷たい床（番外編18）
n_cold_floor() {
    narrate "四月とはいえ、朝の床は、思いのほか、冷たい。"
    narrate "足の裏が、一日のはじまりを、先に知る。"
    pause 0.5
}

# 古い上着（番外編18）
n_old_jacket() {
    narrate "壁にかけてある上着は、袖口が、すっかり擦れていた。"
    narrate "ポケットの底には、去年の冬の手袋が、片方だけ、残っている。"
    narrate "もう片方は、どこへ行ったのだろう。"
    pause 0.5
}

# 配達所の灯り（番外編18）
n_depot() {
    narrate "路地の奥に、ぽつんと、ひとつだけ灯りがついている。配達所の灯り。"
    narrate "シャッターの隙間から、紙を束ねる、乾いた音が、もれていた。"
    pause 0.5
}

# 刷りたての匂い（番外編18）
n_ink_smell() {
    narrate "ここへ入ると、いちばんに、インクの匂いがする。"
    narrate "刷りたての紙は、まだ、ほんの少し、あたたかい。"
    narrate "昨日のできごとが、そのまま、束になって積まれている。"
    pause 0.5
}

# 折り込みのチラシ（番外編18）
n_inserts() {
    narrate "チラシを、一部ずつ、新聞のあいだに、はさんでいく。"
    narrate "紙の端で、指先が、すっと切れた。小さな痛みは、すぐに、忘れる。"
    pause 0.5
}

# 束を数える（番外編18）
n_count() {
    narrate "受け持ちの軒数ぶん、束を、数える。"
    narrate "数え終えて、もう一度、はじめから、数え直した。"
    narrate "余った一部は、誰の玄関にも、届かない。数は、ぴったりがいい。"
    pause 0.5
}

# 配達の自転車（番外編18）
art_delivery_bike() {
    art_enabled || return 0
    local lines=(
        "          ____________"
        "         |  ========  |"
        "     ____|____________|__"
        "    ( () )-----------( () )"
        "     '--'             '--'"
        "        ~ 配達の自転車 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 自転車の点検（番外編18）
n_bike_check() {
    art_delivery_bike
    narrate "ライト、ベル、ブレーキ。毎朝、同じ順番で、確かめる。"
    narrate "小さな儀式のようなものだった。これが済んで、やっと、朝になる。"
    pause 0.5
}

# 前かごの重さ（番外編18）
n_basket() {
    narrate "前かごに、束を積むと、ハンドルが、ずしりと重くなった。"
    narrate "最初の坂で、その日の重さが、わかる。"
    pause 0.5
}

# 最初の通り（番外編18）
n_first_street() {
    narrate "シャッターの並ぶ通りを、ゆっくりと、ペダルでこぐ。"
    narrate "聞こえるのは、タイヤの音と、自分の息の音だけ。"
    pause 0.5
}

# 郵便受けの口（番外編18）
n_mail_slot() {
    narrate "郵便受けの口に、紙を、差し込む。かすかに、金属が鳴った。"
    narrate "音を立てないように、端を折って、そっと入れる。"
    narrate "まだ眠っている人の、夢を、壊さないように。"
    pause 0.5
}

# 玄関の灯り（番外編18）
art_porch_lamp() {
    art_enabled || return 0
    local lines=(
        "          .-."
        "         ( * )"
        "          '-'"
        "       ____|_|____"
        "      |           |"
        "      |   [___]   |"
        "      |           |"
        "      |___________|"
        "       ~ 玄関の灯り ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 玄関の灯り（番外編18）
n_porch_lamp() {
    art_porch_lamp
    narrate "ひとつだけ、玄関の灯りが、つけっぱなしの家がある。"
    narrate "誰かの帰りを待っているのか、それとも、ただ、消し忘れたのか。"
    pause 0.5
}

# 藍色の空（番外編18）
n_dawn_blue() {
    narrate "東の空の、いちばん低いところが、藍色から、少しずつ薄れていく。"
    narrate "新しい季節の、新しい朝は、いつも、静かに始まる。"
    pause 0.5
}

# 雨の季節（番外編18）
n_rain_season() {
    narrate "やがて、雨の季節が、街に降りてきた。"
    narrate "夜のうちから降りつづけた雨は、朝になっても、止まなかった。"
    pause 0.5
}

# ビニール袋（番外編18）
n_plastic_bag() {
    narrate "雨の日は、一部ずつ、ビニール袋に、入れていく。"
    narrate "指先が、ふやけて、袋の口が、うまくつかめない。"
    pause 0.5
}

# 雨合羽（番外編18）
n_rain_cape() {
    narrate "雨合羽の中では、自分の息の音が、やけに大きい。"
    narrate "フードを叩く雨粒が、遠い太鼓のように、聞こえる。"
    pause 0.5
}

# 水たまり（番外編18）
n_puddle() {
    narrate "街灯の光が、水たまりに映って、ふたつに、揺れている。"
    narrate "タイヤが、そのふたつを、まとめて、踏みこわした。"
    pause 0.5
}

# 雨のにじみ（番外編18）
n_wet_edge() {
    narrate "紙の端に、ほんの少しだけ、雨が触れた。活字が、わずかに、にじむ。"
    narrate "それでも、読む人には、ちゃんと、届くはずだった。"
    pause 0.5
}

# 軒下へ（番外編18）
n_under_eaves() {
    narrate "低い軒の下の、郵便受けには、紙を、いちばん奥まで、差し入れる。"
    narrate "朝になって、手を伸ばした人の指先が、濡れないように。"
    pause 0.5
}

# 台所の灯り（番外編18）
n_kitchen_light() {
    narrate "雨の向こうで、どこかの台所に、灯りがともった。"
    narrate "自分より、少しだけ遅く、起きた人がいる。それだけで、なぜか、心強い。"
    pause 0.5
}

# ポケットの飴（番外編18）
n_candy() {
    narrate "雨の朝のために、ポケットには、飴をひとつ、入れてある。"
    narrate "舌の上で、ゆっくり溶けるあいだに、いくつかの角を、曲がった。"
    pause 0.5
}

# 短い夜（番外編18）
n_short_night() {
    narrate "夏は、夜が短い。四時には、もう、空が白みはじめる。"
    narrate "朝は、遠くから来るのではなく、すぐそこから、立ち上がってくる。"
    pause 0.5
}

# 朝露（番外編18）
n_dew() {
    narrate "ハンドルを握ると、冷たい露が、手のひらに、移った。"
    narrate "夏でも、朝の金属は、冷たい。"
    pause 0.5
}

# 首のタオル（番外編18）
n_towel() {
    narrate "首に巻いたタオルが、じっとりと、重くなってきた。"
    narrate "蝉が鳴き出す前に、配り終えたい。それが、夏の、小さな勝負だった。"
    pause 0.5
}

# 庭の水まき（番外編18）
n_sprinkler() {
    narrate "早起きの人が、庭に、水をまいている。霧のような水が、朝日を、細かく割った。"
    narrate "目が合って、お互い、少しだけ、頭を下げた。"
    pause 0.5
}

# パンの匂い（番外編18）
n_bakery() {
    narrate "角のパン屋の煙突から、焼ける匂いが、流れてくる。"
    narrate "この匂いを嗅ぐと、残りの道のりが、あとわずかだと、わかる。"
    pause 0.5
}

# 公園の近道（番外編18）
n_park_shortcut() {
    narrate "公園を横切る、細い近道がある。フェンスに、朝顔が、巻きついていた。"
    narrate "花は、まだ、眠そうに、すぼんでいる。"
    pause 0.5
}

# 最初の蝉（番外編18）
n_first_cicada() {
    narrate "どこかの木で、最初の蝉が、鳴きはじめた。"
    narrate "今日は、少し、間に合わなかった。それでも、ペダルは、止めない。"
    pause 0.5
}

# 帰り道（番外編18）
n_summer_return() {
    narrate "配り終えた帰り道、自販機で、冷たい麦茶を買う。"
    narrate "缶を額に当てると、一日ぶんの眠気が、すっと、遠のいた。"
    pause 0.5
}

# 風のなかの秋（番外編18）
n_cool_wind() {
    narrate "ある朝、風のなかに、秋が混じっていた。"
    narrate "同じ道なのに、空気の重さが、ちがう。"
    pause 0.5
}

# 落ち葉の道（番外編18）
n_leaf_road() {
    narrate "タイヤの下で、乾いた葉が、小さく、砕ける。"
    narrate "その音を、聞くためだけに、わざと、葉の多いほうを、選んだ。"
    pause 0.5
}

# 柿の木（番外編18）
n_persimmon() {
    narrate "古い家の庭に、柿の木がある。葉が落ちて、実だけが、枝に残っていた。"
    narrate "夜明け前の薄い青のなかで、橙色が、小さな灯りのように見えた。"
    pause 0.5
}

# 朝霧（番外編18）
n_fog() {
    narrate "霧の朝は、自転車のライトが、白い帯になって、前に伸びる。"
    narrate "その帯の先で、街が、ゆっくりと、輪郭を取りもどしていく。"
    pause 0.5
}

# 二階の窓（番外編18）
art_waving_window() {
    art_enabled || return 0
    local lines=(
        "      _______________"
        "     |  ___________  |"
        "     | |           | |"
        "     | |   ( ^ ) / | |"
        "     | |    /|    | |"
        "     | |___________| |"
        "     |_______________|"
        "         ~ 二階の窓 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 手を振る窓（番外編18）
n_wave() {
    art_waving_window
    narrate "二階の窓の、カーテンの隙間から、毎朝、誰かが、手を振る。"
    narrate "顔は、よく見えない。ただ、手のひらだけが、小さく、揺れている。"
    pause 0.5
}

# ベルの返事（番外編18）
n_bell() {
    narrate "返事の代わりに、ベルを、ちりん、と一度だけ鳴らす。"
    narrate "それが、ふたりのあいだの、決まりごとのように、なっていた。"
    pause 0.5
}

# 暗い窓（番外編18）
n_dark_window() {
    narrate "ある朝、その窓は、暗いままだった。"
    narrate "ベルを鳴らそうとした指が、行き場をなくして、ハンドルに戻った。"
    silence 2
    pause 0.5
}

# 窓が灯る（番外編18）
n_light_returns() {
    narrate "何日かして、また、その窓に、灯りがついた。"
    narrate "カーテンが揺れて、小さな手が、見えた。ベルが、いつもより、少し長く鳴った。"
    pause 0.5
}

# 霜の朝（番外編18）
n_frost() {
    narrate "霜が降りた朝は、自転車のサドルまで、白く、凍っていた。"
    narrate "手のひらで、ひとなでして、白いものを、払い落とす。"
    pause 0.5
}

# もう片方（番外編18）
n_other_glove() {
    narrate "台所の引き出しの奥から、手袋の、もう片方が、出てきた。"
    narrate "春から、ずっと、片方だけだった。やっと、ふたつ、そろった。"
    pause 0.5
}

# 白い息（番外編18）
n_white_breath() {
    narrate "息が、白くなる。吐いた息の中を、そのまま、自転車で通りぬける。"
    narrate "自分の吐いたものに、追いつくのが、おかしかった。"
    pause 0.5
}

# 凍った坂（番外編18）
n_icy_slope() {
    narrate "坂の途中が、凍っている。ここだけは、自転車を降りて、押して歩く。"
    narrate "急がない。この紙は、少しぐらい遅れても、ちゃんと、読まれる。"
    pause 0.5
}

# 年の暮れの束（番外編18）
n_year_end() {
    narrate "年の暮れの新聞は、広告が増えて、束が、ひとまわり、重い。"
    narrate "前かごが、きしむ。それでも、前へ、進んでいく。"
    pause 0.5
}

# 元日の朝刊（番外編18）
n_new_year() {
    narrate "元日の朝刊は、いつもより、ずっと、厚い。"
    narrate "街はしんと静まって、自転車の音だけが、道に、よく響いた。"
    pause 0.5
}

# 初雪（番外編18）
n_snow() {
    narrate "その朝、雪が降った。音が、すべて、雪に吸われていく。"
    narrate "世界じゅうが、耳をふさがれたように、静かだった。"
    pause 0.5
}

# 雪の朝の一本道（番外編18）
art_snowy_road() {
    art_enabled || return 0
    local lines=(
        "      *     .    *      .     *"
        "   .      *     .    *      ."
        "     ___________________________"
        "    /  .   .   .   .   .   .   /"
        "   /___________________________/"
        "        =o=o=o=o=o=o=o=o=o"
        "       ~ 雪の朝の一本道 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ひとすじの跡（番外編18）
n_tracks() {
    art_snowy_road
    narrate "白い道に、自分のタイヤの跡だけが、ひとすじ、のびていく。"
    narrate "ふり返ると、さっき通った場所が、もう、うすく埋まりはじめていた。"
    pause 0.5
}

# 玄関先の缶（番外編18）
n_door_can() {
    narrate "手を振る窓の家の、玄関先に、缶コーヒーが、置いてあった。"
    narrate "あたたかい。紙が貼ってある。「いつも、ありがとう」と、短く書いてあった。"
    pause 0.5
}

# あたたかい手（番外編18）
n_warm_hands() {
    narrate "缶を、両手で、包む。手袋の上からでも、ぬくもりが、しみてきた。"
    narrate "飲むのが、もったいなくて、しばらく、持ったまま、走った。"
    pause 0.5
}

# 同じ通り（番外編18）
n_same_street() {
    narrate "一年が経った。はじめて走ったときと、同じ通りを、走る。"
    narrate "空の色も、あの四月の朝と、同じ藍色だった。"
    pause 0.5
}

# また朝が来る（番外編18）
n_morning_comes() {
    narrate "紙は、誰かの玄関に、落ちる。そうして、街の一日が、また、はじまる。"
    narrate "明日も、暗いうちに、目覚ましが鳴るだろう。"
    narrate "夜と朝のあいだの、細い隙間を、また、走りぬけるために。"
    pause 0.8
}

# 小さな鉢（番外編19）
o_cover() {
    narrate "ここに、小さな鉢がある。窓辺の、日のあたる場所に。"
    narrate "同じ部屋に暮らす人たちが、ときどき、足を止めて、ながめる鉢。"
    narrate "これは、その鉢が、四つの季節をすごす、話。"
    pause 0.6
}

# 市場の片隅（番外編19）
o_market() {
    narrate "はじまりは、朝の市場の、いちばん端の、小さな台だった。"
    narrate "売り物の鉢は、どれも、似たような顔をして、ならんでいた。"
    narrate "そのなかの、ひとつだけが、なぜか、こちらを向いている気がした。"
    pause 0.5
}

# 紙袋のなか（番外編19）
o_paper_bag() {
    narrate "鉢は、紙袋に入れられて、膝の上で、バスに揺られた。"
    narrate "カーブのたびに、小さな葉が、袋の口から、こっそり、のぞいた。"
    pause 0.5
}

# 玄関で（番外編19）
o_doorway() {
    narrate "靴を脱ぎながら、同居人が、袋のなかの鉢を、のぞきこんだ。"
    narrate "「どこに置こうか」と、ふたりで、部屋じゅうを、見まわした。"
    pause 0.5
}

# 素焼きの鉢（番外編19）
art_clay_pot() {
    art_enabled || return 0
    local lines=(
        "           ( )"
        "          ( ' )"
        "           |||"
        "      _____|||_____"
        "     |_____________|"
        "      |           |"
        "      |___________|"
        "       ~ 小さな鉢 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SAKURA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 黒い土（番外編19）
o_soil() {
    art_clay_pot
    narrate "鉢のなかは、しっとりと、黒い土で、満たされていた。"
    narrate "指で、そっと触れる。冷たくて、やわらかくて、少しだけ、生きている匂いがした。"
    pause 0.5
}

# 窓辺の場所（番外編19）
o_sill() {
    narrate "場所は、窓辺に、決まった。朝の光が、いちばんに届く、あの場所。"
    narrate "布巾で、窓枠の埃を、ていねいに拭いてから、鉢を、そっと置いた。"
    pause 0.5
}

# 最初の水（番外編19）
o_first_water() {
    narrate "最初の水は、ゆっくり、ゆっくり、注いだ。"
    narrate "土が、水を飲む音が、したような気がした。"
    pause 0.5
}

# 挿したままの札（番外編19）
o_label() {
    narrate "土には、小さな札が、挿してあった。花の名前と、育て方が、書かれている。"
    narrate "それを抜かずに、そのままにしておくことにした。わからなくなったとき、頼れるように。"
    pause 0.5
}

# 朝の光（番外編19）
o_morning_sun() {
    narrate "翌朝、窓から入った光が、葉の一枚一枚を、透かしていた。"
    narrate "緑は、光に当たると、思っていたより、ずっと、明るい色をしていた。"
    pause 0.5
}

# 名前のない鉢（番外編19）
o_no_name() {
    narrate "花の名前は、札に、書いてある。けれど、この鉢には、まだ、名前がない。"
    narrate "呼ぶ名前があると、少しだけ、近い気がする。それを、決めるのは、まだ、先でいい。"
    pause 0.5
}

# 友人の一言（番外編19）
o_friend_remark() {
    narrate "遊びにきた友人が、窓辺の鉢に、目をとめた。"
    narrate "「いい場所に置いたね」と、それだけ、言った。それだけの言葉が、少し、うれしかった。"
    pause 0.5
}

# 最初の新芽（番外編19）
o_first_shoot() {
    narrate "ある朝、葉のつけ根に、小さな、淡い色の芽が、のぞいていた。"
    narrate "気づいたのは、同居人のほうが、先だった。「ねえ、見て」と、小声で呼ばれた。"
    pause 0.5
}

# 雨の窓（番外編19）
o_rain_window() {
    narrate "梅雨に入って、窓の外は、毎日、灰色になった。"
    narrate "窓ガラスを、雨粒がつたう。鉢は、その内側で、静かに、立っている。"
    pause 0.5
}

# 湿った空気（番外編19）
o_damp_air() {
    narrate "部屋の空気が、湿って、重い。洗濯物も、なかなか乾かない。"
    narrate "それでも、葉は、水を含んで、いつもより、つやつやして見えた。"
    pause 0.5
}

# 水のやりすぎ（番外編19）
o_too_much_water() {
    narrate "心配のあまり、毎日、水をやっていたら、土が、いつまでも、乾かなかった。"
    narrate "与えすぎることも、ときには、見守ることの、反対側にある。"
    pause 0.5
}

# 葉の上のかたつむり（番外編19）
art_snail_leaf() {
    art_enabled || return 0
    local lines=(
        "      ,-~~~-."
        "     ( @   ) )~~"
        "      '-___-'"
        "   =================="
        "      ~ 葉の上の客 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 葉の上の客（番外編19）
o_snail() {
    art_snail_leaf
    narrate "雨あがりの朝、葉の上に、小さなかたつむりが、のっていた。"
    narrate "ゆっくり、ゆっくり、光る道を、残しながら、すすんでいく。"
    pause 0.5
}

# 垂れた葉（番外編19）
o_droop() {
    narrate "一枚の葉が、くたりと、垂れさがった。昨日までは、ぴんと、立っていたのに。"
    silence 2
    narrate "見ているだけで、胸の奥が、少し、きゅっとした。"
    pause 0.5
}

# 指で確かめる（番外編19）
o_finger_test() {
    narrate "土に、指を第一関節まで、差し入れて、湿り気を、確かめてみる。"
    narrate "まだ、濡れている。今日は、水をやらないことに、した。待つことも、世話のひとつ。"
    pause 0.5
}

# 鉢をまわす（番外編19）
o_turn_pot() {
    narrate "光のほうへ傾いた茎を、まっすぐにするため、鉢を、半分だけ、まわした。"
    narrate "葉が、ゆっくり、新しい方角を向く。数日かかって、やっと、わかる変化。"
    pause 0.5
}

# 台所の鼻歌（番外編19）
o_humming() {
    narrate "台所から、同居人の鼻歌が、聞こえてくる。調子はずれの、でも、あたたかい歌。"
    narrate "その音が、窓辺まで届く。鉢にも、聞こえているのかもしれない。"
    pause 0.5
}

# 晴れ間（番外編19）
o_first_clear_day() {
    narrate "長い雨のあいだに、ひょっこり、晴れ間がのぞいた。"
    narrate "窓を開けると、湿った風と一緒に、光が、どっと流れこんできた。"
    pause 0.5
}

# 立ち直る葉（番外編19）
o_recovers() {
    narrate "垂れていた葉が、いつのまにか、ゆっくり、持ち上がっていた。"
    narrate "何も、特別なことは、していない。ただ、待った。それだけだった。"
    pause 0.5
}

# 強すぎる日差し（番外編19）
o_strong_sun() {
    narrate "夏の日差しは、窓辺の鉢には、少し、強すぎた。"
    narrate "午後になると、葉の縁が、ほんのり、茶色く、縮れはじめる。"
    pause 0.5
}

# レースの薄布（番外編19）
o_curtain() {
    narrate "窓に、薄いレースのカーテンを、かけてみた。光は、やわらいで、白く、ふんわり部屋に広がった。"
    narrate "鉢は、ほっとしたように、見えた。そう、思うことにした。"
    pause 0.5
}

# 夕方の水（番外編19）
o_evening_water() {
    narrate "水やりは、日が傾いてからにする。夕方の水は、土に、ゆっくり、しみていく。"
    narrate "窓の外で、蝉の声が、少しずつ、小さくなっていく。"
    pause 0.5
}

# 扇風機の風（番外編19）
o_fan() {
    narrate "扇風機の首が、ゆっくり、左右に揺れる。風が、窓辺まで届くたび、葉が、そろって、うなずいた。"
    narrate "同意しているようにも、眠そうなようにも、見えた。"
    pause 0.5
}

# 留守にする朝（番外編19）
o_leaving() {
    narrate "夏の終わり近く、数日、家をあけることになった。"
    narrate "出かける前に、鉢の水を、たっぷり、やった。それでも、出る足が、少し、重かった。"
    pause 0.5
}

# 隣への頼みごと（番外編19）
o_neighbor_note() {
    narrate "隣の部屋の人に、鉢の水やりを、お願いする紙を、ドアに貼った。"
    narrate "「窓辺の小さな鉢に、コップ一杯の水を」と、それだけ、書いた。"
    pause 0.5
}

# 帰った夜（番外編19）
o_return() {
    narrate "夜、戻ってきて、真っ先に、窓辺へ向かった。鉢は、変わらず、そこにいた。"
    narrate "土は、しっとりと、湿っていた。隣の人の、小さなメモが、窓枠に、置いてあった。"
    pause 0.5
}

# 来客の一言（番外編19）
o_visitor_remark() {
    narrate "夕方、訪ねてきた人が、窓辺を見て、「ずいぶん、大きくなったね」と、言った。"
    narrate "毎日見ていると、気づかない。外から来た人の目だけが、時間の長さを、教えてくれる。"
    pause 0.5
}

# 伸びる茎（番外編19）
o_stretching() {
    narrate "茎が、光を求めて、ぐん、と、伸びた。少し、頼りないくらいに、細く。"
    narrate "支えの棒を、そっと、添えた。縛らずに、寄りかからせるだけ。"
    pause 0.5
}

# 夜の窓辺（番外編19）
o_night_window() {
    narrate "夜の窓辺には、街の明かりが、遠い星のように、ちらばっている。"
    narrate "その光を、鉢の葉が、すこしだけ、受けとめていた。"
    pause 0.5
}

# 夕立（番外編19）
o_evening_storm() {
    narrate "突然の夕立で、窓の外が、一瞬で、暗くなった。"
    narrate "あわてて窓を閉めて、鉢を、部屋の奥へ移す。風が、カーテンを、ふくらませた。"
    pause 0.5
}

# 雨上がりの葉（番外編19）
o_after_storm() {
    narrate "雨が上がると、空は、洗われたように、澄んでいた。"
    narrate "鉢を、窓辺へ戻す。葉の上の水滴が、夕日を、ひとつずつ、抱いていた。"
    pause 0.5
}

# 秋の朝（番外編19）
o_cool_morning() {
    narrate "朝の空気に、ひんやりとした、透明さが、混じりはじめた。"
    narrate "窓を開けると、季節が、すっと、入れ替わっていた。"
    pause 0.5
}

# 鉢の底の根（番外編19）
o_roots() {
    narrate "鉢の底の穴から、白い根が、少しだけ、のぞいていた。"
    narrate "鉢の中は、もう、せまいのかもしれない。"
    pause 0.5
}

# ひとまわり大きな鉢（番外編19）
o_bigger_pot() {
    narrate "ひとまわり、大きな鉢を、買ってきた。素焼きの、温かい色の鉢。"
    narrate "「引っ越しだね」と、同居人が、笑った。"
    pause 0.5
}

# 植え替え（番外編19）
o_repot() {
    narrate "古い鉢を、逆さにして、とん、と軽く叩く。土の塊と一緒に、鉢の中身が、そっと抜けてきた。"
    narrate "白い根が、鉢の形に、ぐるりと、まわっていた。"
    pause 0.5
}

# 古い土の匂い（番外編19）
o_old_soil() {
    narrate "古い土は、一年ぶんの、いろいろな匂いが、した。"
    narrate "雨も、光も、鼻歌も、この中に、少しずつ、しみこんでいたのだろう。"
    pause 0.5
}

# 新しい土（番外編19）
o_new_soil() {
    narrate "新しい土を、根のまわりに、ふんわり、足していく。"
    narrate "指で、そっと押さえる。強すぎず、弱すぎず。ちょうど、手を握るくらいの、強さで。"
    pause 0.5
}

# 落ちた一枚（番外編19）
o_fallen_leaf() {
    narrate "植え替えのあと、古い葉が、一枚、はらりと、落ちた。"
    narrate "拾いあげて、しおりのように、本のあいだに、はさんだ。"
    pause 0.5
}

# 低い日差し（番外編19）
o_low_sun() {
    narrate "秋の太陽は、低い。部屋の奥まで、光が、ながく、伸びてくる。"
    narrate "窓辺の鉢の影が、床の上に、大きく、のびていた。"
    pause 0.5
}

# 冷える夜（番外編19）
o_cold_night() {
    narrate "夜が冷えこむようになった。窓ガラスのそばは、いちばん、寒い。"
    narrate "寝る前に、鉢を、そっと、部屋の内側へ、引き寄せた。"
    pause 0.5
}

# 曇ったガラス（番外編19）
o_foggy_glass() {
    narrate "朝、窓ガラスが、白く曇っていた。指で、小さな円を描くと、外の景色が、のぞいた。"
    narrate "その円の向こうに、鉢の葉が、ぼんやり、にじんで見えた。"
    pause 0.5
}

# 眠っている季節（番外編19）
o_resting() {
    narrate "冬の鉢は、あまり、水を飲まない。ほとんど、大きくならない。"
    narrate "眠っているのだと、思うことにした。春を、待っている眠り。"
    pause 0.5
}

# 葉の埃（番外編19）
o_dust() {
    narrate "年の暮れ、大掃除のついでに、一枚ずつ、葉の埃を、湿らせた布で、拭いた。"
    narrate "指先に、小さな緑の重みが、伝わる。葉は、少し、くすぐったそうだった。"
    pause 0.5
}

# それでも緑（番外編19）
o_still_green() {
    narrate "窓の外は、色の少ない、冬景色。"
    narrate "その中で、窓辺の緑だけが、小さく、けれど、はっきりと、そこにあった。"
    pause 0.5
}

# 小さな蕾（番外編19）
o_bud() {
    narrate "早春の朝、茎の先に、とても小さな蕾が、ひとつ、ついていた。"
    narrate "同居人を、起こして、ふたりで、息をひそめて、のぞきこんだ。"
    pause 0.5
}

# はじめての花（番外編19）
art_first_flower() {
    art_enabled || return 0
    local lines=(
        "          . * ."
        "         * (@) *"
        "          ' | '"
        "            |"
        "          __|__"
        "         |_____|"
        "       ~ ひらく朝 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_PINK}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ひらく朝（番外編19）
o_first_flower() {
    art_first_flower
    narrate "ある朝、蕾が、ほどけた。"
    silence 2
    narrate "音もなく、小さな花が、ひらいた。窓辺に、ほんの少し、春が、立ちあがった。"
    pause 0.6
}

# 窓辺の朝（番外編19）
o_morning_end() {
    narrate "光が、窓から、さしこむ。鉢の花が、その光を、ひとつ分だけ、受けとめている。"
    narrate "名前は、まだ、つけていない。けれど、もう、呼ぶ声は、決まっているような気がした。"
    narrate "今日も、窓辺の朝が、はじまる。"
    pause 0.8
}

# 公園の隅のベンチ（番外編20）
p_cover() {
    narrate "公園のいちばん奥、木の下に、ベンチがひとつ置かれている。"
    narrate "座る人も、通りすぎる人も、ここでは、ただ、ベンチの目に映るだけ。"
    narrate "これは、ある一年の、ベンチから見た公園の話。"
    pause 0.6
}

# 朝露（番外編20）
p_morning_dew() {
    narrate "夜のあいだに降りた露が、座面の板目に、細い線をひいた。"
    narrate "朝いちばんの光が、その線を、そっと、数えていく。"
    pause 0.5
}

# 最初に座る人（番外編20）
p_first_sitter() {
    narrate "いちばん早く来るのは、魔法瓶を提げた、おじいさん。"
    narrate "毎朝、おなじ端に、おなじ重さで、腰をおろす。"
    narrate "ベンチは、その重さで、季節のかわりを知る。"
    pause 0.5
}

# 剥げた塗料（番外編20）
p_paint_flake() {
    narrate "背もたれの深い緑は、ところどころ、剥げている。"
    narrate "その下から、もとの木の色が、のぞいていた。"
    narrate "剥げたところを、誰かの指が、ときどき、なぞっていく。"
    pause 0.5
}

# 足もとの鳩（番外編20）
p_pigeon() {
    narrate "足もとを、鳩が、行ったり来たりしている。"
    narrate "今日は、パンくずの落ちない日。それでも、鳩は、しばらく、動かない。"
    pause 0.5
}

# ふくらむつぼみ（番外編20）
p_cherry_buds() {
    narrate "頭の上の枝先が、ほんのり、赤みをおびている。"
    narrate "つぼみは、まだ、閉じたまま。けれど、閉じたまま、ふくらんでいく。"
    pause 0.5
}

# 花びらのベンチ（番外編20）
art_cherry_bench() {
    art_enabled || return 0
    local lines=(
        "      .  *   .   *  ."
        "    *   .  ' '  .   *"
        "     ______________"
        "    |______________|"
        "     |            |"
        "     |_|        |_|"
        "     ~ 花びらのベンチ ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SAKURA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 花びらの降る日（番外編20）
p_cherry_petals() {
    art_cherry_bench
    narrate "満開の日。花びらが、座面に、ひとつ、ふたつと、降りてくる。"
    narrate "座る人がいなくても、ベンチは、花の席になった。"
    pause 0.6
}

# となりの敷物（番外編20）
p_picnic_sheet() {
    narrate "ベンチのとなりに、色あせた敷物が、広げられた。"
    narrate "弁当箱が、ひとつ、ふたつ。ふたを開ける音が、春の空気に、よく響く。"
    pause 0.5
}

# 絵を描く子（番外編20）
p_sketch_child() {
    narrate "ベンチの端で、膝に画用紙をのせた子が、木を描いている。"
    narrate "幹は、まっすぐ。枝は、あんまり、まっすぐじゃない。"
    narrate "それでも、描き終えた絵を、ベンチに、立てかけて見せてくれた。"
    pause 0.5
}

# 転がってきたボール（番外編20）
p_lost_ball() {
    narrate "遠くから、ゴムのボールが、ころころ、転がってきた。"
    narrate "ベンチの脚に、こつんと、当たって、止まる。"
    narrate "取りに来る足音が、少し、遅れて、近づいてくる。"
    pause 0.5
}

# からすの見張り（番外編20）
p_crow() {
    narrate "背もたれの上に、からすが、止まった。"
    narrate "首を、ゆっくり、かしげて、公園じゅうを見わたす。"
    narrate "ベンチは、ひとときだけ、物見台になる。"
    pause 0.5
}

# にわか雨（番外編20）
p_rain_start() {
    narrate "一粒、二粒。にわか雨が、はじまった。"
    narrate "座面の色が、みるみる、濃くなっていく。"
    narrate "木の匂いが、ふっと、立ちのぼった。"
    pause 0.5
}

# ひとつの傘（番外編20）
p_shared_umbrella() {
    narrate "駆けこんできた二人が、ひとつの傘を、わけあって座った。"
    narrate "肩が、すこし、濡れている。どちらも、そのことを、言わない。"
    silence 2
    narrate "雨が弱まるまで、傘は、ひらいたままだった。"
    pause 0.5
}

# 濡れた座面（番外編20）
p_wet_seat() {
    narrate "雨のあとの座面は、まだ、しっとりしている。"
    narrate "ハンカチを一枚、そっと、敷いてから、腰をおろす人がいた。"
    narrate "ベンチは、その気づかいを、ちゃんと、覚えている。"
    pause 0.5
}

# 雀の水浴び（番外編20）
p_sparrow_bath() {
    narrate "雨あがり。ベンチの下の水たまりで、雀が、水浴びをしている。"
    narrate "羽をふるわせるたびに、小さな水の粒が、きらきら、飛ぶ。"
    pause 0.5
}

# 若葉の影（番外編20）
p_young_leaves() {
    narrate "桜は、いつのまにか、若葉にかわっていた。"
    narrate "その影が、座面の上を、ゆっくり、すべっていく。"
    narrate "影の動きで、昼が、近づいてくるのが、わかる。"
    pause 0.5
}

# 昼休みの人たち（番外編20）
p_lunch_workers() {
    narrate "正午。上着をかかえた人が、ベンチに、やってくる。"
    narrate "パンをひとつ、缶のお茶をひとつ。昼休みは、思ったより、みじかい。"
    narrate "食べ終えると、空を一度、見上げてから、立ちあがった。"
    pause 0.5
}

# 長い電話（番外編20）
p_long_call() {
    narrate "ベンチの端で、声をひそめて、電話をしている人がいる。"
    narrate "ときどき、笑う。ときどき、黙る。ときどき、空を見る。"
    narrate "話の中身は、ベンチには、わからない。わからなくて、いいと思う。"
    pause 0.5
}

# 泣いている人（番外編20）
p_crying_stranger() {
    narrate "うつむいたまま、肩をふるわせている人がいた。"
    narrate "ベンチは、何も、言えない。ただ、背中を、あずけさせておく。"
    silence 3
    narrate "しばらくして、その人は、深く息をして、立ちあがった。"
    pause 0.5
}

# 置かれた紙コップ（番外編20）
p_paper_cup() {
    narrate "座面の端に、紙コップが、置かれていた。"
    narrate "お茶は、まだ、半分、あたたかい。"
    narrate "飲みかけを置いて立ったのは、気づかいか、それとも、うっかりか。"
    pause 0.5
}

# 夏の熱（番外編20）
p_summer_heat() {
    narrate "夏の座面は、日に焼けて、触れないほど熱くなる。"
    narrate "座ろうとした人が、手をひっこめて、笑った。"
    narrate "ベンチも、少し、笑った気がした。"
    pause 0.5
}

# 蝉の声（番外編20）
p_cicada() {
    narrate "頭の上の幹で、蝉が、鳴きはじめた。"
    narrate "鳴き声は、音というより、空気そのものの、ふるえになる。"
    pause 0.5
}

# 木陰（番外編20）
p_shade() {
    narrate "木陰になる側の席は、いつのまにか、いちばん人気になった。"
    narrate "誰も、決めていない。けれど、座る順番は、なんとなく、できている。"
    pause 0.5
}

# 溶けるアイス（番外編20）
p_melting_ice() {
    narrate "座面に、アイスが、ひとしずく、落ちた。"
    narrate "白い線が、板目にそって、ゆっくり、流れていく。"
    narrate "持ち主は、笑いながら、ハンカチで、ていねいに拭いてくれた。"
    pause 0.5
}

# うちわの風（番外編20）
p_paper_fan() {
    narrate "うちわで、ゆっくり、あおぐ人がいる。"
    narrate "ぱた、ぱた、ぱた。一定の風が、蝉の声に、よくなじむ。"
    pause 0.5
}

# 夕涼み（番外編20）
p_evening_cool() {
    narrate "日が傾いて、座面の熱が、ようやく、やわらいだ。"
    narrate "それを知っているみたいに、人の足音が、すこしずつ、増えていく。"
    pause 0.5
}

# 夜の散歩（番外編20）
p_night_walker() {
    narrate "夜ふけ。散歩の途中の人が、ひと息つきに、座った。"
    narrate "足もとの影が、ふたつに、のびている。ひとつは、街灯の影。"
    pause 0.5
}

# 公園の街灯（番外編20）
art_park_lamp() {
    art_enabled || return 0
    local lines=(
        "          .-.   "
        "         ( o )  "
        "          '|'   "
        "           |    "
        "    _______|_______"
        "   |_______________|"
        "      ~ 夜の公園 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 灯りがともる（番外編20）
p_lamp_on() {
    art_park_lamp
    narrate "公園の街灯が、ぽつりと、ともった。"
    narrate "ベンチの輪郭が、夜の中に、やわらかく、うかびあがる。"
    pause 0.6
}

# 灯りに集まる虫（番外編20）
p_moths() {
    narrate "街灯のまわりを、小さな虫が、輪になって飛んでいる。"
    narrate "光のなかだけが、にぎやか。ベンチは、少し離れた、静かな席。"
    pause 0.5
}

# 夜の読書（番外編20）
p_night_reader() {
    narrate "街灯の下で、文庫本を、ひらいている人がいる。"
    narrate "ページをめくる音だけが、夜に、ぱら、と、のこる。"
    narrate "読み終えたら、きっと、遅い帰り道になる。"
    pause 0.5
}

# 秋のはじまりの風（番外編20）
p_autumn_wind() {
    narrate "ある朝、風が、すこし、乾いていた。"
    narrate "夏の湿り気が、どこかへ、抜けていった。"
    narrate "ベンチの板も、それを、感じとったように、きしんだ。"
    pause 0.5
}

# どんぐりの音（番外編20）
p_acorns() {
    narrate "ぽとん、と、座面に、どんぐりが落ちた。"
    narrate "ひとつ、ふたつ。転がって、足もとの土に、消えていく。"
    narrate "拾いに来る子どもの足音が、ひとつ、遅れて、とどいた。"
    pause 0.5
}

# 落ちていた手袋（番外編20）
p_dropped_glove() {
    narrate "背もたれの陰に、小さな手袋が、片方だけ、落ちていた。"
    narrate "毛糸の編み目が、ほんの少し、ほつれている。"
    narrate "ベンチは、持ち主の足音を、待つことにした。"
    pause 0.5
}

# 手袋を探す人（番外編20）
p_glove_returns() {
    narrate "夕方、急ぎ足で戻ってきた人がいた。"
    narrate "手袋を見つけると、ほっとして、胸に抱きしめた。"
    narrate "ありがとう、と、ベンチに向かって、小さく言った気がした。"
    pause 0.5
}

# 紅葉（番外編20）
p_red_leaves() {
    narrate "頭の上の葉が、赤く、色づいた。"
    narrate "座面の上に、葉の影が、まだらの模様を、描いている。"
    pause 0.5
}

# 刻まれた文字（番外編20）
p_carved_letters() {
    narrate "背もたれの裏に、小さな文字が、刻まれている。"
    narrate "ふたつの頭文字。かすれて、もう、ほとんど読めない。"
    narrate "刻んだ人たちが、いまも、仲良しかどうかは、ベンチは、知らない。"
    pause 0.5
}

# 老夫婦の席（番外編20）
p_old_couple() {
    narrate "午後三時。決まった時間に、老夫婦が、並んで座る。"
    narrate "二人は、ほとんど、話さない。話さなくても、座る位置は、毎日、同じ。"
    pause 0.5
}

# ひろげた将棋盤（番外編20）
p_game_board() {
    narrate "ベンチの中央に、小さな盤が、置かれた。"
    narrate "二人は、ほとんど、口をきかない。駒を打つ音だけが、乾いて響く。"
    narrate "勝ったほうも、負けたほうも、帰りは、同じ道を、歩いていく。"
    pause 0.5
}

# 夕方の鐘（番外編20）
p_dusk_bell() {
    narrate "遠くで、夕方の鐘が、鳴った。"
    narrate "それを合図に、公園から、人が、ひとり、またひとりと、引いていく。"
    pause 0.5
}

# 初霜（番外編20）
p_first_frost() {
    narrate "朝。座面に、薄く、霜が降りていた。"
    narrate "白い模様は、板目の形を、そのまま、写している。"
    narrate "最初に座る人が、手袋で、そっと、はらってくれた。"
    pause 0.5
}

# 雪の到来（番外編20）
p_first_snow() {
    narrate "音もなく、雪が、降りはじめた。"
    narrate "公園の輪郭が、すこしずつ、ぼやけていく。"
    silence 2
    narrate "ベンチも、白い、ひとつの形になった。"
    pause 0.5
}

# 雪のベンチ（番外編20）
art_snow_bench() {
    art_enabled || return 0
    local lines=(
        "     *   .   *   .   *"
        "    .   *   .   *   ."
        "     _.~~~~~~~~~~~~._"
        "    |_______________|"
        "     |             |"
        "     |_|         |_|"
        "     ~ 雪をのせて ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 雪をのせたベンチ（番外編20）
p_snow_seat() {
    art_snow_bench
    narrate "座面に、雪が、ふんわり、積もった。"
    narrate "誰も座らないベンチは、冬のあいだ、白い帽子を、かぶっている。"
    pause 0.6
}

# 雪の足あと（番外編20）
p_footprints() {
    narrate "ベンチの前に、足あとが、ふたすじ、続いている。"
    narrate "大きいのと、小さいの。ならんで、ゆっくり、遠ざかっていく。"
    pause 0.5
}

# 雪あそびの声（番外編20）
p_snowball_voices() {
    narrate "遠くから、子どもたちの笑い声が、聞こえてくる。"
    narrate "雪玉の当たる、ぽふ、という音。そのあとの、もっと大きな笑い声。"
    narrate "冬の公園は、静かなようで、案外、にぎやかだ。"
    pause 0.5
}

# 元日の朝（番外編20）
p_new_year() {
    narrate "元日の朝。まだ暗いうちに、人が、ひとり、やってきた。"
    narrate "ベンチの端で、手をこすりあわせながら、東の空を待っている。"
    narrate "空が、すこしずつ、明るくなっていく。"
    pause 0.5
}

# 雪どけ（番外編20）
p_thaw() {
    narrate "雪が、とけはじめた。"
    narrate "ぽたり、ぽたり、と、水が、板のあいだに、染みこんでいく。"
    narrate "春の音が、まだ、冬のなかに、混じっている。"
    pause 0.5
}

# 塗り直す人（番外編20）
p_repaint() {
    narrate "ある日、ハケを持った人が、やってきた。"
    narrate "剥げたところに、深い緑を、ていねいに、重ねていく。"
    narrate "ベンチは、じっとして、されるがままに、塗られている。"
    pause 0.5
}

# 新しい板（番外編20）
p_new_plank() {
    narrate "傷んでいた座面の一枚が、新しい板に、取りかえられた。"
    narrate "ひとつだけ、色の明るい板。まるで、継ぎはぎの笑顔のようだ。"
    pause 0.5
}

# また春（番外編20）
p_spring_again() {
    narrate "頭の上の枝に、ふたたび、つぼみが、ふくらみはじめた。"
    narrate "ベンチは、ちゃんと、覚えている。この次に、何が、来るのかを。"
    pause 0.5
}

# ベンチの一年（番外編20）
p_bench_end() {
    narrate "一年が、ひとまわりした。"
    narrate "何人が座ったのかは、ベンチは、数えていない。"
    narrate "ただ、また、誰かが、座りにくるのを、待っている。"
    pause 0.8
}

# 台所の小さなラジオ（番外編21）
q_cover() {
    narrate "古い台所の棚に、小さなラジオが、ひとつ置かれている。"
    narrate "夜がふけるほど、その小さな箱が、部屋の真ん中になる。"
    narrate "これは、ある夜の、ラジオから聞こえてくる声の話。"
    pause 0.6
}

# 棚の定位置（番外編21）
q_shelf() {
    narrate "棚の上、調味料の瓶のとなりが、ラジオの定位置だった。"
    narrate "布のカバーが、少し、色あせている。"
    pause 0.5
}

# アンテナの角度（番外編21）
q_antenna() {
    narrate "手をのばして、アンテナを、すうっと、引きのばす。"
    narrate "窓のほうへ、ほんの少し、傾けると、雑音が、すこし、やわらいだ。"
    pause 0.5
}

# スイッチの音（番外編21）
q_switch_click() {
    narrate "かちり、と、スイッチが、小さく鳴った。"
    narrate "あたたまるまでの、ほんの数秒。その数秒が、夜のはじまりの合図。"
    pause 0.5
}

# ラジオのダイヤル（番外編21）
art_radio_dial() {
    art_enabled || return 0
    local lines=(
        "   .----------------------."
        "   | 80  85  90  95 100   |"
        "   |  |   |   |   |   |   |"
        "   |  =========^=======  |"
        "   '----------------------'"
        "       ~ ダイヤル ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ダイヤルを回す（番外編21）
q_dial() {
    art_radio_dial
    narrate "指先で、目盛りを、ゆっくり、なぞっていく。"
    narrate "ざわ、ざわ、と、波のような音のなかに、人の声が、まぎれている。"
    pause 0.6
}

# ざらざらした雑音（番外編21）
q_static() {
    narrate "電波の合間に、ざらざらした音が、ひろがっている。"
    narrate "耳をすますと、雑音にも、濃いところと、うすいところがある。"
    pause 0.5
}

# 最初の声（番外編21）
q_first_voice() {
    narrate "ふいに、落ちついた声が、聞こえてきた。"
    narrate "夜のあいさつ。それだけで、台所の空気が、すこし、やわらいだ。"
    narrate "声の主の顔は、知らない。知らないから、安心して、聞ける。"
    pause 0.5
}

# やかんの音（番外編21）
q_kettle() {
    narrate "ラジオの声のそばで、やかんが、しゅんしゅん、鳴りはじめた。"
    narrate "二つの音が、重なって、ひとつの夜のBGMになる。"
    pause 0.5
}

# 湯気のたつカップ（番外編21）
q_cup_steam() {
    narrate "湯気の立つカップが、ラジオの前に、置かれた。"
    narrate "白い湯気が、ゆっくり、箱のまえを、横ぎっていく。"
    pause 0.5
}

# 番組のはじまり（番外編21）
q_program_opening() {
    narrate "短いオープニングの音が、流れる。"
    narrate "番組の名前は、ここには、書かない。誰の夜にも、ある番組だから。"
    narrate "声が、今夜も、ゆっくりと、語りはじめる。"
    pause 0.5
}

# 読まれる葉書（番外編21）
q_postcard_read() {
    narrate "遠くの誰かが書いた葉書が、読みあげられる。"
    narrate "句読点のひとつひとつまで、ていねいに、声になっていく。"
    narrate "見ず知らずの言葉が、台所の夜に、そっと、置かれた。"
    pause 0.5
}

# リクエスト（番外編21）
q_request_read() {
    narrate "リクエストが、読まれた。曲の名前は、ここには、書かない。"
    narrate "誰かが、誰かのために、えらんだ一曲。"
    narrate "送り主も、受けとる人も、きっと、同じ夜を、起きている。"
    pause 0.5
}

# ひとりの口ずさみ（番外編21）
q_hum_along() {
    narrate "曲に合わせて、小さく、鼻歌が、もれた。"
    narrate "音程は、すこし、あやしい。けれど、気持ちは、ちゃんと、のっている。"
    pause 0.5
}

# 明日の天気（番外編21）
q_weather_report() {
    narrate "声が、あしたの天気を、告げている。"
    narrate "明け方は、冷える。昼には、うすく晴れる。"
    narrate "聞き終えてから、洗濯物の予定を、そっと、組み直した。"
    pause 0.5
}

# 道路のお知らせ（番外編21）
q_road_notice() {
    narrate "夜の道路の情報が、淡々と、読みあげられる。"
    narrate "知らない交差点の名前が、頭のなかに、ぽつぽつと、地図を描く。"
    pause 0.5
}

# 夜勤の人へ（番外編21）
q_night_shift() {
    narrate "いま、働いている人へ、と、声が、言った。"
    narrate "短い、ねぎらいの言葉。それだけなのに、胸が、すこし、あたたかくなる。"
    pause 0.5
}

# 窓の外の灯り（番外編21）
q_window_view() {
    narrate "ラジオの声を聞きながら、窓の外を、ぼんやり、見る。"
    narrate "遠くの灯りが、ぽつぽつと、いくつか、起きている。"
    narrate "みんな、それぞれの夜を、ひとりずつ、過ごしている。"
    pause 0.5
}

# 電話の向こうの声（番外編21）
q_listener_call() {
    narrate "電話のつながった声が、ラジオに乗った。"
    narrate "すこし、緊張している。言葉が、ときどき、つかえる。"
    narrate "それを、番組の声が、ゆっくり、待ってくれていた。"
    pause 0.5
}

# ふたりの笑い声（番外編21）
q_shared_laugh() {
    narrate "ラジオのなかで、ふたつの笑い声が、重なった。"
    narrate "つられて、台所でも、思わず、ひとり、笑ってしまった。"
    pause 0.5
}

# 曲と曲のあいだ（番外編21）
q_between_songs() {
    narrate "一曲が終わって、次の曲が、はじまるまでのあいだ。"
    narrate "わずかな無音。その中に、部屋の音が、すべり込んでくる。"
    silence 2
    pause 0.5
}

# 小さな手（番外編21）
q_small_hand() {
    narrate "ある夜、眠れない子が、台所にやってきた。"
    narrate "背のびをして、ダイヤルに、小さな指を、のせる。"
    narrate "回しすぎて、声が、遠くなった。もう一度、そっと、戻した。"
    pause 0.5
}

# 祖母のラジオ（番外編21）
q_grandma_radio() {
    narrate "このラジオは、もとは、祖母の家に、あったもの。"
    narrate "ダイヤルの角が、すこし、すり減っているのは、祖母の指のせいだ。"
    narrate "同じ場所を、いま、別の指が、なぞっている。"
    pause 0.5
}

# うとうとする子（番外編21）
q_sleepy_child() {
    narrate "膝にもたれた子が、うとうと、しはじめた。"
    narrate "番組の声は、いつのまにか、子守唄のかわりになっている。"
    narrate "寝息が、ラジオの音に、すこし、重なった。"
    pause 0.5
}

# 眠れない夜（番外編21）
q_sleepless() {
    narrate "どうしても、眠れない夜が、ある。"
    narrate "布団を抜けだして、台所の灯りを、小さく、つけた。"
    narrate "ラジオのスイッチを入れると、誰かが、もう、起きていてくれた。"
    pause 0.5
}

# 書きかけの手紙（番外編21）
q_unsent_letter() {
    narrate "ラジオを流したまま、便せんに、向かっている。"
    narrate "書き出しの一行が、どうしても、決まらない。"
    narrate "声が、ふっと、背中を、押してくれたような気がした。"
    pause 0.5
}

# 放送中のランプ（番外編21）
art_onair_lamp() {
    art_enabled || return 0
    local lines=(
        "    .--------------."
        "    |  ON  AIR     |"
        "    |    (  *  )   |"
        "    '--------------'"
        "      ~ 放送中 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_HEART}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 時報（番外編21）
q_time_signal() {
    art_onair_lamp
    narrate "ぽん、ぽん、ぽん。時報が、鳴った。"
    narrate "夜は、ちゃんと、時間といっしょに、進んでいる。"
    pause 0.6
}

# 午前二時（番外編21）
q_two_oclock() {
    narrate "針は、とうに、真上を越えた。午前二時。"
    narrate "部屋の音が、ひとつずつ、小さくなっていく。"
    narrate "ラジオの声だけが、同じ大きさで、そこに、いてくれる。"
    pause 0.5
}

# 犬のため息（番外編21）
q_dog_sigh() {
    narrate "足もとで丸まっていた犬が、ふう、と、ため息をついた。"
    narrate "ラジオの声に、耳が、ぴくりと、動く。"
    pause 0.5
}

# 雨だれの音（番外編21）
q_rain_drip() {
    narrate "窓の外で、雨だれが、ぽつ、ぽつ、と、鳴っている。"
    narrate "ラジオの声と、すこしずれた、リズム。"
    narrate "ずれているのに、不思議と、心地よい。"
    pause 0.5
}

# 台所のラジオ（番外編21）
art_kitchen_radio() {
    art_enabled || return 0
    local lines=(
        "      /|"
        "     / |"
        "   .-----------------."
        "   |  ( o )   ::::: |"
        "   |         ::::: |"
        "   '-----------------'"
        "      ~ 台所のラジオ ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 古い箱の佇まい（番外編21）
q_old_radio() {
    art_kitchen_radio
    narrate "ラジオは、長い年月で、角が、すっかり、まるくなっている。"
    narrate "何人の夜を、聞いてきたのだろう。箱は、何も、答えない。"
    pause 0.6
}

# 周波数がずれる（番外編21）
q_drift_station() {
    narrate "ふと気づくと、声が、遠のいている。"
    narrate "周波数が、ほんの少し、ずれてしまったらしい。"
    narrate "雑音のなかで、声が、泳いでいる。"
    pause 0.5
}

# また見つける（番外編21）
q_found_again() {
    narrate "ダイヤルを、ほんの少し、戻した。"
    narrate "声が、ふたたび、はっきりと、聞こえてくる。"
    narrate "見つけたときの安心は、思っていたより、ずっと、大きかった。"
    pause 0.5
}

# 疲れた声（番外編21）
q_tired_voice() {
    narrate "夜が深まるにつれ、声に、ほのかな疲れが、まじってきた。"
    narrate "それでも、読みあげる言葉の調子は、ぶれない。"
    narrate "聞いているほうが、そっと、お茶を、足してあげたくなる。"
    pause 0.5
}

# 小さな咳払い（番外編21）
q_throat_clear() {
    narrate "ラジオから、小さな、咳払いが、聞こえた。"
    narrate "生放送でしか、聞こえない音。急に、声が、ぐっと近くなる。"
    pause 0.5
}

# ありがとうの葉書（番外編21）
q_thank_you_note() {
    narrate "一行だけの葉書が、読みあげられた。"
    narrate "「いつも、ありがとう。」それだけ。"
    narrate "それだけの言葉に、声が、すこし、詰まった気がした。"
    pause 0.5
}

# 手紙の主（番外編21）
q_lonely_listener() {
    narrate "ある手紙には、誰にも言えなかった気持ちが、書かれていた。"
    narrate "読みあげられる声は、責めることも、慰めすぎることもしない。"
    narrate "ただ、ゆっくり、受けとめて、次の曲へ、つないだ。"
    pause 0.5
}

# 誕生日のメッセージ（番外編21）
q_birthday_message() {
    narrate "今日が誕生日の人へ、と、声が、言った。"
    narrate "名前も、年も、知らない。それでも、台所で、小さく、拍手をした。"
    pause 0.5
}

# 季節の話（番外編21）
q_season_talk() {
    narrate "声が、季節の話を、はじめた。"
    narrate "朝晩の空気、咲いている花、店先にならぶ果物。"
    narrate "窓の外の季節が、ラジオの中の季節と、重なった。"
    pause 0.5
}

# 雪の便り（番外編21）
q_snow_news() {
    narrate "遠い町から、雪の便りが、届いた。"
    narrate "ここには、まだ、降っていない雪が、声のなかに、降っている。"
    pause 0.5
}

# 古い歌の記憶（番外編21）
q_old_tune_hum() {
    narrate "古い曲が、流れた。歌詞は、ここには、書かない。"
    narrate "ただ、その曲を聞いていた、ある夏の日が、ふっと、よみがえる。"
    narrate "記憶は、いつも、音といっしょに、やってくる。"
    pause 0.5
}

# 電池が弱る（番外編21）
q_battery_fade() {
    narrate "ラジオの声が、すこしずつ、かすれてきた。"
    narrate "電池が、そろそろ、弱ってきたらしい。"
    narrate "声が、息を、のんだように、細くなっていく。"
    pause 0.5
}

# 新しい電池（番外編21）
q_new_battery() {
    narrate "引き出しから、新しい電池を、取りだした。"
    narrate "ふたを開けて、入れかえる、短い音。"
    narrate "声が、ふたたび、くっきりと、よみがえった。"
    pause 0.5
}

# 空が白みはじめる（番外編21）
q_dawn_near() {
    narrate "窓の外が、うっすらと、明るみはじめた。"
    narrate "ラジオの声の調子も、いつのまにか、朝のほうへ、寄っている。"
    pause 0.5
}

# 鳥の声（番外編21）
q_first_birds() {
    narrate "窓の外で、鳥が、鳴きはじめた。"
    narrate "ラジオの声と、鳥の声が、ひとつの部屋で、重なった。"
    narrate "夜と朝が、同じ台所に、同時に、いる。"
    pause 0.5
}

# 最後の一時間（番外編21）
q_last_hour() {
    narrate "番組の、最後の一時間。"
    narrate "声が、ほんの少し、名残りおしそうに、聞こえる。"
    narrate "終わりを知っている夜は、いつもより、すこし、やさしい。"
    pause 0.5
}

# 別れの言葉（番外編21）
q_goodbye_words() {
    narrate "また明日、と、声が、言った。"
    narrate "約束というほど、強い言葉ではない。けれど、確かに、明日へ、つながっている。"
    pause 0.5
}

# 最後の曲（番外編21）
q_final_song() {
    narrate "今夜の、最後の曲が、流れはじめた。"
    narrate "曲の名前は、ここには、書かない。誰の朝にも、ある、曲だから。"
    narrate "音が、ゆっくり、窓の外の光に、溶けていく。"
    pause 0.5
}

# 放送の終わり（番外編21）
q_off_air() {
    narrate "声が、やんだ。ざあ、という、波のような音だけが、のこる。"
    narrate "放送は、終わった。夜も、そろそろ、終わる。"
    silence 2
    pause 0.5
}

# スイッチを切る（番外編21）
q_switch_off() {
    narrate "かちり、と、スイッチを、切った。"
    narrate "夜の音が、台所から、すうっと、引いていく。"
    narrate "ラジオは、またいつもの、棚の置きものに、戻った。"
    pause 0.5
}

# 朝の窓（番外編21）
art_dawn_window() {
    art_enabled || return 0
    local lines=(
        "    .----------------."
        "    |  \   |   /     |"
        "    |   \  |  /      |"
        "    |----( o )-------|"
        "    |    /  |  \     |"
        "    '----------------'"
        "      ~ 朝の窓 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 朝の台所（番外編21）
q_dawn_window() {
    art_dawn_window
    narrate "台所に、朝の光が、さしこんでくる。"
    narrate "ラジオは、静かに、棚の上で、次の夜を、待っている。"
    pause 0.8
}

# 路地の写真館（番外編22）
t_cover() {
    narrate "表通りから、一本入った路地に、小さな写真館がある。"
    narrate "ガラス戸の奥には、ずいぶん長いあいだ、同じ椅子が置かれている。"
    narrate "これは、その店が見てきた、いくつもの年月の話。"
    pause 0.6
}

# 色あせた看板（番外編22）
t_shop_sign() {
    narrate "軒先の看板は、日に焼けて、文字の縁が、白くなっている。"
    narrate "それでも、朝になると、ちゃんと、光の中に浮かびあがる。"
    pause 0.5
}

# 戸口の鈴（番外編22）
t_door_bell() {
    narrate "戸を引くと、頭の上で、小さな鈴が、ちりんと鳴った。"
    narrate "その音を聞くと、奥から、ゆっくりした足音が、近づいてくる。"
    pause 0.5
}

# 背景幕と腰かけ（番外編22）
art_photo_curtain() {
    art_enabled || return 0
    local lines=(
        "   ========================"
        "   |  ||  ||  ||  ||  ||  |"
        "   |  ||  ||  ||  ||  ||  |"
        "   |  ||  ||  ||  ||  ||  |"
        "   |  ||  ||  ||  ||  ||  |"
        "   |__||__||__||__||__||__|"
        "            (  o  )"
        "        ~ 背景幕と腰かけ ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 背景幕（番外編22）
t_curtain_backdrop() {
    art_photo_curtain
    narrate "撮影室には、淡い色の幕が、天井から床まで、垂れている。"
    narrate "その前に立つと、誰もが、少しだけ、背すじを伸ばす。"
    pause 0.6
}

# 丸い腰かけ（番外編22）
t_round_stool() {
    narrate "幕の前に、丸い腰かけが、ひとつ置かれている。"
    narrate "座面の革は、すり減って、うっすら、人のかたちに、へこんでいた。"
    pause 0.5
}

# 脚の長い三脚（番外編22）
t_tall_tripod() {
    narrate "三脚の脚は、細くて、長い。広げるたびに、ぎしりと、小さく鳴く。"
    narrate "主人は、その音を、準備ができた合図にしている。"
    pause 0.5
}

# 黒い布（番外編22）
t_black_cloth() {
    narrate "カメラの後ろに、黒い布が、ふわりと、かけられる。"
    narrate "布の中で、主人は、逆さまの景色を、じっとのぞきこむ。"
    narrate "世界が、いったん、ひっくり返ってから、ちょうどよく、収まる。"
    pause 0.5
}

# フラッシュ（番外編22）
art_flash_bulb() {
    art_enabled || return 0
    local lines=(
        "      .   .  |  .   ."
        "        .  .-|-.  ."
        "       --- (     ) ---"
        "        .  '-|-'  ."
        "      .   .  |  .   ."
        "        ~ ぱっと白い光 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# フラッシュの光（番外編22）
t_flash_bulb() {
    art_flash_bulb
    narrate "白い光が、ぱっと、部屋の隅まで走った。"
    narrate "ほんの一瞬のことなのに、目を閉じたあとも、光のかたちが、残っている。"
    pause 0.5
}

# 三つ数える声（番外編22）
t_count_three() {
    narrate "「はい、いきますよ。ひとつ、ふたつ。」"
    narrate "三つめは、いつも、声に出さない。みんなの息が、先に、とまるから。"
    pause 0.5
}

# 笑わない子（番外編22）
t_serious_child() {
    narrate "椅子に座った男の子は、口をきゅっと結んで、どうしても、笑わない。"
    narrate "お母さんが、何度も、顔の前で、手をひらひらさせる。"
    narrate "男の子は、ますます、まじめな顔に、なっていく。"
    pause 0.5
}

# 小鳥の笛（番外編22）
t_bird_whistle() {
    narrate "主人は、引き出しから、小さな笛を、とりだした。"
    narrate "ぴよ、と一声。男の子の目が、ほんの少し、丸くなる。"
    narrate "その瞬間が、いちばんいい顔だと、主人は、知っている。"
    pause 0.5
}

# 添えられた手（番外編22）
t_parent_hand() {
    narrate "後ろから、お母さんの手が、そっと、男の子の肩にのった。"
    narrate "写真には、手だけが、すこし、写りこんだ。"
    narrate "あとで、その手のほうを、いつまでも見ている人がいる。"
    pause 0.5
}

# 入学の朝（番外編22）
t_school_entry() {
    narrate "春の朝、新しい制服の子たちが、順番に、店の前に並ぶ。"
    narrate "袖口は、まだ、ちょっと、余っている。"
    narrate "大きめに仕立てた服は、これからの時間の、ぶんだ。"
    pause 0.5
}

# 詰襟の襟（番外編22）
t_stiff_collar() {
    narrate "詰襟のホックが、きっちり、のどもとまで、留まっている。"
    narrate "苦しそうな顔で、でも、胸だけは、まっすぐ、張っていた。"
    pause 0.5
}

# 婚礼の集合写真（番外編22）
t_wedding_group() {
    narrate "婚礼の日。親族が、幕の前に、ぎゅうぎゅうに、並ぶ。"
    narrate "後ろの列の人が、背のびをして、前の人の肩から、顔をのぞかせた。"
    narrate "全員が入るまで、主人は、何度も、一歩さがる。"
    pause 0.5
}

# ふるえる花束（番外編22）
t_trembling_bouquet() {
    narrate "花嫁の手の中で、小さな花束が、かすかに、ふるえている。"
    narrate "ふるえは、写真には、写らない。だから、主人は、そっと、声をかけた。"
    narrate "「大丈夫。ゆっくりで、いいですよ。」"
    pause 0.5
}

# 並んで座る二人（番外編22）
t_old_couple() {
    narrate "白髪の二人が、ひとつの長椅子に、並んで座った。"
    narrate "肩の間に、拳ひとつぶんの、すきまがある。"
    narrate "主人が何も言わないうちに、そのすきまは、ゆっくり、なくなった。"
    pause 0.5
}

# 五人家族の並び方（番外編22）
t_family_of_five() {
    narrate "五人家族は、並び方で、すこし、もめている。"
    narrate "背の順。年の順。結局、いちばん小さな子が、真ん中に、おさまった。"
    pause 0.5
}

# 目をつむった一枚（番外編22）
t_blinked_shot() {
    narrate "現像してみると、おじいさんだけが、目をつむっていた。"
    narrate "主人は、その一枚を、捨てずに、別の袋に入れておく。"
    narrate "あとで、きっと、誰かが、笑って、欲しがるから。"
    pause 0.5
}

# 撮りなおしの申し出（番外編22）
t_retake_offer() {
    narrate "「もう一枚、撮りなおしましょうか。」"
    narrate "おじいさんは、少し照れて、首をふった。"
    narrate "「いや、これがいい。わしらしい。」"
    pause 0.5
}

# 暗室の赤い灯（番外編22）
t_darkroom_lamp() {
    narrate "店の奥の小部屋に、赤い灯が、ひとつ、ともっている。"
    narrate "ここだけは、時計の針の音さえ、少し、遠くに聞こえた。"
    pause 0.5
}

# 現像液の盆（番外編22）
t_developer_tray() {
    narrate "浅い盆に、薬液が、静かに、ゆれている。"
    narrate "紙をそっと沈めると、水面が、ひとつ、息をした。"
    pause 0.5
}

# 浮かびあがる顔（番外編22）
t_face_appears() {
    narrate "白かった紙の上に、淡い影が、にじんでくる。"
    narrate "目。鼻。口。ゆっくり、ひとつずつ、顔が、そろっていく。"
    narrate "何度見ても、主人は、この瞬間に、小さく息をのむ。"
    pause 0.6
}

# 洗濯ばさみの列（番外編22）
t_clothespin_line() {
    narrate "水で洗った写真が、細い紐に、洗濯ばさみで、吊るされていく。"
    narrate "ぽたり、ぽたりと、しずくが、床のたらいを、鳴らした。"
    pause 0.5
}

# 薄い紙の袋（番外編22）
t_paper_sleeve() {
    narrate "乾いた写真は、薄い紙の袋に、一枚ずつ、おさめられる。"
    narrate "袋の隅には、鉛筆で、お客の名前と、日付。"
    narrate "字は、いつも、少しだけ、右に、傾いていた。"
    pause 0.5
}

# 受け取りの日（番外編22）
t_pickup_day() {
    narrate "約束の日、お客は、袋を、両手で受けとった。"
    narrate "店を出る前に、もう、中身をのぞいている。"
    narrate "外の光で見たほうが、きれいだと、誰もが、思うらしい。"
    pause 0.5
}

# 飾り窓（番外編22）
art_display_window() {
    art_enabled || return 0
    local lines=(
        "   .---------------------."
        "   | [..]   [....]  [..] |"
        "   | [..]   [....]  [..] |"
        "   |   [......]   [..]  |"
        "   '---------------------'"
        "     ~ 飾り窓の見本たち ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SAKURA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 飾り窓（番外編22）
t_display_window() {
    art_display_window
    narrate "表の飾り窓には、見本の写真が、斜めに、並べてある。"
    narrate "通りがかりの人が、ふと、立ちどまって、窓ガラスに、顔を近づける。"
    pause 0.6
}

# 日に焼けた見本（番外編22）
t_faded_sample() {
    narrate "窓の見本は、年々、少しずつ、色が、抜けていく。"
    narrate "青は、いちばん早く、消えた。いまは、淡い茶色の、人たち。"
    narrate "それでも、みんな、笑っている。"
    pause 0.5
}

# 足をとめる人（番外編22）
t_passerby_pause() {
    narrate "窓の前で、立ちどまった人が、しばらく、動かない。"
    narrate "見ているのは、見本ではなくて、ガラスに映った、自分の顔かもしれない。"
    pause 0.5
}

# 雨で客のない日（番外編22）
t_rainy_quiet() {
    narrate "雨の日は、客が、ほとんど、来ない。"
    narrate "主人は、幕の埃を、はたきで、ていねいに、払う。"
    narrate "ぱたぱた、ぱたぱた。雨音と、拍子が、すこし、合っていた。"
    pause 0.5
}

# 窓辺の猫（番外編22）
t_window_cat() {
    narrate "いつのまにか、飾り窓の隅に、猫が、丸くなっている。"
    narrate "見本の写真より、ずっと、堂々と、そこに座っていた。"
    pause 0.5
}

# 夏の暑さ（番外編22）
t_summer_heat() {
    narrate "夏の撮影室は、光の熱で、むっとする。"
    narrate "お客の額に、汗が、うっすら浮く。主人は、そっと、団扇で、風を送った。"
    pause 0.5
}

# 扇風機の首ふり（番外編22）
t_fan_swing() {
    narrate "古い扇風機が、ゆっくり、首をふっている。"
    narrate "右を向くたびに、幕が、ふわりと、息をする。"
    narrate "撮影の合間の、短い、涼しさ。"
    pause 0.5
}

# 祭りの日の行列（番外編22）
t_festival_lineup() {
    narrate "祭りの日。揃いの法被の人たちが、店の前に、勢ぞろいした。"
    narrate "太鼓を、抱えたまま、みんな、まじめな顔で、カメラを、見つめる。"
    narrate "笛の音だけが、遠くで、まだ、続いていた。"
    pause 0.5
}

# 旅立ちの記念（番外編22）
t_leaving_town() {
    narrate "春、ひとり、遠くの町へ、出ていく若者が、やってきた。"
    narrate "「向こうに、持っていきたいんです。」"
    narrate "声は、すこし、早口だった。"
    pause 0.5
}

# 台紙の細い文字（番外編22）
t_caption_ink() {
    narrate "台紙の下の隅に、細い文字で、店の名前が、入っている。"
    narrate "ペンの先を、軽く、離すように、書いた、まるい字。"
    pause 0.5
}

# 台帳の名前（番外編22）
t_ledger_names() {
    narrate "分厚い台帳に、毎日、お客の名前が、増えていく。"
    narrate "ページをめくる音は、季節ごとに、すこしずつ、違って聞こえた。"
    pause 0.5
}

# 原板の引き出し（番外編22）
art_negative_drawer() {
    art_enabled || return 0
    local lines=(
        "   +-------------------+"
        "   | [ ------ ]    (o) |"
        "   +-------------------+"
        "   | [ ------ ]    (o) |"
        "   +-------------------+"
        "   | [ ------ ]    (o) |"
        "   +-------------------+"
        "     ~ 年ごとの引き出し ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 引き出しの原板（番外編22）
t_negative_drawer() {
    art_negative_drawer
    narrate "棚の引き出しには、原板が、年ごとに、仕分けて、しまわれている。"
    narrate "ひとつの引き出しが、ひとつの年。"
    narrate "どれも、光に透かさなければ、顔は、見えない。"
    pause 0.6
}

# 光にかざす（番外編22）
t_hold_to_light() {
    narrate "主人は、ときどき、原板を、窓の光に、かざしてみる。"
    narrate "白と黒が、逆になった顔が、こちらを、見かえしてくる。"
    narrate "そのなかに、もう、会えない人もいる。"
    pause 0.5
}

# 日だまりの埃（番外編22）
t_dust_sunbeam() {
    narrate "午後の斜めの光が、撮影室の床に、四角い日だまりを、つくる。"
    narrate "舞いあがる埃が、ひとつずつ、金色に、光った。"
    pause 0.5
}

# 新しい機械の話（番外編22）
t_new_machine_talk() {
    narrate "ある日、問屋の人が、軽くて小さな、新しい機械の話を、していった。"
    narrate "主人は、うなずきながら、三脚の脚を、そっと、なでた。"
    pause 0.5
}

# 色のついた写真（番外編22）
t_first_color() {
    narrate "はじめて、色のついた写真が、仕上がってきた。"
    narrate "赤い着物の赤が、いまにも、紙から、にじみ出しそうだった。"
    narrate "主人は、しばらく、黙って、見入っていた。"
    pause 0.5
}

# 急ぎの焼き増し（番外編22）
t_rush_order() {
    narrate "「明日の朝までに、お願いできますか。」"
    narrate "主人は、時計を見て、袖をまくった。"
    narrate "その夜、暗室の赤い灯は、いつもより、長く、ともっていた。"
    pause 0.5
}

# 見習いの手つき（番外編22）
t_apprentice_hands() {
    narrate "見習いの若者が、はじめて、ひとりで、三脚を立てた。"
    narrate "脚の開きが、少し、そろっていない。主人は、黙って、見ている。"
    narrate "直すのは、一枚撮ったあとで、いい。"
    pause 0.5
}

# 主人の背中（番外編22）
t_owner_back() {
    narrate "黒い布の中へ、もぐりこむ主人の背中が、前より、丸くなった。"
    narrate "それでも、シャッターを押す指だけは、昔と、変わらない。"
    pause 0.5
}

# お茶の時間（番外編22）
t_after_tea() {
    narrate "撮影が終わったあとの、小さな、お茶の時間。"
    narrate "湯のみの湯気が、幕の前を、ゆるく、横切っていく。"
    narrate "お客は、その間も、まだ、少し、よそいきの顔をしていた。"
    pause 0.5
}

# 閉店の貼り紙（番外編22）
t_closing_notice() {
    narrate "ある朝、ガラス戸に、一枚の貼り紙が、貼られた。"
    narrate "文字は、短い。丁寧に、まっすぐに、書いてある。"
    narrate "読んだ人は、みんな、すこし、黙った。"
    pause 0.6
}

# 取りにこなかった写真（番外編22）
t_uncollected_prints() {
    narrate "棚の隅に、取りにこなかった写真の袋が、いくつか、残っていた。"
    narrate "主人は、一つずつ、日付を、たしかめて、埃を、拭く。"
    narrate "いつか、誰かが、思いだして、来てくれる日のために。"
    pause 0.5
}

# 最後の一枚（番外編22）
t_last_exposure() {
    narrate "最後の日、主人は、ひとりで、幕の前に、座ってみた。"
    narrate "カメラは、タイマーに、まかせた。"
    narrate "三つ数える声は、今日は、店じゅうの、静けさが、かわりに、言ってくれた。"
    pause 0.8
}

# 戸を閉める（番外編22）
t_door_closing() {
    narrate "戸を閉める前に、主人は、鈴を、ひとつ、鳴らしてみた。"
    narrate "ちりん。小さな音が、空っぽの撮影室に、まあるく、ひろがる。"
    narrate "鍵のまわる音のあと、路地は、ただの路地に、もどっていった。"
    pause 0.8
}

# アーケードの入口（番外編23）
u_cover() {
    narrate "駅から、少し歩くと、屋根のかかった商店街が、口をあけている。"
    narrate "夕方の光が、アーケードの奥まで、すうっと、差しこんでいた。"
    narrate "これは、ある夕暮れと、ある一年の、商店街の話。"
    pause 0.6
}

# シャッターの上がる音（番外編23）
u_shutters_rise() {
    narrate "夕方になると、いくつかの店が、シャッターを、がらがらと、上げる。"
    narrate "朝に開ける店と、夜に開ける店が、同じ道に、並んでいる。"
    pause 0.5
}

# 豆腐売りの鈴（番外編23）
u_tofu_bell() {
    narrate "遠くから、豆腐売りの鈴の音が、ちりん、ちりんと、近づいてくる。"
    narrate "その音を聞くと、台所の窓が、あちこちで、ひとつずつ、開く。"
    pause 0.5
}

# 魚屋の氷（番外編23）
u_fish_ice() {
    narrate "魚屋の台に、砕いた氷が、きらきら、敷きつめられている。"
    narrate "夕方の光を、いちばん、細かく、返しているのは、この店だった。"
    pause 0.5
}

# 値引きのシール（番外編23）
u_bargain_sticker() {
    narrate "夕方のはじまりに、惣菜屋の店先で、赤い値引きのシールが、貼られる。"
    narrate "貼る手と、待つ人の目が、同じ速さで、動いていた。"
    pause 0.5
}

# 木箱の猫（番外編23）
art_cat_crate() {
    art_enabled || return 0
    local lines=(
        "      ( =^.^= )"
        "      (   ~   )"
        "     .---------."
        "     | 八百屋  |"
        "     '---------'"
        "     ~ 木箱の店番 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 木箱の猫（番外編23）
u_crate_cat() {
    art_cat_crate
    narrate "八百屋の前の木箱の上に、猫が、ひとつ、ごろりと、座っている。"
    narrate "誰も、どかさない。猫は、たぶん、この店の、いちばん古い店番だ。"
    pause 0.6
}

# 花屋のバケツ（番外編23）
u_flower_buckets() {
    narrate "花屋の店先に、水を張ったバケツが、いくつも、並んでいる。"
    narrate "夕方になると、売れ残りの花が、少しだけ、安くなる。"
    narrate "家へ持って帰る一輪が、今日の、小さな、贅沢。"
    pause 0.5
}

# 自転車の鈴（番外編23）
u_bicycle_bell() {
    narrate "背中の方から、自転車の鈴が、ちりんと、鳴った。"
    narrate "人の波が、すっと、左右に、わかれる。"
    narrate "みんな、慣れた足どりで、よけて、また、もとの流れに、もどる。"
    pause 0.5
}

# 帰りの子どもたち（番外編23）
u_school_bags() {
    narrate "ランドセルが、かたかた、揺れながら、アーケードを、通りすぎていく。"
    narrate "どの店の前でも、ほんの少しだけ、足が、遅くなる。"
    pause 0.5
}

# コロッケの匂い（番外編23）
u_croquette_smell() {
    narrate "肉屋の揚げ場から、コロッケの匂いが、流れてくる。"
    narrate "紙に包まれた、熱い塊を、立ったまま、ふうふうして食べる人がいる。"
    narrate "商店街の、いちばん、正直な、夕ごはん。"
    pause 0.5
}

# 電器屋のテレビ（番外編23）
u_shop_television() {
    narrate "電器屋の店先で、テレビが、ひとつだけ、つけっぱなしになっている。"
    narrate "音は、小さい。それでも、足をとめて、見ている人が、何人かいた。"
    pause 0.5
}

# 時計屋の古い時計（番外編23）
u_clock_shop() {
    narrate "時計屋のガラスの向こうで、古い柱時計が、ゆっくり、振り子をふっている。"
    narrate "どの時計も、ほんの少しずつ、違う時刻を、さしていた。"
    narrate "それでも、誰も、困らない。"
    pause 0.5
}

# 本屋の立ち読み（番外編23）
u_bookshop_reader() {
    narrate "本屋の棚の前で、ひとり、背中を丸めて、立ち読みしている。"
    narrate "ページをめくる指だけが、ときどき、動く。"
    narrate "店の人は、見て見ぬふりをして、はたきを、かけつづけている。"
    pause 0.5
}

# 布団屋の綿（番外編23）
u_futon_cotton() {
    narrate "布団屋の奥で、綿を、ほぐす音が、ふわり、ふわりと、続いている。"
    narrate "道に、ほんの少しだけ、やわらかい匂いが、ただよってくる。"
    pause 0.5
}

# 米屋の秤（番外編23）
u_rice_scale() {
    narrate "米屋の秤の針が、ことん、と、ゆれて、止まる。"
    narrate "「ちょっと、おまけしとくよ。」と、いつもの声が、した。"
    pause 0.5
}

# 靴の修理屋（番外編23）
u_shoe_repair() {
    narrate "小さな靴の修理屋が、狭い間口で、かかとを、打ちつけている。"
    narrate "カン、カン、カン。釘の音が、一定の拍で、商店街の底に、響く。"
    pause 0.5
}

# 理髪店の赤と青（番外編23）
u_barber_pole() {
    narrate "理髪店の前で、赤と青の縞が、ゆっくり、回っている。"
    narrate "上へ上へと、登っていくように見えて、どこへも、行かない。"
    narrate "それが、なんとなく、安心だった。"
    pause 0.5
}

# 色あせた幟（番外編23）
u_faded_banner() {
    narrate "天井の梁から、色あせた幟が、何本も、さがっている。"
    narrate "大売出しの文字は、もう、ほとんど、読めない。"
    narrate "それでも、風が通ると、みんな、いっせいに、揺れた。"
    pause 0.5
}

# 提灯の列（番外編23）
art_lantern_row() {
    art_enabled || return 0
    local lines=(
        "   -o-----o-----o-----o-----o-"
        "    ( )   ( )   ( )   ( )   ( )"
        "    |#|   |#|   |#|   |#|   |#|"
        "    (_)   (_)   (_)   (_)   (_)"
        "      ~ 提灯のならぶ屋根 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_PINK}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 提灯を吊るす（番外編23）
u_lantern_hanging() {
    art_lantern_row
    narrate "祭りの前の日、梯子にのぼった人が、提灯を、ひとつずつ、吊るしていく。"
    narrate "下で支える人の手も、同じ高さまで、そっと、上がっていた。"
    pause 0.6
}

# 祭りの前の夜（番外編23）
u_festival_eve() {
    narrate "祭りの前の夜は、いつもより、少しだけ、遅くまで、店が開いている。"
    narrate "誰も、急がない。誰も、早く、帰りたがらない。"
    pause 0.5
}

# 太鼓の稽古（番外編23）
u_drum_practice() {
    narrate "集会所の奥から、太鼓の稽古の音が、どん、どんと、聞こえてくる。"
    narrate "最初は、ばらばら。でも、いつのまにか、拍が、そろってくる。"
    pause 0.5
}

# 浴衣の子（番外編23）
u_yukata_child() {
    narrate "浴衣を着せてもらった子が、袖を、ひらひらさせて、歩いている。"
    narrate "帯の結び目が、少し、斜めだった。"
    narrate "でも、本人は、世界でいちばん、きれいだと、思っている顔だ。"
    pause 0.5
}

# 金魚すくい（番外編23）
u_goldfish_scoop() {
    narrate "水を張った青い盆で、金魚が、くるりと、向きを変える。"
    narrate "紙の網は、すくう前に、もう、ほとんど、やぶれていた。"
    narrate "それでも、子どもは、あきらめずに、水面を、のぞいている。"
    pause 0.5
}

# 屋根にあたる雨（番外編23）
u_rain_on_roof() {
    narrate "ある日の夕方、雨が、アーケードの屋根を、たたきはじめた。"
    narrate "ぱらぱらが、ざあざあに、かわる。"
    narrate "道の人たちは、屋根の下で、少しだけ、声を、大きくして、話す。"
    pause 0.5
}

# 雨もりのバケツ（番外編23）
u_leak_bucket() {
    narrate "継ぎ目から、ひとすじ、雨もりが、落ちてくる。"
    narrate "下には、いつもの、青いバケツ。"
    narrate "ぽちゃん、ぽちゃん、と、拍子が、ちょっとだけ、ずれながら、続いた。"
    pause 0.5
}

# 停電（番外編23）
u_power_cut() {
    narrate "その夜、ふいに、商店街じゅうの灯りが、すっと、消えた。"
    narrate "冷蔵庫の音も、テレビの音も、いっしょに、とまる。"
    silence 2
    narrate "暗闇の中で、はじめて、みんなの、息づかいが、聞こえた。"
    pause 0.5
}

# 蝋燭の灯（番外編23）
art_candle_stall() {
    art_enabled || return 0
    local lines=(
        "          )"
        "         ( )"
        "         |#|"
        "       .-----."
        "       | ___ |"
        "       '-----'"
        "     ~ 小さな炎 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 蝋燭の灯（番外編23）
u_candle_lit() {
    art_candle_stall
    narrate "どこかの店で、誰かが、蝋燭を、一本、ともした。"
    narrate "小さな炎が、棚の影を、ゆらゆらと、壁に、のばしていく。"
    pause 0.6
}

# 暗闇の声かけ（番外編23）
u_dark_voices() {
    narrate "「そっち、大丈夫かい。」「うちは、平気。」"
    narrate "暗い通りの、あちこちから、声が、行き交う。"
    narrate "顔が、見えない分だけ、声は、やさしく、聞こえた。"
    pause 0.5
}

# 灯りのもどる瞬間（番外編23）
u_light_returns() {
    narrate "ぱっと、電気が、もどった。看板が、いっせいに、まばたきする。"
    narrate "みんな、まぶしそうに、目を細めて、すこし、笑った。"
    narrate "誰も、蝋燭を、すぐには、吹き消さなかった。"
    pause 0.5
}

# 吹きこんだ落ち葉（番外編23）
u_blown_leaves() {
    narrate "秋の風に、乗って、落ち葉が、アーケードの中まで、入りこんできた。"
    narrate "かさ、こそ、と、足もとで、小さな音を立てる。"
    narrate "掃く人は、今日は、すこし、のんびり、箒を、使っていた。"
    pause 0.5
}

# 焼き芋の車（番外編23）
u_roasted_potato() {
    narrate "石焼き芋の車が、のろのろと、通りを、流していく。"
    narrate "節をつけた呼び声が、屋根に、ほんのり、反響する。"
    narrate "買った人の手の中で、紙袋が、じんわり、温かい。"
    pause 0.5
}

# 北風のアーケード（番外編23）
u_north_wind() {
    narrate "冬の北風が、アーケードの端から、まっすぐ、吹きこんでくる。"
    narrate "みんな、襟を、立てて、首を、すくめて、歩く。"
    narrate "それでも、足は、いつもの店の前で、自然に、とまる。"
    pause 0.5
}

# 正月飾り（番外編23）
u_new_year_decor() {
    narrate "年の瀬、どの店の戸口にも、小さな松と、紅白の飾りが、かかる。"
    narrate "同じものを、みんな、少しずつ、違うかたちで、飾っている。"
    pause 0.5
}

# 餅つきの湯気（番外編23）
u_mochi_steam() {
    narrate "店の前の空き地で、餅つきが、はじまった。"
    narrate "杵が、ぺたん、ぺたんと、落ちるたびに、白い湯気が、ふわっと、上がる。"
    narrate "寒さの中の、そこだけ、春みたいに、あたたかい。"
    pause 0.5
}

# 雪の朝の商店街（番外編23）
u_snow_morning() {
    narrate "雪の降った朝の、アーケードの外側は、まっしろに、静まりかえっていた。"
    narrate "屋根の下だけが、ふだんどおりの、色をしている。"
    pause 0.5
}

# 雪かき（番外編23）
u_snow_shoveling() {
    narrate "店の人たちが、順番に、店先の雪を、かいていく。"
    narrate "となりの店の前まで、つい、一緒に、かいてしまう。"
    narrate "誰も、そのことには、触れない。"
    pause 0.5
}

# 春の売り出し（番外編23）
u_spring_flags() {
    narrate "春になると、赤い旗が、風に、はたはたと、鳴る。"
    narrate "売り出しの声は、冬のあいだより、ひとまわり、軽かった。"
    pause 0.5
}

# 新しい店の開店（番外編23）
u_new_shop_open() {
    narrate "シャッターの降りたままだった一軒に、新しい看板が、かかった。"
    narrate "花輪が、ふたつ。まだ、ペンキの匂いが、かすかに、残っている。"
    narrate "近所の人が、順番に、顔を、のぞかせにいく。"
    pause 0.5
}

# 閉まる店の貼り紙（番外編23）
u_closing_thanks() {
    narrate "別の一軒には、ささやかな、お礼の貼り紙が、貼られていた。"
    narrate "長いあいだ、ありがとうございました、と、少し、かすれた字で。"
    narrate "通る人は、みんな、足を、ゆるめて、読んでいく。"
    pause 0.6
}

# 店番のおじいさん（番外編23）
u_old_shopkeeper() {
    narrate "文房具屋の奥で、おじいさんが、新聞を、広げたまま、うつらうつらしている。"
    narrate "客が来ると、まぶたが、ゆっくり、持ちあがる。"
    narrate "「はい、いらっしゃい。」声は、いつも、はっきりしていた。"
    pause 0.5
}

# 孫のお手伝い（番外編23）
u_grandchild_helper() {
    narrate "学校帰りの孫が、店先の台に、背のびして、鉛筆を、並べている。"
    narrate "並べ方は、正直、少し、変だった。"
    narrate "おじいさんは、なおさずに、そのままにしておく。"
    pause 0.5
}

# 猫の昼寝（番外編23）
u_cat_nap() {
    narrate "昼さがり、木箱の猫は、前足をそろえて、目を、細くしている。"
    narrate "買いものの人が、いくら、行き来しても、尻尾の先だけが、ぴくりと動く。"
    pause 0.5
}

# 夕方の放送（番外編23）
u_town_announce() {
    narrate "天井のスピーカーから、夕方の放送が、少し、割れた声で、流れる。"
    narrate "「そろそろ、お帰りの時間です。」"
    narrate "それを合図に、シャッターを、半分だけ下ろす店が、ちらほら、現れる。"
    pause 0.5
}

# 五時の鐘（番外編23）
u_five_chime() {
    narrate "どこか、遠くで、五時の鐘が、鳴った。"
    narrate "アーケードの中の人たちは、一瞬だけ、みんな、同じ方向を、見あげる。"
    narrate "それから、また、何ごともなかったように、歩きだした。"
    pause 0.5
}

# 一軒ずつ灯る（番外編23）
u_lights_in_turn() {
    narrate "夕闇が、濃くなるにつれて、店の灯りが、一軒ずつ、ともっていく。"
    narrate "最初は、豆腐屋。つぎに、花屋。それから、パン屋。"
    narrate "順番は、毎日、ほとんど、変わらない。"
    pause 0.6
}

# ガラスに映る（番外編23）
u_glass_reflection() {
    narrate "店のガラスに、通りの灯りと、人の影が、重なって、映っている。"
    narrate "どれが、中で、どれが、外か、少しの間、わからなくなる。"
    pause 0.5
}

# 屋根の隙間の空（番外編23）
u_sky_gap() {
    narrate "アーケードの継ぎ目から、細く、夕空が、のぞいている。"
    narrate "藍色が、ほんの少し、混ざりはじめた空に、いちばん星が、ひとつ。"
    pause 0.5
}

# 最後の客（番外編23）
u_last_customer() {
    narrate "閉店まぎわの惣菜屋に、息を切らした人が、駆けこんできた。"
    narrate "「まだ、ありますか。」「ちょうど、ひとつだけ、残ってるよ。」"
    narrate "包みを受けとる両手が、ほっと、ゆるんだ。"
    pause 0.5
}

# 最後に灯る店（番外編23）
art_last_shop() {
    art_enabled || return 0
    local lines=(
        "   ######  .-----------.  ######"
        "   ######  |  *  *  *  |  ######"
        "   ######  |  あかり   |  ######"
        "   ######  '-----------'  ######"
        "     ~ 最後に灯る店 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 最後に灯る店（番外編23）
u_last_shop_lit() {
    art_last_shop
    narrate "ほとんどの店が、シャッターを、下ろしたあとも、一軒だけ、灯りがついている。"
    narrate "奥で、店の人が、静かに、明日の仕込みを、している。"
    pause 0.6
}

# 夜のアーケード（番外編23）
u_arcade_night() {
    narrate "夜の商店街は、昼間の声を、全部、屋根の内側に、しまいこんでいる。"
    narrate "明日の朝、また、同じ場所から、少しずつ、出てくる。"
    narrate "シャッターの音が、ひとつ、遠くで、がらんと、鳴った。"
    pause 0.8
}

# 路地の煙突（番外編24）
v_cover() {
    narrate "夕方の路地の奥に、背の高い煙突が、一本、空へ向かって立っている。"
    narrate "その根もとの、小さな建物が、町内の銭湯だ。"
    narrate "これは、その湯気がくぐってきた、ひと巡りの季節の話。"
    pause 0.6
}

# 藍色ののれん（番外編24）
v_noren() {
    narrate "入口にさがる藍色ののれんが、風に、ゆれている。"
    narrate "白く染めぬかれた一文字が、見えたり、隠れたり、する。"
    pause 0.5
}

# 木の下駄箱（番外編24）
v_shoe_lockers() {
    narrate "木の札のついた下駄箱は、どの番号も、角が、まるくなっている。"
    narrate "長いあいだ、たくさんの手が、同じ札を、そっと、抜いてきたから。"
    pause 0.5
}

# 番台の人（番外編24）
v_counter_seat() {
    narrate "高い番台に座る人は、入ってくる顔を、ひとりずつ、見おぼえている。"
    narrate "「今日は、ちょっと、早いね。」それだけで、挨拶は、すんでしまう。"
    pause 0.5
}

# 小銭の皿（番外編24）
v_coin_dish() {
    narrate "木の小皿に、硬貨が、からん、と、やわらかく鳴った。"
    narrate "数えなくても、合っていると、お互いに、わかっている。"
    pause 0.5
}

# 脱衣所の籐かご（番外編24）
v_changing_room() {
    narrate "脱衣所の棚には、籐のかごが、ずらりと、口を上に向けて並んでいる。"
    narrate "ひとつずつ、持ち主の来る時間を、待っているように見える。"
    pause 0.5
}

# 古い体重計（番外編24）
v_old_scale() {
    narrate "針の大きな体重計は、乗るたびに、ぐらりと、揺れてから、答えを出す。"
    narrate "数字を見て、笑う人もいれば、見なかったことにする人もいる。"
    pause 0.5
}

# 四分遅れの大時計（番外編24）
v_wall_clock() {
    narrate "壁の大きな時計は、いつも、四分だけ、遅れている。"
    narrate "誰も、直そうとしない。その四分に、みんな、少し、助けられている。"
    pause 0.5
}

# ならんだ蛇口（番外編24）
v_faucet_row() {
    narrate "洗い場の壁には、蛇口が、ずらりと並んでいる。"
    narrate "どの蛇口の前にも、小さな椅子が、ひとつずつ、伏せて置いてある。"
    pause 0.5
}

# 桶の音（番外編24）
v_wooden_bucket() {
    narrate "洗い場の床に、桶を置くと、かこん、と、乾いたよい音がする。"
    narrate "広い天井に、その音が、ひとつだけ、ゆっくり、のぼっていく。"
    pause 0.5
}

# 湯気の天井（番外編24）
v_steam_ceiling() {
    narrate "高い天井では、湯気が、集まって、雫になる。"
    narrate "ときどき、ぽつりと、湯船のまんなかへ、落ちてくる。"
    narrate "波紋は、誰にも気づかれずに、ゆっくり、ひろがって、消える。"
    pause 0.5
}

# 壁の絵（番外編24）
art_bath_mural() {
    art_enabled || return 0
    local lines=(
        "   ================================"
        "   |   .      *        .          |"
        "   |        ^            ^^^      |"
        "   |      ^^^^^        ^^^^^^^    |"
        "   |    ^^^^^^^^^    ^^^^^^^^^^^  |"
        "   |  ~~~~~~~~~~~~~~~~~~~~~~~~~~  |"
        "   ================================"
        "           ~ 壁の山の絵 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 壁の絵（番外編24）
v_mural() {
    art_bath_mural
    narrate "浴場の奥の壁には、青い山と、白い雲の絵が、いっぱいに描かれている。"
    narrate "何度も塗りなおされて、雲の縁は、すこし、やわらかい。"
    pause 0.6
}

# かけ湯（番外編24）
v_first_splash() {
    narrate "湯船に入る前に、かけ湯を、ひとつ。"
    narrate "あたたかさは、足先から、ゆっくり、上へのぼっていく。"
    pause 0.5
}

# 熱い湯（番外編24）
v_hot_tub() {
    narrate "奥の湯船は、いちばん、熱い。"
    narrate "先に入っていた人が、目だけで、「どうぞ」と、うなずいた。"
    narrate "そろそろと、肩まで沈むと、思わず、長い息が出る。"
    pause 0.5
}

# ぬるい湯（番外編24）
v_mild_tub() {
    narrate "手前の湯船は、ぬるめ。"
    narrate "熱いのが苦手な人たちが、ひっそりと、並んで、目を細めている。"
    pause 0.5
}

# はじめての銭湯（番外編24）
v_childs_first() {
    narrate "祖父に手を引かれた小さな子が、広い浴場に、入ってきた。"
    narrate "天井の高さと、湯気の白さに、目が、まんまるになる。"
    narrate "「こわくないよ。」と祖父が言うと、子は、ぎゅっと、手を握りかえした。"
    pause 0.5
}

# 浮かぶあひる（番外編24）
v_floating_duck() {
    narrate "子の手から離れた、あひるのおもちゃが、湯の上を、ゆっくり、流れていく。"
    narrate "追いかける子と、見守る祖父の間を、湯気が、ふわりと、通りすぎた。"
    pause 0.5
}

# 頭の上のタオル（番外編24）
v_towel_on_head() {
    narrate "たたんだタオルを、頭にのせた人が、湯船の縁で、ひと休みしている。"
    narrate "タオルは、落ちない。長い年月が、その置き方を、教えている。"
    pause 0.5
}

# 湯船の世間話（番外編24）
v_tub_talk() {
    narrate "湯船のあちこちで、世間話が、はじまる。"
    narrate "天気の話。八百屋の話。孫の話。"
    narrate "ぜんぶ、湯気の中で、ゆるやかに、まじりあって、まるくなる。"
    pause 0.5
}

# 鼻歌のこだま（番外編24）
v_echo_hum() {
    narrate "誰かの鼻歌が、広い浴場の壁に、当たって、返ってくる。"
    narrate "少しだけ、上手になって。"
    narrate "歌っている本人は、気づかないふりを、している。"
    pause 0.5
}

# 夏のまだ明るい時間（番外編24）
v_summer_afternoon() {
    narrate "夏は、まだ、空が青いうちに、のれんが出る。"
    narrate "高い窓から、四角い光が、湯面へ、ななめに、さしこんでいる。"
    pause 0.5
}

# 水風呂（番外編24）
v_cold_tub() {
    narrate "汗をかいた人が、冷たい浴槽の前で、ひとつ、大きく息をすった。"
    narrate "そっと、肩までつかる。しばらくして、ぷはっと、笑う。"
    pause 0.5
}

# 首ふりの扇風機（番外編24）
v_fan_turn() {
    narrate "脱衣所の扇風機は、ゆっくり、首をふっている。"
    narrate "順番に、ひとりずつ、風を分けてあげるみたいに。"
    pause 0.5
}

# 牛乳びん（番外編24）
art_milk_bottle() {
    art_enabled || return 0
    local lines=(
        "       __       __       __"
        "      [__]     [__]     [__]"
        "      |  |     |  |     |  |"
        "      |牛|     |珈|     |果|"
        "      |乳|     |琲|     |実|"
        "      |__|     |__|     |__|"
        "        ~ よく冷えたびん ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 冷たい牛乳びん（番外編24）
v_milk_bottle() {
    art_milk_bottle
    narrate "風呂上がりの冷蔵庫には、よく冷えたびんが、整列している。"
    narrate "コーヒー牛乳、フルーツ牛乳、白い牛乳。選ぶ時間も、楽しみのうち。"
    pause 0.6
}

# 紙のふた（番外編24）
v_paper_cap() {
    narrate "びんの紙ぶたは、小さな針で、くっと、持ちあげる。"
    narrate "ぽん、と開いた音と、すっと立つ冷気が、風呂上がりの合図になる。"
    pause 0.5
}

# 脱衣所の長椅子（番外編24）
v_long_bench() {
    narrate "脱衣所の長椅子には、湯上がりの人たちが、並んで、腰をおろしている。"
    narrate "誰も話さない。でも、気まずさは、どこにもない。"
    pause 0.5
}

# 古い揺れる椅子（番外編24）
v_massage_chair() {
    narrate "硬貨を入れる、古いマッサージ椅子が、ぶるぶる、震えはじめる。"
    narrate "少し頼りないくらいの揺れが、ちょうどよく、眠気を連れてくる。"
    pause 0.5
}

# 窓の落ち葉（番外編24）
v_autumn_leaf() {
    narrate "秋になると、高い窓のガラスに、落ち葉が、一枚、はりつく。"
    narrate "湯気の向こうに、赤い影だけが、にじんで見える。"
    pause 0.5
}

# 薪の山（番外編24）
v_wood_pile() {
    narrate "建物の裏には、乾いた木材が、きれいに、積み上げられている。"
    narrate "切り口の輪が、ぜんぶ、同じ方向を、向いていた。"
    pause 0.5
}

# 釜をたく人（番外編24）
v_boiler_keeper() {
    narrate "お客より早く、釜の前で、火の具合をみる人がいる。"
    narrate "額の汗を、首のタオルで、ぬぐう。炎の色で、湯の機嫌が、わかるのだそうだ。"
    pause 0.5
}

# 煙突の煙（番外編24）
art_bath_chimney() {
    art_enabled || return 0
    local lines=(
        "          ( ( (  "
        "           ) ) )"
        "          (  (  "
        "          | ||"
        "          | ||"
        "      ____| ||____"
        "      |  ゆ     |"
        "      |_________|"
        "     ~ 煙突の煙 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 煙突の煙（番外編24）
v_chimney_smoke() {
    art_bath_chimney
    narrate "煙突から、白い煙が、まっすぐ、夕空へ、立ちのぼっていく。"
    narrate "路地の人たちは、その煙を見ると、今日が、もう少しで終わると、知る。"
    pause 0.6
}

# 冷えた朝のタイル（番外編24）
v_cold_tile() {
    narrate "開店前の洗い場は、ひんやりと、静かだ。"
    narrate "タイルの目地に、昨夜の湯気の名残が、うっすら、光っている。"
    pause 0.5
}

# 冬至のゆず（番外編24）
v_citrus_bath() {
    narrate "冬至の日。湯船いっぱいに、ゆずが、浮かんでいる。"
    narrate "ぶつかりあって、ころころ、と小さな音をたてる。"
    pause 0.5
}

# 湯気にまじる香り（番外編24）
v_citrus_scent() {
    narrate "湯気にまじった、ゆずの香りが、窓のすきまから、外へ出ていく。"
    narrate "寒い路地を歩く人が、ふと、立ちどまって、鼻をひくつかせる。"
    pause 0.5
}

# 窓の外の雪（番外編24）
v_snow_window() {
    narrate "雪の日。湯船から見あげた、高い窓の向こうを、白い粒が、ゆっくり、落ちていく。"
    narrate "外は、きっと、とても静か。ここも、同じくらい、静かだった。"
    pause 0.5
}

# 赤い頬の帰り道（番外編24）
v_red_cheeks() {
    narrate "湯上がりの頬を、赤くした人たちが、のれんをくぐる。"
    narrate "夜の空気に、ふっと、白い息がまじった。"
    pause 0.5
}

# 石けん箱の音（番外編24）
v_soap_box() {
    narrate "桶の中の石けん箱が、からからと、鳴る。"
    narrate "その音で、誰かが、帰り支度を、はじめたのが、わかる。"
    pause 0.5
}

# 古いドライヤー（番外編24）
v_old_dryer() {
    narrate "壁のドライヤーは、重くて、少し、うなる。"
    narrate "でも、髪の根もとまで、ちゃんと、あたたかい。"
    pause 0.5
}

# 常連の定位置（番外編24）
v_regular_spot() {
    narrate "いつも、同じ蛇口の前に、座る人がいる。"
    narrate "ほかが空いていても、そこへ、まっすぐ、歩いていく。"
    narrate "決まった場所があることを、あたたかさと、呼ぶのかもしれない。"
    pause 0.5
}

# 話し声のない夜（番外編24）
v_quiet_night() {
    narrate "遅い時間の浴場には、誰も、話さない夜がある。"
    narrate "水のしたたる音だけが、ゆっくり、時間を数えている。"
    pause 0.5
}

# 忘れもの棚（番外編24）
v_left_behind() {
    narrate "脱衣所の隅に、忘れもの棚がある。"
    narrate "片方だけの手袋。小さなくし。誰かの、やさしい、メモつきの石けん。"
    pause 0.5
}

# 初湯（番外編24）
v_new_year_bath() {
    narrate "元日の朝。いつもより、早く、のれんが出る。"
    narrate "いつもより、みんな、背すじが、少しだけ、のびている。"
    narrate "初湯の湯面は、いつもより、きれいに光って見えた。"
    pause 0.5
}

# 入口の飾り（番外編24）
v_new_year_deco() {
    narrate "入口の戸には、小さな飾りが、ひとつ、結ばれている。"
    narrate "出入りする人の肩が、そっと、かすめていく。"
    pause 0.5
}

# 配管の修理（番外編24）
v_plumber_visit() {
    narrate "修理の人が、壁に耳を寄せて、管の音を、聞いている。"
    narrate "長い工具で、こん、と、ひとつ叩いて、うなずいた。"
    narrate "古い建物は、話しかけると、少し、ましになる。"
    pause 0.5
}

# つぎはぎのタイル（番外編24）
v_patched_tile() {
    narrate "割れたタイルのところだけ、少し違う色の、タイルがはまっている。"
    narrate "誰かが、きれいに、直してくれた跡だ。"
    narrate "その色の違いを、みんな、なんとなく、気に入っている。"
    pause 0.5
}

# 塀の上の猫（番外編24）
v_cat_on_wall() {
    narrate "建物の外の塀の上に、猫が、一匹、丸くなっている。"
    narrate "ちょうど、浴場の壁の、あたたかいところに、背中をつけて。"
    pause 0.5
}

# 桶の山（番外編24）
art_bucket_stack() {
    art_enabled || return 0
    local lines=(
        "        [=====]"
        "        [=====]"
        "        [=====]"
        "        [=====]"
        "       [=======]"
        "      [=========]"
        "     ~ 桶の山 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 桶の山（番外編24）
v_bucket_stack() {
    art_bucket_stack
    narrate "閉店のあと。洗い場の桶が、ひとつずつ、積み重ねられていく。"
    narrate "やがて、背の高い塔になって、明日の出番を、待つ。"
    pause 0.6
}

# 栓を抜く音（番外編24）
v_drain_sound() {
    narrate "湯船の栓を抜くと、ごぼ、と、低い音がした。"
    narrate "ゆっくり、渦ができて、一日ぶんの湯気が、静かに、吸いこまれていく。"
    pause 0.5
}

# 夜のモップがけ（番外編24）
v_night_mop() {
    narrate "誰もいなくなった浴場を、長い柄のモップが、端から端まで、ゆっくり進む。"
    narrate "タイルの上に、一本の、濡れた道が、できては、消えた。"
    pause 0.5
}

# また夕方に（番外編24）
v_tomorrow_smoke() {
    narrate "灯りを落とした建物の上で、煙突は、明日の夕方を、静かに待っている。"
    narrate "朝になれば、薪が積まれ、釜に火が入り、のれんが、また風にゆれる。"
    narrate "路地の奥で、湯気は、今日も、ちゃんと、あたたかかった。"
    pause 0.8
}

# 最後の電車のあと（番外編25）
w_cover() {
    narrate "最終電車が、ホームを離れていった。"
    narrate "ひとつの改札だけが、夜の番をして、そこに立っている。"
    narrate "これは、その改札が見てきた、いくつもの夜の話。"
    pause 0.6
}

# 遠ざかる尾灯（番外編25）
w_tail_lights() {
    narrate "赤い尾灯が、線路の先で、ゆっくり、小さな点になっていく。"
    narrate "最後の音が、夜の空気に、すっと、ほどけて消えた。"
    pause 0.5
}

# 静まった改札（番外編25）
w_gate_quiet() {
    narrate "さっきまで、人を通していた改札機が、静かになった。"
    narrate "ランプの色だけが、規則正しく、ひとつずつ、まばたきしている。"
    pause 0.5
}

# 最後の足音（番外編25）
w_last_footsteps() {
    narrate "階段をおりてくる足音が、ひとつ、また、ひとつ。"
    narrate "出口へ向かうほど、少しずつ、音が、小さくなる。"
    narrate "最後の足音が消えると、駅は、息をひそめるように、静まった。"
    pause 0.5
}

# 間に合わなかった人（番外編25）
w_late_runner() {
    narrate "ひとりの人が、階段を、駆けおりてきた。"
    narrate "もう、誰もいないホームを見て、膝に手をついて、息を整える。"
    narrate "「間に合わなかったなあ。」と、小さく笑って、空を見あげた。"
    pause 0.5
}

# 時計の針の音（番外編25）
w_clock_click() {
    narrate "駅の大きな時計が、かち、と、鳴った。"
    narrate "夜の針は、昼より、ずっと、ゆっくり動いている気がする。"
    pause 0.5
}

# 見送りのお辞儀（番外編25）
w_staff_bow() {
    narrate "駅員は、去っていった電車の方角へ、小さく、頭を下げた。"
    narrate "誰も見ていない。それでも、毎晩、同じ角度で、同じ長さで。"
    pause 0.5
}

# シャッターの音（番外編25）
w_shutter_down() {
    narrate "売店のシャッターが、がらがらと、降りてくる。"
    narrate "最後に、ごとん、と、床に着いた音が、広い構内に、ころがった。"
    pause 0.5
}

# 半分の灯り（番外編25）
w_light_half() {
    narrate "照明が、ひとつおきに、消されていく。"
    narrate "明るい場所と、暗い場所が、縞もように、ならんだ。"
    pause 0.5
}

# 掃除の台車（番外編25）
w_cleaner_cart() {
    narrate "掃除の人の台車が、きしきし、と、鳴りながら、進んでくる。"
    narrate "車輪のあとに、床が、少しだけ、明るくなっていく。"
    pause 0.5
}

# ほうきの拍子（番外編25）
w_broom_rhythm() {
    narrate "ほうきの穂先が、さっ、さっ、と、一定の拍子で、床をはく。"
    narrate "その音に合わせて、夜は、少しだけ、整っていく。"
    pause 0.5
}

# 掃除の人の小さなラジオ（番外編25）
w_cleaner_radio() {
    narrate "台車の上の小さなラジオから、ほとんど聞こえないほどの音量で、静かな声が流れている。"
    narrate "掃除の人は、その声に、ときどき、うなずきながら、ほうきを動かす。"
    pause 0.5
}

# ベンチの眠り人（番外編25）
w_bench_sleeper() {
    narrate "ベンチで、眠りこんでいる人がいる。"
    narrate "駅員は、肩のあたりに、そっと手をおいて、小さな声で言った。"
    narrate "「終電は、もう、行ってしまいましたよ。」"
    pause 0.5
}

# あたたかい缶（番外編25）
w_warm_can() {
    narrate "目をさました人に、駅員は、あたたかい缶のお茶を、渡した。"
    narrate "「少し、温まってから、行ってください。」"
    narrate "缶は、両手のなかで、ゆっくり、ほどけるように、あたたかい。"
    pause 0.5
}

# 忘れもの（番外編25）
w_forgotten_bag() {
    narrate "ホームのベンチに、誰かの手さげ袋が、ぽつんと、置かれたままになっている。"
    narrate "中身は、見ない。持ち主の帰りを、静かに、待つ。"
    pause 0.5
}

# 忘れもの札（番外編25）
w_lost_label() {
    narrate "袋の持ち手に、日付と場所を書いた、小さな札が、結ばれる。"
    narrate "字は、丁寧で、少し、角ばっている。持ち主が、安心するように。"
    pause 0.5
}

# 自販機のうなり（番外編25）
w_vending_hum() {
    narrate "夜の構内で、自動販売機だけが、低い音で、ずっと、うなっている。"
    narrate "その音が、静けさを、いちばん、よく際立たせていた。"
    pause 0.5
}

# 夜の駅の猫（番外編25）
art_station_cat() {
    art_enabled || return 0
    local lines=(
        "          /|    |/"
        "         / |____| /"
        "        (  o    o  )"
        "         (   ==   )"
        "       ___|      |___"
        "      /___|_.--._|___/"
        "       ~ 夜の駅の猫 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 狐に似た猫（番外編25）
w_station_cat() {
    art_station_cat
    narrate "ホームの端から、細い顔の猫が、音もなく、入ってくる。"
    narrate "狐に似た三角の耳を、ぴんと立てて、ゆっくり、構内を見まわす。"
    pause 0.6
}

# 猫の定位置（番外編25）
w_cat_spot() {
    narrate "猫は、案内灯の下の、いつもの場所で、ぐるりと、丸くなる。"
    narrate "そこが、いちばん、風が当たらないのを、知っている。"
    pause 0.5
}

# レールのきしみ（番外編25）
w_rail_ticking() {
    narrate "冷えていく線路が、ときどき、ちき、と、小さな音をたてる。"
    narrate "鉄が、一日の熱を、ゆっくり、手ばなしていく音だ。"
    pause 0.5
}

# ホームの風（番外編25）
w_platform_wind() {
    narrate "誰もいないホームを、どこからか来た風が、ひとりで、歩いていく。"
    narrate "掲示の紙の端が、ぱたぱた、と、少しだけ、お辞儀をした。"
    pause 0.5
}

# 屋根の雨音（番外編25）
w_rain_roof() {
    narrate "雨の夜。駅の大きな屋根に、雨音が、ひろがっていく。"
    narrate "遠くから、近くへ、粒の大きさまで、聞きわけられるほどに。"
    pause 0.5
}

# 水たまりの灯り（番外編25）
w_puddle_light() {
    narrate "出口の外の水たまりに、駅の灯りが、ひとつ、ゆらゆらと映っている。"
    narrate "雨粒が落ちるたびに、灯りは、小さく、くずれて、また、まとまる。"
    pause 0.5
}

# 雨どいの歌（番外編25）
w_gutter_song() {
    narrate "雨どいを伝う水が、細い管の中で、音を、ならべていく。"
    narrate "高くなったり、低くなったり。誰も聴いていない、ささやかな、歌。"
    pause 0.5
}

# 録音のアナウンス（番外編25）
w_recorded_voice() {
    narrate "誰もいないホームに、録音の声だけが、決められた言葉を、そっと、言う。"
    narrate "「お足もとに、ご注意ください。」"
    narrate "聞く人のいない夜にも、その声は、ちゃんと、やさしかった。"
    pause 0.5
}

# 券売機の静けさ（番外編25）
w_ticket_machine() {
    narrate "ずらりと並んだ券売機が、夜のあいだ、画面を暗くして、眠っている。"
    narrate "ボタンの光が、ひとつだけ、寝返りのように、ちらりと、まばたいた。"
    pause 0.5
}

# 返却口の硬貨（番外編25）
w_coin_return() {
    narrate "返却口に、取り忘れられた硬貨が、ひとつ、残っている。"
    narrate "薄暗い灯りの中で、小さく、静かに、光っていた。"
    pause 0.5
}

# 掲示板の紙（番外編25）
w_notice_board() {
    narrate "掲示板の貼り紙は、夜の風に、少しだけ、角をめくられている。"
    narrate "お祭りの日程と、迷子のお知らせと、落とし物の特徴。"
    narrate "いろいろな人の、いろいろな用事が、同じ板に、仲よく並んでいた。"
    pause 0.5
}

# タクシーの列（番外編25）
w_taxi_line() {
    narrate "駅前で、タクシーが、何台か、ライトを消して、順番を待っている。"
    narrate "エンジンの低い音が、夜の空気のなかで、まるく、ふくらんでいる。"
    pause 0.5
}

# 運転手の缶コーヒー（番外編25）
w_driver_can() {
    narrate "運転席の人が、窓をほんの少しだけ開けて、缶コーヒーを、傾ける。"
    narrate "今夜の、ひとり目のお客さんを、待ちながら。"
    pause 0.5
}

# 向かいの店の灯り（番外編25）
w_shop_glow() {
    narrate "駅の向かいの小さな店の看板だけが、夜の深いところまで、灯っている。"
    narrate "駅の灯りと、店の灯りが、道をはさんで、うなずきあっていた。"
    pause 0.5
}

# 屋根のすきまの星（番外編25）
w_star_gap() {
    narrate "ホームの屋根と屋根のすきまから、細い夜空が、のぞいている。"
    narrate "星が、ひとつ、ふたつ。数えているうちに、三つめを、見つける。"
    pause 0.5
}

# 夏の夜の熱気（番外編25）
w_summer_heat() {
    narrate "夏の夜は、コンクリートが、日中の熱を、足もとに残している。"
    narrate "風が止まると、ホームの端まで、ぬるい空気が、ゆっくり、たまる。"
    pause 0.5
}

# 灯りに集まる虫（番外編25）
w_moth_lamp() {
    narrate "照明の下に、小さな虫たちが、輪になって、集まっている。"
    narrate "同じ円を、同じ速さで、夜じゅう、えがいている。"
    pause 0.5
}

# 冬の夜の冷え（番外編25）
w_winter_cold() {
    narrate "冬の夜は、金属の手すりが、触れるまえから、冷たさを伝えてくる。"
    narrate "駅員は、手袋の指先を、ぎゅっと、ひとつ、握りなおした。"
    pause 0.5
}

# 白い息（番外編25）
w_white_breath() {
    narrate "巡回の足もとで、吐く息が、灯りに照らされて、白く、ほどけていく。"
    narrate "ほどけた白は、そのまま、夜の黒のなかへ、すっと、ひろがった。"
    pause 0.5
}

# 宿直室のやかん（番外編25）
w_night_kettle() {
    narrate "宿直室の小さなやかんが、細く、湯気をあげている。"
    narrate "ことこと、と、小さな音で、夜の番を、してくれている。"
    pause 0.5
}

# 走り書きの申し送り（番外編25）
w_night_note() {
    narrate "机の上のメモに、ひとこと、走り書きが、残される。"
    narrate "「忘れもの一件、ベンチ。猫、異常なし。」"
    narrate "朝の人へ、夜の人から、静かな、手紙のように。"
    pause 0.5
}

# 目覚ましの音（番外編25）
w_alarm_ring() {
    narrate "仮眠をとっていた人の、小さな目覚ましが、短く、ひとつ鳴った。"
    narrate "手のひらが、すばやく、それを止める。"
    narrate "眠気を残した顔で、帽子を、まっすぐ、かぶりなおす。"
    pause 0.5
}

# 見回りの光（番外編25）
art_inspection_lamp() {
    art_enabled || return 0
    local lines=(
        "      ====+          .   ."
        "      |   |>>>>>>>> .  o  ."
        "      ====+          .   ."
        "       ||"
        "       ||"
        "      ~ 見回りの光 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 見回りの懐中電灯（番外編25）
w_patrol_lamp() {
    art_inspection_lamp
    narrate "見回りの懐中電灯が、構内を、ゆっくり、照らしていく。"
    narrate "光の輪が、柱から、柱へ。順番に、夜をたしかめるように。"
    pause 0.6
}

# 線路の作業員（番外編25）
w_track_crew() {
    narrate "夜の遅い時間。線路の脇に、作業の人たちが、集まってくる。"
    narrate "ヘルメットの灯りが、ひとつずつ、暗闇に、星座のように、ともった。"
    pause 0.5
}

# 槌の音（番外編25）
w_hammer_taps() {
    narrate "小さな槌が、線路の金具を、こん、こん、と、ひとつずつ、たしかめていく。"
    narrate "音が、澄んでいれば、大丈夫。にごっていれば、もう一度。"
    pause 0.5
}

# オレンジのベスト（番外編25）
w_orange_vest() {
    narrate "作業の人たちの、オレンジのベストが、暗い線路の上で、浮かびあがる。"
    narrate "誰かの安全を、守るための色は、どこか、あたたかく見えた。"
    pause 0.5
}

# 鳥のはじまり（番外編25）
w_first_birds() {
    narrate "空が、まだ、暗いうちに、屋根のどこかで、鳥が、一声だけ、鳴いた。"
    narrate "夜の終わりを、いちばん早く知らせるのは、いつも、小さな声だ。"
    pause 0.5
}

# 薄くなる空（番外編25）
w_pale_sky() {
    narrate "屋根のすきまの空が、黒から、藍へ。藍から、うすい水色へ。"
    narrate "星は、ひとつずつ、しずかに、役目を終えて、見えなくなっていく。"
    pause 0.5
}

# 始発の点検（番外編25）
w_first_check() {
    narrate "駅員が、ホームの端から端まで、ゆっくり、歩く。"
    narrate "白線。案内灯。足もとの滑りどめ。ひとつずつ、指さして、たしかめる。"
    pause 0.5
}

# 改札の灯り（番外編25）
art_gate_lights() {
    art_enabled || return 0
    local lines=(
        "   +-----+  +-----+  +-----+"
        "   | [o] |  | [o] |  | [o] |"
        "   |  .  |  |  .  |  |  .  |"
        "   |_____|  |_____|  |_____|"
        "      ~ 目をさます改札 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 改札の電源（番外編25）
w_gate_power() {
    art_gate_lights
    narrate "朝いちばんに、改札機の電源が、入る。"
    narrate "画面が、ぱっと、青く目をさまして、ランプが、順番に、緑に変わっていく。"
    pause 0.6
}

# 最初の電子音（番外編25）
w_first_beep() {
    narrate "ぴ、と、朝いちばんの電子音が、誰もいない改札に、小さく響いた。"
    narrate "機械が、自分で、自分の声を、たしかめている。"
    pause 0.5
}

# 始発の最初の人（番外編25）
w_first_rider() {
    narrate "始発を待つ、いちばん最初の人が、改札に、近づいてくる。"
    narrate "まだ、眠そうな顔のまま、そっと、カードを、かざす。"
    narrate "ぴ、と音がして、扉が、静かに、開いた。"
    pause 0.5
}

# 朝のホーム（番外編25）
art_morning_platform() {
    art_enabled || return 0
    local lines=(
        "        .  *  .    ~~~~"
        "      ===============~~~~"
        "      |  |  |  |  |  ~~~~"
        "      ===============~~~~"
        "      ----------------------"
        "        ~ 朝のホーム ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 灯りが戻る（番外編25）
w_morning_return() {
    art_morning_platform
    narrate "朝の光が、ホームに、ななめに、差しこんでくる。"
    narrate "夜のあいだ、ずっと、見守っていた改札が、ようやく、目を閉じる。"
    narrate "今日も、いくつもの足音が、この扉を、通りすぎていくだろう。"
    pause 0.8
}

# 屋上の物干し竿（番外編26）
y_cover() {
    narrate "古い集合住宅の屋上に、二本の支柱と、一本の紐が、渡してある。"
    narrate "そこに吊るされたものを、ひとつずつ、たどっていくと、ひと巡りの季節になる。"
    narrate "これは、洗濯物の目から見た、一年の話。"
    pause 0.6
}

# 重い鉄の扉（番外編26）
y_iron_door() {
    narrate "屋上へ出る扉は、鉄でできていて、開けるたびに、低くきしむ。"
    narrate "鍵は、扉のわきの釘に、いつも同じ向きで、ぶら下がっている。"
    pause 0.5
}

# 洗濯かご（番外編26）
y_basket() {
    narrate "階段を、いくつも上がって、洗濯かごが、腰にのせられて運ばれてくる。"
    narrate "かごの中は、まだ、洗いたての冷たさと、石けんの匂い。"
    pause 0.5
}

# 屋上の物干し（番外編26）
art_roof_line() {
    art_enabled || return 0
    local lines=(
        "     ^                        ^"
        "     |                        |"
        "     o------------------------o"
        "     |   _   __   ___   _     |"
        "     |  | | |  | |   | | |    |"
        "     |  |_| |__| |___| |_|    |"
        "    ============================"
        "         ~ 屋上の物干し ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 二本の支柱（番外編26）
y_two_poles() {
    art_roof_line
    narrate "二本の支柱は、赤く錆びて、てっぺんだけが、手ずれで、光っている。"
    narrate "紐の結び目は、誰かが、ずっと前に覚えた、決まった形のままだ。"
    pause 0.5
}

# 風をはらむシーツ（番外編26）
art_hanging_sheet() {
    art_enabled || return 0
    local lines=(
        "     o----------------------o"
        "     |  ~~~~~~~~~~~~~~~~~~  |"
        "     |  |                |  |"
        "     |  |                |  |"
        "     |  |________________|  |"
        "     |                      |"
        "        ~ 風をはらむシーツ ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 最初のシーツ（番外編26）
y_first_sheet() {
    art_hanging_sheet
    narrate "広げられた白いシーツが、風を受けて、ふくらんだ。"
    narrate "帆のように、一度だけ、大きくふくらんで、それから、静かに落ち着く。"
    pause 0.5
}

# 洗濯ばさみ（番外編26）
y_pegs() {
    narrate "洗濯ばさみは、赤や黄や青が、まぜこぜに、並んでいる。"
    narrate "ひとつだけ、ばねの弱ったものがあるが、誰も、捨てようとしない。"
    pause 0.5
}

# 春のはじまりの風（番外編26）
y_spring_wind() {
    narrate "春のはじめの風は、まだ、少し冷たくて、やわらかい。"
    narrate "シャツの袖が、ゆっくり、息をするみたいに、ふくらんではしぼむ。"
    pause 0.5
}

# 手すりの雀（番外編26）
y_sparrow() {
    narrate "手すりの上に、雀が一羽、とまっている。"
    narrate "洗濯物を、じっと見て、首を、かしげて、また、どこかへ飛んでいった。"
    pause 0.5
}

# となりの屋上（番外編26）
y_other_roof() {
    narrate "となりの建物の屋上にも、同じような紐が、渡されている。"
    narrate "鉢植えがひとつ、ベンチがひとつ。どちらの屋上も、静かに、空を向いている。"
    pause 0.5
}

# 屋根のむこう（番外編26）
y_skyline() {
    narrate "紐ごしに、屋根が、波のように、遠くまで続いて見える。"
    narrate "いちばん奥に、細い塔の先だけが、かすんで、立っている。"
    pause 0.5
}

# タオルの列（番外編26）
y_towel_row() {
    narrate "タオルは、端から先に、乾いていく。"
    narrate "まん中だけが、いつまでも、しっとりしているのは、どのタオルも、同じだ。"
    pause 0.5
}

# 日なたの匂い（番外編26）
y_sun_smell() {
    narrate "取りこんだばかりの布に、顔を近づけると、日なたの匂いがする。"
    narrate "それは、お日さまの匂いというより、待っていた時間の、匂いに近い。"
    pause 0.5
}

# 小さな靴下（番外編26）
y_small_socks() {
    narrate "紐の端に、とても小さな靴下が、二つ、並んでいる。"
    narrate "大人の指なら、ひとつの先にしか、入らないくらい。"
    pause 0.5
}

# 片方だけの靴下（番外編26）
y_one_sock() {
    narrate "靴下が、片方だけ、足りない。"
    narrate "かごの底も、紐の下も、二度ずつ、探したけれど、見つからなかった。"
    narrate "どこかに、もう片方の行き先が、あるはずだ。"
    pause 0.5
}

# ごわごわのシャツ（番外編26）
y_stiff_shirt() {
    narrate "乾いた風の日、シャツが、板のように、ごわごわに乾いた。"
    narrate "手に取ると、立ったまま、袖だけが、ぱきりと鳴る。"
    narrate "着ているうちに、ゆっくり、やわらかくなるのを、待つしかない。"
    pause 0.5
}

# 引っかかった糸（番外編26）
y_kite_string() {
    narrate "どこから来たのか、凧の糸が、一本、支柱に絡まっている。"
    narrate "風が吹くたびに、空のどこかを、ほんの少し、引っぱっている。"
    pause 0.5
}

# 西の雲（番外編26）
y_dark_cloud() {
    narrate "西の空が、急に、灰色になってきた。"
    narrate "紐の上の布が、いっせいに、同じ方向へ、なびきはじめる。"
    pause 0.5
}

# 取りこみの大騒ぎ（番外編26）
y_rain_rush() {
    narrate "ぽつ、と、一粒目が、落ちた。"
    narrate "それから、階段を駆け上がる足音、洗濯ばさみのはじける音、腕いっぱいの布。"
    narrate "あっという間に、紐は、空っぽになった。"
    pause 0.5
}

# ぬれた足あと（番外編26）
y_wet_footprints() {
    narrate "屋上のコンクリートに、濡れた足あとが、いくつも、点々と残っている。"
    narrate "階段のほうへ向かうそれは、急いで帰った誰かの、小さな地図のようだ。"
    pause 0.5
}

# 紐の水玉（番外編26）
y_line_drops() {
    narrate "雨がやむと、紐に、水玉が、数珠のように並んだ。"
    narrate "ひとつ、またひとつ、重さに負けて、落ちていく。"
    pause 0.5
}

# 掛けなおし（番外編26）
y_rehang() {
    narrate "雲の切れ間から、日が差した。"
    narrate "取りこんだ布を、また、一枚ずつ、掛けなおす。"
    narrate "二度目の洗濯物は、さっきより、少し、誇らしげに見える。"
    pause 0.5
}

# 夏の熱（番外編26）
y_summer_heat() {
    narrate "夏の屋上は、足の裏が、熱い。"
    narrate "洗ったものは、一時間もたたないうちに、からりと、乾いてしまう。"
    pause 0.5
}

# 日よけのシーツ（番外編26）
y_shade_sheet() {
    narrate "ふたつの支柱のあいだに、シーツを、ひろげて、日よけにした。"
    narrate "その下だけ、風がよく通って、ほんの少しだけ、涼しい。"
    pause 0.5
}

# ホースの水（番外編26）
y_hose() {
    narrate "鉢植えに、ホースで水をやると、土の匂いが立ちのぼる。"
    narrate "水しぶきの向こうで、紐の布が、きらきら光る。"
    pause 0.5
}

# 少し大きい服（番外編26）
y_bigger_clothes() {
    narrate "先月は、ぶかぶかだった小さなシャツが、今月は、ちょうどいい長さに見える。"
    narrate "子どもは、洗濯物の中で、いちばん早く、季節を追い越していく。"
    pause 0.5
}

# 夏のワンピース（番外編26）
y_summer_dress() {
    narrate "ワンピースが、風に、くるりと回った。"
    narrate "誰も着ていないのに、まるで、踊りの途中のように見える。"
    pause 0.5
}

# 夜の洗濯物（番外編26）
y_night_laundry() {
    narrate "うっかり、取りこむのを忘れた洗濯物が、夜のあいだ、屋上に残された。"
    narrate "月の光をあびた白いシャツが、ぼんやり、人の形に見える。"
    pause 0.5
}

# 高くなった空（番外編26）
y_autumn_sky() {
    narrate "秋になって、空が、ぐんと高くなった。"
    narrate "紐の位置は、同じなのに、洗濯物は、ずっと、小さく見える。"
    pause 0.5
}

# からりとした風（番外編26）
y_crisp_air() {
    narrate "秋の風は、からりとしていて、洗濯物が、ぴんと、乾く。"
    narrate "シーツをはたく音も、夏より、少し澄んでいる。"
    pause 0.5
}

# 赤とんぼ（番外編26）
y_dragonfly() {
    narrate "赤とんぼが、紐の上に、すっととまった。"
    narrate "羽をたたまずに、じっとしているのは、風の向きを、覚えているのかもしれない。"
    pause 0.5
}

# セーターの平干し（番外編26）
y_knit_flat() {
    narrate "毛糸のセーターは、網の上に、広げて、平らに干す。"
    narrate "袖を、きちんと、そろえて置くのは、誰かの、大事な決まりごとだ。"
    pause 0.5
}

# 貼りついた葉（番外編26）
y_stuck_leaf() {
    narrate "どこかの木から、一枚の葉が、風に乗って、シャツの背中に貼りついた。"
    narrate "気づかずに取りこんで、夜に、部屋の灯りの下で、見つけた。"
    pause 0.5
}

# ふとん干し（番外編26）
y_futon() {
    narrate "手すりに、ふとんが、ずらりと、かけられた。"
    narrate "軽く叩くと、日なたの粉が、ふわりと舞って、光の中で、きらめく。"
    pause 0.5
}

# 小さな長靴（番外編26）
y_small_boots() {
    narrate "雨の日のあとの小さな長靴が、支柱の先に、逆さにかけてある。"
    narrate "長靴の中で、乾いていくのを、待つのは、雨の名残だけだ。"
    pause 0.5
}

# 早くなった夕暮れ（番外編26）
y_early_dusk() {
    narrate "日が短くなって、夕方の影が、早く、のびてくる。"
    narrate "取りこむ時間が、毎日、少しずつ、前にずれていく。"
    pause 0.5
}

# 霜の降りた紐（番外編26）
art_frost_line() {
    art_enabled || return 0
    local lines=(
        "   *   .   *    .   *   .   *"
        "  o----------------------------o"
        "  |  *   *   *   *   *   *   *  |"
        "     |   |   |   |   |   |   |"
        "     *   *   *   *   *   *   *"
        "         ~ 霜の降りた紐 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 初霜（番外編26）
y_first_frost() {
    art_frost_line
    narrate "ある朝、紐に、うっすらと、白い霜がおりていた。"
    narrate "触れると、指先に、針で刺したような、冷たさが残る。"
    pause 0.5
}

# 凍ったシーツ（番外編26）
y_frozen_sheet() {
    narrate "干したシーツが、いつのまにか、凍って、板のようになった。"
    narrate "指で、軽く弾くと、こん、と、乾いた音がする。"
    narrate "凍っても、洗濯物は、ちゃんと、乾いていくのだと、あとで知った。"
    pause 0.5
}

# 白い息（番外編26）
y_pegging_breath() {
    narrate "洗濯ばさみを、口にくわえて、一枚ずつ、留めていく。"
    narrate "吐く息が、白くて、手のひらの湯気と、ひとつになる。"
    pause 0.5
}

# 毛糸の手袋（番外編26）
y_gloves() {
    narrate "毛糸の手袋が、ひと組、紐に、ぶらさげられている。"
    narrate "指の先が、ほんの少し、ふくらんで、まだ、誰かの手の形をしている。"
    pause 0.5
}

# 重いコート（番外編26）
y_heavy_coats() {
    narrate "冬の濡れた上着は、水を含んで、驚くほど、重い。"
    narrate "紐は、ゆっくり、たるんで、まん中が、ほとんど、手すりに届きそうだ。"
    pause 0.5
}

# 結びなおす（番外編26）
y_retie() {
    narrate "たるんだ紐を、支柱から、いったん外して、結びなおす。"
    narrate "指先は、赤くなっても、結び目の形だけは、昔のままだ。"
    pause 0.5
}

# 雪のかけら（番外編26）
y_snow_dust() {
    narrate "午後から、雪が、ちらつきはじめた。"
    narrate "洗濯物の上に、小さな雪のかけらが、とまって、すぐ、消えた。"
    pause 0.5
}

# 干せない日（番外編26）
y_cold_empty_day() {
    narrate "寒くて、風が強すぎて、洗濯物を干せない日もある。"
    narrate "そんな日の屋上では、空の紐だけが、からん、と、鳴っている。"
    pause 0.5
}

# 新年の白いシャツ（番外編26）
y_new_year_shirt() {
    narrate "新しい年の最初の洗濯は、白いシャツから始まった。"
    narrate "ぴんと張った袖が、冬の空に、まっすぐ、伸びている。"
    pause 0.5
}

# 大きさの列（番外編26）
y_size_row() {
    narrate "紐の上に、小さな服から、大きな服まで、順番に、並んだ。"
    narrate "一年のうちに、これだけ、背が伸びたのだと、紐が、教えてくれる。"
    pause 0.5
}

# 紐の影のしま（番外編26）
y_line_shadow() {
    narrate "低い冬の日が、紐の影を、コンクリートに、長く、のばした。"
    narrate "影のしまの上を、一歩ずつ、またいで歩く。"
    pause 0.5
}

# 手を振りあう（番外編26）
y_wave_neighbor() {
    narrate "となりの屋上でも、誰かが、洗濯物を干している。"
    narrate "目が合うと、どちらからともなく、軽く、手を振った。"
    narrate "名前は、知らない。けれど、季節は、共有している。"
    pause 0.5
}

# 二度目の春の風（番外編26）
y_second_spring() {
    narrate "また、春の風が、吹いてきた。"
    narrate "あの日と、同じ方向から、同じ、やわらかさで。"
    narrate "そして、紐の上の布は、あの日より、少し、背が高い。"
    pause 0.5
}

# 最後のひとつ（番外編26）
y_last_peg() {
    narrate "最後の洗濯ばさみを、はずすと、手のひらに、小さな音がした。"
    narrate "ばねの弱ったあの一個を、ポケットに入れて、階段へ向かう。"
    pause 0.6
}

# からっぽの物干し（番外編26）
art_empty_line() {
    art_enabled || return 0
    local lines=(
        "      |                        |"
        "      o~~~~~~~~~~~~~~~~~~~~~~~~o"
        "      |    ~           ~       |"
        "      |                        |"
        "    ============================"
        "        ~ からっぽの物干し ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 空の物干し竿（番外編26）
y_empty_line() {
    art_empty_line
    narrate "取りこまれて、空になった紐を、夕風が、そっと、鳴らしている。"
    narrate "明日も、きっと、この紐に、誰かの一日が、掛けられる。"
    narrate "屋上の洗濯物は、そうやって、季節を、ひと巡りしていく。"
    pause 0.8
}

# 路地の古本屋（番外編27）
f_cover() {
    narrate "細い路地の角に、小さな古本屋が、ひっそりと、あいている。"
    narrate "棚の背表紙を、一冊ずつ、たどっていくと、ひと巡りの季節になる。"
    narrate "これは、本たちの目から見た、一年の午後の話。"
    pause 0.6
}

# 戸のベル（番外編27）
f_door_bell() {
    narrate "引き戸を開けると、上についた小さなベルが、からん、と鳴る。"
    narrate "その音は、帳場まで届いて、そして、また、静けさに溶けていく。"
    pause 0.5
}

# 紙のにおい（番外編27）
f_paper_smell() {
    narrate "店に入ると、古い紙の、甘く、乾いた匂いがする。"
    narrate "インクと、日向と、少しの埃が、同じ棚の中で、長いあいだ、熟れてきた匂い。"
    pause 0.5
}

# 光のなかのほこり（番外編27）
f_dust_light() {
    narrate "午後の光が、窓から、斜めに、差しこんでいる。"
    narrate "その中を、ほこりが、ゆっくり、ゆっくり、のぼっていく。"
    narrate "時間が、目に見えるとしたら、きっと、こんなふうに見える。"
    pause 0.5
}

# 帳場の主（番外編27）
f_counter() {
    narrate "帳場に座る人は、老眼鏡の奥で、いつも、本を読んでいる。"
    narrate "顔を上げなくても、客の足音で、誰が来たか、だいたい、わかるらしい。"
    pause 0.5
}

# 踏み台（番外編27）
f_step_stool() {
    narrate "高い棚の前には、小さな踏み台が、ひとつ置いてある。"
    narrate "二段目だけが、深くへこんでいるのは、ずっと、同じ足が乗ってきたからだ。"
    pause 0.5
}

# 天井までの棚（番外編27）
art_bookshelf_ladder() {
    art_enabled || return 0
    local lines=(
        "  |[][][][][]|[][][][][][][]|"
        "  |[][][][][]|[][][][][][][]|"
        "  |==========|==============|"
        "  |[][][][][]|[][][][][][][]|"
        "  |    ||    |              |"
        "  |    ||    |              |"
        "  ============================"
        "      ~ 天井までの棚 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 天井までの棚（番外編27）
f_tall_shelves() {
    art_bookshelf_ladder
    narrate "棚は、天井まで届いていて、はしごが、横の溝を、すべるようについている。"
    narrate "いちばん上の段には、誰も、ほとんど、手を伸ばさない。"
    pause 0.5
}

# 日焼けした背表紙（番外編27）
f_faded_spines() {
    narrate "窓ぎわの背表紙は、日に焼けて、どれも、同じ、うすい色になっている。"
    narrate "もとの色が、何色だったのか、本たち自身も、もう、覚えていない。"
    pause 0.5
}

# 棚の上の猫（番外編27）
art_cat_shelf() {
    art_enabled || return 0
    local lines=(
        "   ___________________________"
        "  |[][][][][][][][][][][][]  |"
        "  |==========================|"
        "  |   (=^.^=)   zzz          |"
        "  |  (_)(_)                  |"
        "  |__________________________|"
        "        ~ 棚の上の猫 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_PINK}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 歴史の棚の猫（番外編27）
f_cat_shelf() {
    art_cat_shelf
    narrate "歴史の棚の、いちばん低い段に、猫が、丸くなっている。"
    narrate "背表紙の上を、尻尾で、そっとなでながら、まぶたを、半分だけ、あけている。"
    pause 0.5
}

# 外の百円箱（番外編27）
f_outdoor_crate() {
    narrate "軒先には、百円の本ばかり入った、木の箱が、ならんでいる。"
    narrate "雨よけのビニールの下で、どの本も、少しだけ、背筋を伸ばしている。"
    pause 0.5
}

# 見るだけの客（番外編27）
f_regular_browser() {
    narrate "毎日、午後になると、同じ人が来て、棚を、端から端まで、眺めていく。"
    narrate "何も買わない。けれど、帳場の人は、湯呑みを、もうひとつ、用意している。"
    pause 0.5
}

# 余白の書き込み（番外編27）
art_margin_note() {
    art_enabled || return 0
    local lines=(
        "   ______________________________"
        "  | .........................   |"
        "  | .........................   |"
        "  | .......~~~~~~~~~~~~~....    |"
        "  | .........................   |"
        "  |       <- ここ、すき         |"
        "  |_____________________________|"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 余白の鉛筆（番外編27）
f_pencil_margin() {
    art_margin_note
    narrate "ひらいたページの余白に、鉛筆の小さな字が、残っている。"
    narrate "ここだけ、線が、二重に引かれて、誰かが、何度も、読み返したのが、わかる。"
    pause 0.5
}

# 折られた角（番外編27）
f_dog_ear() {
    narrate "ページの角が、小さく、三角に折られている。"
    narrate "戻ってくる人のための、小さな目印は、今は、誰にも、読み返されない。"
    pause 0.5
}

# 栞の押し花（番外編27）
f_pressed_flower() {
    narrate "本の途中から、すみれの押し花が、ひらりと、落ちた。"
    narrate "色は、とうに抜けて、形だけが、紙の上に、うっすらと、残っている。"
    pause 0.5
}

# 見返しの献辞（番外編27）
f_dedication() {
    narrate "表紙をめくると、見返しに、丁寧な字で、一行だけ、書かれていた。"
    narrate "「誕生日に。ゆっくり読んでね。」"
    narrate "贈った人も、贈られた人も、この本が、今ここにいることは、知らない。"
    pause 0.5
}

# 値札シールの重なり（番外編27）
f_sticker_war() {
    narrate "値札のシールが、何枚も、重ねて貼られている。"
    narrate "いちばん新しい値段の下に、古い値段が、透けて見えて、少しだけ、おかしい。"
    pause 0.5
}

# 眉と眉の値引き（番外編27）
f_haggle() {
    narrate "値引きの交渉は、ほとんど、言葉を使わない。"
    narrate "客が、眉を、ちょっと上げると、帳場の人が、かすかに、うなずく。"
    pause 0.5
}

# 紙片の買い物メモ（番外編27）
f_grocery_list() {
    narrate "ページのあいだから、折りたたまれた紙が、出てきた。"
    narrate "「牛乳、電池、卵。」と、急いで書いた字で。"
    narrate "誰かの、ふつうの一日が、本の中で、眠っていた。"
    pause 0.5
}

# 緑のかさのランプ（番外編27）
f_desk_lamp() {
    narrate "帳場の電気スタンドは、緑色のかさを、かぶっている。"
    narrate "夕方になると、そこだけ、小さな、静かな池のように、あかるくなる。"
    pause 0.5
}

# 冷めたお茶（番外編27）
f_forgotten_tea() {
    narrate "湯呑みのお茶は、いつのまにか、冷めている。"
    narrate "帳場の人は、本に夢中で、一口も、飲んでいないらしい。"
    pause 0.5
}

# 春の窓（番外編27）
f_spring_window() {
    narrate "春になると、窓ガラスが、少し、あかるくなる。"
    narrate "光が、棚の奥まで、とどいて、背表紙の金文字が、ちかっと、光った。"
    pause 0.5
}

# 小銭を数える学生（番外編27）
f_student_coins() {
    narrate "学生が、棚の前で、財布の小銭を、そっと、数えている。"
    narrate "一冊のために、昼ごはんを、ひとつ、あきらめる顔をしている。"
    narrate "帳場の人は、見えないふりで、値札を、ちらりと、書きなおした。"
    pause 0.5
}

# 十円の箱（番外編27）
f_ten_yen_box() {
    narrate "いちばん安い箱は、十円の本ばかり。"
    narrate "それでも、誰かにとっては、ずっと探していた、一冊が、そこにあるかもしれない。"
    pause 0.5
}

# 屋根をたたく雨（番外編27）
f_rain_on_roof() {
    narrate "午後から、雨が、トタン屋根を、たたきはじめた。"
    narrate "店の中は、急に、静かになって、雨音だけが、天井を、渡っていく。"
    pause 0.5
}

# 湿った箱（番外編27）
f_damp_box() {
    narrate "雨の日に届いた段ボールは、角が、しんなり、濡れていた。"
    narrate "ふたを開けると、湿った紙の匂いが、ふわりと、広がる。"
    pause 0.5
}

# 表紙を拭く（番外編27）
f_wiping_covers() {
    narrate "帳場の人は、一冊ずつ、乾いた布で、表紙を、拭いていく。"
    narrate "急がずに、同じ強さで、同じ向きに。それが、この店の、雨の日の仕事だ。"
    pause 0.5
}

# 扇のひらき（番外編27）
f_fanned_books() {
    narrate "濡れてしまった本は、ページを、扇のように、ひらいて、窓ぎわに並べられた。"
    narrate "風が、通るたびに、紙が、ぱらぱらと、小さく、笑う。"
    pause 0.5
}

# 傘立て（番外編27）
f_umbrella_stand() {
    narrate "入口の傘立てには、水の滴る傘が、何本か、立っている。"
    narrate "どれが、誰の傘か、帳場の人は、きっと、全部、知っている。"
    pause 0.5
}

# 扇風機の首振り（番外編27）
f_fan() {
    narrate "夏の店には、古い扇風機が、ひとつ、首を振っている。"
    narrate "風が、通るたびに、棚の上の紙ものが、ふわ、と持ち上がって、また、落ち着く。"
    pause 0.5
}

# 土間の冷たさ（番外編27）
f_cool_floor() {
    narrate "土間の床は、夏でも、ひんやりしている。"
    narrate "靴を脱ぎたくなるのを、みんな、少しだけ、がまんして、棚の前に立つ。"
    pause 0.5
}

# 昼寝の客（番外編27）
f_nap_reader() {
    narrate "奥の椅子で、本を開いたまま、居眠りしている人がいる。"
    narrate "帳場の人は、ベルの音が、鳴らないように、そっと、戸を、手で押さえた。"
    pause 0.5
}

# 麦茶（番外編27）
f_barley_tea() {
    narrate "帳場の人が、麦茶を、ふたつ、いれてくれた。"
    narrate "氷が、からん、と、鳴って、午後の、いちばん涼しい音になる。"
    pause 0.5
}

# 立ち読みの子（番外編27）
f_child_reader() {
    narrate "小さな子が、絵本の棚の前に、立ったまま、読んでいる。"
    narrate "帳場の人は、気づいていないふりをして、そっと、ひとつ、椅子を、置いてやった。"
    pause 0.5
}

# 秋の路上市（番外編27）
f_street_sale() {
    narrate "秋になると、店の前に、台が出て、路上の古本市が、はじまる。"
    narrate "いつもは、棚の中にいる本たちが、風と、光を、久しぶりに、受ける。"
    pause 0.5
}

# 手押し車（番外編27）
f_hand_cart() {
    narrate "箱を運ぶ手押し車の車輪は、少し、片寄っていて、走るたび、きゅ、と鳴る。"
    narrate "その音を聞くと、季節が、変わったと、わかる。"
    pause 0.5
}

# 本にはさまる落ち葉（番外編27）
f_leaf_in_book() {
    narrate "台の上の本に、一枚の落ち葉が、ふわりと、とまった。"
    narrate "ページのあいだに、挟んでみると、まるで、はじめから、そこにいたかのようだ。"
    pause 0.5
}

# 探していた一冊（番外編27）
f_long_search() {
    narrate "ひとりの客が、棚の途中で、動かなくなった。"
    narrate "背表紙を、指で、そっとなぞり、小さく、息を、のんだ。"
    narrate "何年も、探していた一冊が、そこにあった。"
    pause 0.5
}

# 茶色い紙の包み（番外編27）
f_brown_paper() {
    narrate "買われた本は、茶色い紙に、きちんと、包まれる。"
    narrate "紐を、ひと巻きして、ちょうちょ結びにするのが、この店の、決まりだ。"
    pause 0.5
}

# お釣りの硬貨（番外編27）
f_coin_change() {
    narrate "お釣りの硬貨が、帳場の木の皿に、ひとつずつ、置かれた。"
    narrate "あたたかい手のひらから、あたたかい手のひらへ、小さな重みが、わたされる。"
    pause 0.5
}

# 石油ストーブ（番外編27）
f_kerosene_stove() {
    narrate "冬が来て、店の隅に、石油ストーブが、置かれた。"
    narrate "赤い火が、ゆらゆら、ともって、そこだけ、空気が、ふくらんでいる。"
    pause 0.5
}

# やかんの湯気（番外編27）
f_kettle_steam() {
    narrate "ストーブの上の、やかんが、しゅんしゅん、鳴っている。"
    narrate "湯気が、窓ガラスを、うっすら、くもらせていく。"
    pause 0.5
}

# マフラーの客（番外編27）
f_scarf_visitor() {
    narrate "マフラーを、鼻まで巻いた客が、棚の前で、ゆっくり、ほどいていく。"
    narrate "巻きをほどくたびに、顔が、少しずつ、ほぐれていく。"
    pause 0.5
}

# 窓の雪（番外編27）
f_snow_window() {
    narrate "窓の外で、雪が、斜めに、降っている。"
    narrate "棚の本たちは、外の寒さを、背中で、感じながら、じっと、している。"
    pause 0.5
}

# 年の瀬の片づけ（番外編27）
f_year_end_tidy() {
    narrate "年末、棚の本を、一冊ずつ、出して、ほこりを払う。"
    narrate "埃の奥から、なくしたと思った、しおりが、ひょっこり、出てきた。"
    pause 0.5
}

# 本をかぞえる（番外編27）
f_inventory() {
    narrate "帳面を片手に、帳場の人が、棚の本を、数えている。"
    narrate "数が、合っても、合わなくても、棚の顔ぶれは、毎年、少しだけ、入れ替わる。"
    pause 0.5
}

# 初売り（番外編27）
f_new_year_open() {
    narrate "年のはじめ、戸を開けると、ベルが、いつもより、少し、はずんで鳴った。"
    narrate "最初の客は、お正月の晴れ着の、小さな女の子。"
    pause 0.5
}

# 戻ってきた献辞（番外編27）
f_dedication_again() {
    narrate "あの、見返しに一行の書かれた本を、ひとりの客が、手に取った。"
    narrate "「誕生日に。ゆっくり読んでね。」を、静かに読んで、少し笑って、棚に、戻した。"
    narrate "本は、もう少し、ここで、待つことにしたらしい。"
    pause 0.5
}

# 最後の客（番外編27）
f_last_customer() {
    narrate "夕方、閉店のころ、最後の客が、戸を開けた。"
    narrate "ほとんど、何も言わずに、一冊だけ、選んで、静かに、帰っていく。"
    pause 0.5
}

# 閉店の札（番外編27）
f_closing_sign() {
    narrate "戸の内側の札が、「営業中」から、「また明日」に、裏返される。"
    narrate "札の裏の字は、何十年も、同じ筆跡のままだ。"
    pause 0.6
}

# おりるシャッター（番外編27）
art_shutter_down() {
    art_enabled || return 0
    local lines=(
        "     ___________________________"
        "    |===========================|"
        "    |===========================|"
        "    |===========================|"
        "    |___________________________|"
        "     ~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
        "        ~ また明日 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# シャッターを下ろす（番外編27）
f_shutter() {
    art_shutter_down
    narrate "シャッターが、がらがらと、おりていく。"
    narrate "棚の中の本たちは、暗がりのなかで、おたがいの背表紙に、そっと、寄りかかる。"
    narrate "明日の午後、また、光が、差してくる。"
    pause 0.8
}

# 窓側の席（番外編28）
b_cover() {
    narrate "夜行バスの、窓側の席に、ひとり、腰をおろす。"
    narrate "窓はひとつ。その向こうを、夜がまるごと、通り過ぎていく。"
    narrate "これは、ひと晩ぶんの、窓の話。"
    pause 0.6
}

# 発着場の灯り（番外編28）
b_terminal() {
    narrate "夜のバス発着場は、昼より、少しだけ明るい。"
    narrate "蛍光灯の白い光が、アスファルトに、長方形をいくつも落としている。"
    pause 0.5
}

# 乗車の列（番外編28）
b_queue() {
    narrate "ステップの前に、静かな列ができている。"
    narrate "大きな荷物の人、枕を抱えた人、みんな、同じくらいの声量で、黙っている。"
    pause 0.5
}

# 半券（番外編28）
b_ticket() {
    narrate "乗るとき、係の人が、半券をちぎって返してくれる。"
    narrate "指先に残った小さな紙は、朝まで、ポケットの中で、ぬくもる。"
    pause 0.5
}

# 荷物室の扉（番外編28）
b_luggage() {
    narrate "荷物室の扉が、鈍い音を立てて、閉まった。"
    narrate "預けた荷物は、これから、床の下で、同じ夜を走る。"
    pause 0.5
}

# 座席の番号（番外編28）
b_seat_number() {
    narrate "座席の番号は、背もたれの上に、小さく書いてある。"
    narrate "指でなぞって確かめると、ようやく、自分の場所ができた気がした。"
    pause 0.5
}

# カーテンの隙間（番外編28）
b_curtain() {
    narrate "カーテンを、少しだけ、閉める。"
    narrate "全部は閉めない。外の夜を、細い線ほど、残しておく。"
    pause 0.5
}

# 背もたれを倒す（番外編28）
b_recline() {
    narrate "背もたれを倒す前に、後ろの席を、そっと振り返る。"
    narrate "小さく会釈をして、ゆっくり、五センチだけ、倒した。"
    pause 0.5
}

# 薄い毛布（番外編28）
b_blanket() {
    narrate "座席に、薄い毛布が、きちんと畳まれて置かれている。"
    narrate "広げると、洗剤の匂いと、少し古い布の匂いがした。"
    pause 0.5
}

# 運転手の挨拶（番外編28）
b_driver_voice() {
    narrate "マイクごしに、運転手の声が、車内に落ちる。"
    narrate "「本日は、ご乗車ありがとうございます」。やさしく、ゆっくりした声だった。"
    pause 0.5
}

# 閉まる扉（番外編28）
b_door_close() {
    narrate "空気の抜ける音がして、扉が、閉まる。"
    narrate "外の夜と、車内の夜が、ここで、分かれた。"
    pause 0.5
}

# 動き出す車体（番外編28）
b_pull_out() {
    narrate "車体が、ゆるく、前へ滑りはじめる。"
    narrate "窓の外の景色が、ほんの少しだけ、後ろへ引かれた。"
    pause 0.5
}

# 窓を流れる街の灯（番外編28）
art_bus_city_lights() {
    art_enabled || return 0
    local lines=(
        ".--------------------------------."
        "|  *     .      *      .     *   |"
        "|       _        __       _      |"
        "|      | |  _   |  |     | |  _  |"
        "|    __| |_| |__|  |__ __| |_|   |"
        "|  ____________________________  |"
        "'--------------------------------'"
        "  ~ 窓の外を流れる街の灯 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 流れる街の灯（番外編28）
b_city_lights() {
    art_bus_city_lights
    narrate "街の灯が、窓の端から、反対の端へ、流れていく。"
    narrate "ひとつひとつの灯りの下に、誰かの、今夜がある。"
    pause 0.5
}

# 隣の席の人（番外編28）
b_neighbor() {
    narrate "隣の席に、知らない人が、静かに座った。"
    narrate "肘かけを、どちらが先に使うか、目だけで、譲り合う。"
    pause 0.5
}

# 小さな画面の光（番外編28）
b_phone_glow() {
    narrate "あちこちの座席で、小さな画面が、ぽつりぽつりと光る。"
    narrate "それも、やがて、ひとつずつ、消えていく。"
    pause 0.5
}

# ひそやかな咳（番外編28）
b_cough() {
    narrate "どこかで、小さな咳が、ひとつ。"
    narrate "すぐに、車内は、さっきより少しだけ深い、静けさに戻る。"
    pause 0.5
}

# 料金所（番外編28）
b_toll_gate() {
    narrate "料金所のアーチの下を、バスが、ゆっくりくぐる。"
    narrate "白い光が、車内を、いっぺんだけ、端から端まで、洗った。"
    pause 0.5
}

# 高速道路の夜（番外編28）
b_expressway() {
    narrate "高速道路に入ると、揺れが、ひとつのリズムに変わる。"
    narrate "等間隔の街灯が、時計の針のように、窓を横切っていく。"
    pause 0.5
}

# 消える車内灯（番外編28）
b_lights_out() {
    narrate "車内灯が、ふっと、落とされた。"
    narrate "足もとの、非常口の緑の灯りだけが、ずっと、起きている。"
    pause 0.5
}

# タイヤの子守歌（番外編28）
b_tyre_hum() {
    narrate "タイヤが、路面を撫でる音が、低く、続いている。"
    narrate "それは、誰にも歌われない、子守歌のようだった。"
    pause 0.5
}

# うとうと（番外編28）
b_first_doze() {
    narrate "まぶたが、重くなってきた。"
    narrate "眠るつもりはないのに、景色が、すこしずつ、ほどけていく。"
    pause 0.5
}

# 肩にもたれる重み（番外編28）
b_shoulder() {
    narrate "いつのまにか、隣の人の頭が、そっと、肩に触れていた。"
    narrate "起こさないように、呼吸を、ひとつ、浅くする。"
    pause 0.5
}

# 眠る他人（番外編28）
b_stranger_sleep() {
    narrate "名前も知らない人の寝息が、ほとんど、聞こえるくらい近い。"
    narrate "同じ夜を、別々の夢で、並んで運ばれていく。"
    pause 0.5
}

# 夜のサービスエリア（番外編28）
art_service_area() {
    art_enabled || return 0
    local lines=(
        ".----------------------------."
        "|    o        o        o     |"
        "|    |        |        |     |"
        "|    |  ______|________|___  |"
        "| ___|_|  []  []  []  []  |_ |"
        "| __________________________ |"
        "'----------------------------'"
        "  ~ サービスエリアの灯 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# サービスエリアの灯（番外編28）
b_service_area() {
    art_service_area
    narrate "バスが、サービスエリアの駐車場に、静かに滑りこむ。"
    narrate "白い灯りの下で、湯気のように、人影がゆらいでいた。"
    pause 0.5
}

# 外の空気（番外編28）
b_stretch() {
    narrate "ステップを降りると、夜の空気が、ひやりと頬に触れた。"
    narrate "伸びをすると、肩の骨が、小さく鳴った。"
    pause 0.5
}

# 自動販売機の缶（番外編28）
b_vending() {
    narrate "自動販売機の前に、小さな列ができる。"
    narrate "取り出し口に落ちた缶の、あたたかさを、両手でしばらく、包んだ。"
    pause 0.5
}

# バスを探す背中（番外編28）
b_return_bus() {
    narrate "同じ形のバスが、並んでいる。"
    narrate "ナンバーを確かめながら歩く背中は、みんな、少しだけ心細そうだ。"
    pause 0.5
}

# 人数の確認（番外編28）
b_count_heads() {
    narrate "運転手が、座席を、ひとつずつ、目で数えていく。"
    narrate "全員そろうと、ほんの少しだけ、肩の力が抜けたように見えた。"
    pause 0.5
}

# くもったガラス窓（番外編28）
art_fogged_window() {
    art_enabled || return 0
    local lines=(
        ".---------------------------."
        "|  . . . . . . . . . . . .  |"
        "|   . . . . . . . . . . . . |"
        "|  . . . . .  :)  . . . . . |"
        "|   . . . . . . . . . . . . |"
        "|  . . . . . . . . . . . .  |"
        "'---------------------------'"
        "  ~ くもった窓 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# くもる窓（番外編28）
b_fog_glass() {
    art_fogged_window
    narrate "車内の暖かさで、窓が、うっすらとくもっていた。"
    narrate "外の灯りは、にじんだ光の粒になって、ガラスのむこうで、ゆれる。"
    pause 0.5
}

# 窓に描く指（番外編28）
b_finger_draw() {
    narrate "指で、窓の曇りを、ひと筆だけ、なぞってみる。"
    narrate "線の向こうだけ、夜の景色が、ぽっかりと、くっきり見えた。"
    pause 0.5
}

# 夢のかけら（番外編28）
b_dream() {
    narrate "浅い眠りのなかで、見たことのない台所の夢を見た。"
    narrate "湯気の立つ鍋の匂いだけが、目覚めたあとも、少し残っている。"
    pause 0.5
}

# トンネルのオレンジ（番外編28）
b_tunnel_orange() {
    narrate "長いトンネルに入ると、窓が、すべて、橙色に染まった。"
    narrate "ひとの顔も、毛布も、みんな、同じあたたかい色になる。"
    pause 0.5
}

# トンネルの反響（番外編28）
b_tunnel_hum() {
    narrate "トンネルの中では、エンジンの音が、壁に跳ね返って、厚くなる。"
    narrate "出口の白い点が、少しずつ、近づいてくる。"
    pause 0.5
}

# ゆれるカーテン（番外編28）
b_loose_curtain() {
    narrate "カーテンの裾が、揺れに合わせて、小さく、左右にゆれる。"
    narrate "その隙間から、ときどき、遠い灯りが、一粒だけ、顔を出す。"
    pause 0.5
}

# 夜中に目が覚める（番外編28）
b_wake_midnight() {
    narrate "夜中に、ふと、目が覚めた。"
    narrate "自分がどこにいるのか、一瞬だけ、わからなくなる。"
    pause 0.5
}

# 橋の上の闇（番外編28）
b_bridge() {
    narrate "橋を渡るとき、窓の外が、ぜんぶ、黒くなる。"
    narrate "その下を、見えない川が、同じ向きに、流れているはずだった。"
    pause 0.5
}

# 遠くの町のあかり（番外編28）
b_distant_town() {
    narrate "遠くの山すそに、小さな町のあかりが、ぽつぽつと固まっている。"
    narrate "あの灯りの下では、今、誰かが、まだ起きているのだろうか。"
    pause 0.5
}

# 小さな鼻歌（番外編28）
b_hum_song() {
    narrate "後ろの席から、ほとんど吐息のような、鼻歌が聞こえる。"
    narrate "どこかで聞いた、知らない曲は、すぐ、眠りにほどけていった。"
    pause 0.5
}

# 冷房の風（番外編28）
b_cold_air() {
    narrate "座席の上から、冷たい風が、細く降りてくる。"
    narrate "毛布を、あごの下まで、引き上げた。"
    pause 0.5
}

# 早朝の停車（番外編28）
b_second_stop() {
    narrate "空がまだ暗いうちに、バスが、小さな停留所で停まった。"
    narrate "扉が開くと、湿った朝の匂いが、車内に、すっと入ってくる。"
    pause 0.5
}

# ひとり降りる人（番外編28）
b_lone_passenger() {
    narrate "後ろの席から、ひとり、静かに降りていく。"
    narrate "荷物を受け取って、振り返らずに、暗い道へ、歩きだした。"
    pause 0.5
}

# 藍色の空（番外編28）
b_blue_dark() {
    narrate "空が、黒から、藍色へ、ゆっくり薄まりはじめた。"
    narrate "どこが境目か、見ようとすると、もうわからない。"
    pause 0.5
}

# 最初の鳥（番外編28）
b_first_birds() {
    narrate "窓の外を、小さな影が、横切った。"
    narrate "夜明けを知らせるように、鳥が、一羽、先に飛んでいく。"
    pause 0.5
}

# 朝もや（番外編28）
b_mist() {
    narrate "谷のあいだに、薄い朝もやが、溜まっている。"
    narrate "バスは、白い海の上を、静かに、渡っていくようだった。"
    pause 0.5
}

# 地平の縁（番外編28）
b_sunrise_edge() {
    narrate "東の空の端が、うっすらと、桃色になってきた。"
    narrate "窓の曇りを、手のひらでぬぐって、その色を、近くで見た。"
    pause 0.5
}

# 窓の外の日の出（番外編28）
art_coach_sunrise() {
    art_enabled || return 0
    local lines=(
        ".--------------------------."
        "|          _.-._           |"
        "|        .'     '.         |"
        "|  ~~~~~(         )~~~~~   |"
        "|  ======================= |"
        "'--------------------------'"
        "  ~ 日の出 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 日の出（番外編28）
b_sunrise() {
    art_coach_sunrise
    narrate "山の稜線から、光の縁が、少しずつ、のぞく。"
    narrate "車内の人が、ひとり、またひとり、顔をあげて、窓を見た。"
    pause 0.6
}

# 目覚める車内（番外編28）
b_wake_cabin() {
    narrate "車内のあちこちで、毛布の動く音がする。"
    narrate "あくびと、伸びと、小さな咳が、いっせいに、朝をむかえる。"
    pause 0.5
}

# 毛布をたたむ（番外編28）
b_folding_blanket() {
    narrate "借りた毛布を、来たときと同じように、きちんと畳む。"
    narrate "ひと晩だけの温もりを、折り目の中に、そっと閉じこめた。"
    pause 0.5
}

# 到着の案内（番外編28）
b_arrival_announce() {
    narrate "マイクが、もうすぐ到着します、と、やわらかく告げる。"
    narrate "夜のあいだ、ずっと同じ声だったことに、いまさら、気づいた。"
    pause 0.5
}

# 降りる朝（番外編28）
b_alight() {
    narrate "バスが、止まり、扉が、ゆっくり開く。"
    narrate "ステップを降りると、窓の中で見ていた朝が、足もとまで、やって来た。"
    narrate "ひと晩ぶんの窓を、背に、新しい一日へ、歩きだす。"
    pause 0.8
}

# 縁側のある家（番外編29）
e_cover() {
    narrate "古い家の南側に、縁側が、ひとつ、ある。"
    narrate "夏のあいだ、その板の上だけ、時間が、ゆっくり流れる。"
    narrate "これは、ひと夏ぶんの、縁側の話。"
    pause 0.6
}

# 開け放った戸（番外編29）
e_sliding_door() {
    narrate "朝いちばんに、ガラス戸が、すべて、開け放たれる。"
    narrate "家の中の空気と、庭の空気が、ひとつに、混ざっていく。"
    pause 0.5
}

# 古い座布団（番外編29）
e_cushion() {
    narrate "縁側の隅に、色のあせた座布団が、二枚、重ねてある。"
    narrate "真ん中だけ、少しへこんでいるのは、誰かの定位置だからだ。"
    pause 0.5
}

# 軒先の風鈴（番外編29）
art_veranda_chime() {
    art_enabled || return 0
    local lines=(
        ".-------------."
        "|     ___     |"
        "|    (___)    |"
        "|     | |     |"
        "|     | |     |"
        "|     |_|     |"
        "|    [   ]    |"
        "'-------------'"
        "  ~ 風鈴 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 風鈴（番外編29）
e_wind_chime() {
    art_veranda_chime
    narrate "軒先に、ガラスの風鈴が、ひとつ、ぶら下がっている。"
    narrate "風が通ると、涼しさだけが、ちりん、と、鳴った。"
    pause 0.5
}

# 磨かれた縁板（番外編29）
e_wooden_floor() {
    narrate "縁側の板は、長い年月で、あめ色に光っている。"
    narrate "素足で歩くと、日なたの温度が、足の裏から、のぼってくる。"
    pause 0.5
}

# 蝉の声（番外編29）
e_cicada() {
    narrate "庭の木で、蝉が、いっせいに鳴きはじめた。"
    narrate "声が厚くなるほど、かえって、あたりが、静かに感じられる。"
    pause 0.5
}

# 朝顔（番外編29）
e_morning_glory() {
    narrate "垣根に、朝顔が、青い花を、いくつも開いている。"
    narrate "昼になる前に、もう、しぼみかけているのが、少し、惜しい。"
    pause 0.5
}

# 打ち水（番外編29）
e_sprinkler() {
    narrate "ひしゃくで、庭の土に、水をまく。"
    narrate "黒くなった地面から、すっと、涼しい匂いが、立ちのぼった。"
    pause 0.5
}

# 縁側の蚊取り線香（番外編29）
art_mosquito_coil() {
    art_enabled || return 0
    local lines=(
        ".----------------."
        "|     ~   ~      |"
        "|   ~   ~        |"
        "|    .------.    |"
        "|   ( ( @ )  )   |"
        "|    '------'    |"
        "|  [==========]  |"
        "'----------------'"
        "  ~ 蚊取り線香 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 蚊取り線香（番外編29）
e_mosquito_coil() {
    art_mosquito_coil
    narrate "夕方になると、縁側の端で、蚊取り線香に、火がともる。"
    narrate "細い煙が、ゆっくり、ねじれながら、軒の外へ出ていく。"
    pause 0.5
}

# うちわ（番外編29）
e_fan() {
    narrate "うちわの柄は、手の脂で、すべすべに光っている。"
    narrate "ゆっくり、あおぐたび、風が、袖口から、入ってくる。"
    pause 0.5
}

# 祖母の膝（番外編29）
e_grandmother() {
    narrate "祖母は、縁側に、小さく座って、豆のさやを剥いている。"
    narrate "膝の上の笊に、緑色の粒が、ころころと、たまっていく。"
    pause 0.5
}

# すいか（番外編29）
e_watermelon() {
    narrate "井戸水で冷やした、すいかが、まな板の上に、置かれた。"
    narrate "包丁が入ると、ぱきり、と、甘い音がして、赤が、あらわれる。"
    pause 0.5
}

# 種飛ばし（番外編29）
e_seeds() {
    narrate "縁側に、子どもたちが、並んで座っている。"
    narrate "口からとばした黒い種が、庭の土に、ぽつぽつと、落ちていく。"
    pause 0.5
}

# 麦茶（番外編29）
e_barley_tea() {
    narrate "麦茶の入ったガラスの器に、水滴が、びっしりついている。"
    narrate "手に取ると、指のあとが、そこだけ、透明になる。"
    pause 0.5
}

# 氷の音（番外編29）
e_ice() {
    narrate "氷が、グラスの中で、からんと、向きを変えた。"
    narrate "その音ひとつで、暑さが、ほんの少し、後ずさりする。"
    pause 0.5
}

# 昼寝（番外編29）
e_afternoon_nap() {
    narrate "昼下がり、縁側の板の上に、そのまま、ごろりと横になる。"
    narrate "頬に、木目の跡がつくのも、夏の、勲章のようなものだ。"
    pause 0.5
}

# 縁側の影（番外編29）
e_shadow_edge() {
    narrate "軒の影が、午後のあいだに、すこしずつ、縁側の奥へ、伸びてくる。"
    narrate "日なたと日かげの境目が、ゆっくり、座布団の上を、通りすぎた。"
    pause 0.5
}

# やもり（番外編29）
e_gecko() {
    narrate "ガラス戸の外側に、やもりが、一匹、貼りついている。"
    narrate "白い腹が、ひんやりと、透けて見えた。"
    pause 0.5
}

# 遠い雷（番外編29）
e_thunder_far() {
    narrate "遠くの山のほうで、雷が、低く、ごろごろと鳴った。"
    narrate "空の端だけが、墨を流したように、暗くなっている。"
    pause 0.5
}

# 夕立（番外編29）
e_evening_shower() {
    narrate "風が、急に、冷たくなったかと思うと、大粒の雨が、落ちてきた。"
    narrate "庭の土が、いっせいに、音を立てて、色を変える。"
    pause 0.5
}

# 雨の匂い（番外編29）
e_rain_smell() {
    narrate "夕立のあとの庭は、土と草の匂いで、いっぱいになる。"
    narrate "深く息を吸うと、夏が、一度だけ、洗いなおされた気がした。"
    pause 0.5
}

# 軒のしずく（番外編29）
e_dripping_eaves() {
    narrate "軒先から、しずくが、一定の間をあけて、落ちている。"
    narrate "落ちるたびに、石の上で、小さな、丸い音がする。"
    pause 0.5
}

# 雨あがりの涼しさ（番外編29）
e_cool_after() {
    narrate "雨があがって、縁側に、ひんやりした風が、通りぬけた。"
    narrate "濡れた庭木の葉が、いちまいずつ、光っている。"
    pause 0.5
}

# かたつむり（番外編29）
e_snail() {
    narrate "紫陽花の葉の上を、かたつむりが、ゆっくり、這っている。"
    narrate "あとに残る細い光の筋が、誰かの、書きかけの手紙のようだ。"
    pause 0.5
}

# 垣根ごしの声（番外編29）
e_neighbor_voice() {
    narrate "垣根のむこうから、隣の人の声が、ふわりと届く。"
    narrate "「今年は、暑いねえ」。同じ挨拶が、毎年、少しずつ違う意味で、返ってくる。"
    pause 0.5
}

# ひぐらし（番外編29）
e_cicada_evening() {
    narrate "夕方になると、蝉の声が、ひぐらしに、入れ替わる。"
    narrate "高く、細く、鳴いたあと、ふっと、途切れる。"
    pause 0.5
}

# 線香花火（番外編29）
e_sparkler() {
    narrate "子どもたちが、縁側の端に、しゃがみこんで、線香花火を持つ。"
    narrate "小さな火の玉が、ふくらんで、ぱちぱちと、はじけて、落ちた。"
    pause 0.5
}

# 庭のほたる（番外編29）
art_firefly_dusk() {
    art_enabled || return 0
    local lines=(
        ".---------------------------."
        "|   .    *      .      *    |"
        "|        .  *         .     |"
        "|    *         .    *       |"
        "|   w W w  W  w w  W w  w W |"
        "'---------------------------'"
        "  ~ ほたる ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# ほたる（番外編29）
e_firefly() {
    art_firefly_dusk
    narrate "庭の暗がりに、ほたるが、ひとつ、ふたつ、灯りはじめた。"
    narrate "ゆっくりした点滅は、まるで、誰かの、小さな呼吸のようだった。"
    pause 0.5
}

# 夏休みの絵日記（番外編29）
art_picture_diary() {
    art_enabled || return 0
    local lines=(
        ".----------------------."
        "|  8/14   はれ         |"
        "|  ~~~~~~~~~~~~~~~~    |"
        "|       (  o  )/       |"
        "|   すいか と ふうりん |"
        "'----------------------'"
        "  ~ 絵日記 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SAKURA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 絵日記（番外編29）
e_diary() {
    art_picture_diary
    narrate "縁側で、子どもが、絵日記を、広げている。"
    narrate "今日の天気の欄に、大きな、太陽が、描き込まれた。"
    pause 0.5
}

# 色鉛筆（番外編29）
e_crayon() {
    narrate "色鉛筆の缶の中で、緑だけが、極端に、短くなっている。"
    narrate "夏の絵は、どうしても、緑が、足りなくなる。"
    pause 0.5
}

# 夏休みの宿題（番外編29）
e_homework() {
    narrate "宿題のドリルは、縁側の隅に、少しだけ開いたまま、置かれている。"
    narrate "ページの端に、すいかの汁が、薄いしみになって、残っていた。"
    pause 0.5
}

# 蟻の行列（番外編29）
e_ant_line() {
    narrate "縁の下から、蟻の行列が、庭の向こうへ、続いている。"
    narrate "落ちた種ひとつを、みんなで、運んでいるところだった。"
    pause 0.5
}

# 麦わら帽子（番外編29）
e_straw_hat() {
    narrate "縁側の柱に、麦わら帽子が、ひとつ、引っかけてある。"
    narrate "つばの縁が、少しほつれているのは、よく、かぶられた証拠だ。"
    pause 0.5
}

# かき氷（番外編29）
e_shaved_ice() {
    narrate "氷をかく音が、台所から、ざりざりと、聞こえてくる。"
    narrate "器いっぱいの白い山に、赤い蜜が、ゆっくり、流れていく。"
    pause 0.5
}

# 頭にくる冷たさ（番外編29）
e_brain_freeze() {
    narrate "ひと口で、勢いよく食べて、こめかみが、きいんと痛む。"
    narrate "みんな、同じ顔で、目を閉じて、笑っていた。"
    pause 0.5
}

# 畳の匂い（番外編29）
e_tatami() {
    narrate "座敷の畳は、夏の湿気を吸って、いつもより、濃い匂いがする。"
    narrate "い草の匂いは、嗅いだ瞬間に、どこかの夏へ、連れて帰ってくれる。"
    pause 0.5
}

# ラジオの声（番外編29）
e_radio_voice() {
    narrate "台所の棚のラジオから、遠い町の天気予報が、流れている。"
    narrate "声は、ほとんど、風鈴の音に、まぎれて聞こえた。"
    pause 0.5
}

# 月の縁側（番外編29）
e_moon() {
    narrate "夜になると、縁側の板に、月の光が、薄く、四角く落ちる。"
    narrate "その四角を、そっと、踏まないように、歩いてみた。"
    pause 0.5
}

# 星（番外編29）
e_stars() {
    narrate "電気を消すと、空に、星が、びっしりと浮かんでくる。"
    narrate "寝転がって見上げると、天井が、ぜんぶ、空に変わった。"
    pause 0.5
}

# 迎え火（番外編29）
e_welcome_fire() {
    narrate "お盆の夕方、玄関先で、小さな迎え火が、焚かれた。"
    narrate "ゆらぐ炎のそばで、祖母が、静かに、手を合わせている。"
    pause 0.5
}

# 遠い人への葉書（番外編29）
e_postcard() {
    narrate "縁側の机で、遠くに住む人へ、葉書を一枚書く。"
    narrate "近況の最後に、「こちらは、風鈴が、よく鳴っています」と、添えた。"
    pause 0.5
}

# 夕涼み（番外編29）
e_dusk_cooler() {
    narrate "日が落ちると、縁側に、近所の人たちが、ぽつぽつと集まってくる。"
    narrate "とりとめのない話が、夜風に、ほどけていく。"
    pause 0.5
}

# 八月のおわり（番外編29）
e_end_of_august() {
    narrate "カレンダーの八月が、残り、あとわずかになった。"
    narrate "宿題の山と、夏の終わりの寂しさが、同じ速さで、近づいてくる。"
    pause 0.5
}

# 減っていく蝉（番外編29）
e_cicada_fewer() {
    narrate "朝の蝉の声が、数日前より、たしかに、薄くなっている。"
    narrate "庭の隅で、動かなくなった蝉が、静かに、地面に、還っていた。"
    pause 0.5
}

# 最初の涼しい風（番外編29）
e_first_cool() {
    narrate "ある朝、縁側を渡る風が、ほんの少しだけ、冷たかった。"
    narrate "夏が、荷物を、ひとつずつ、まとめはじめている。"
    pause 0.5
}

# 風鈴をしまう（番外編29）
e_chime_store() {
    narrate "軒先の風鈴が、外されて、紙に、そっとくるまれる。"
    narrate "ガラスの音は、また来年まで、箱の中で、眠る。"
    pause 0.5
}

# 赤とんぼ（番外編29）
e_red_dragonfly() {
    narrate "庭の上を、赤とんぼが、群れになって、飛んでいる。"
    narrate "縁側の柱の先に、一匹だけ、じっと、とまった。"
    pause 0.5
}

# 最後の絵日記（番外編29）
e_diary_last() {
    narrate "夏休み最後の絵日記には、縁側の絵が、描かれていた。"
    narrate "風鈴も、すいかも、祖母も、少し大きめに、描いてある。"
    pause 0.5
}

# 秋のはじまり（番外編29）
e_autumn_air() {
    narrate "夕方の空気に、どこか、澄んだ匂いが、混ざりはじめた。"
    narrate "ガラス戸を、半分だけ閉めて、ちょうどいい、と思う。"
    pause 0.5
}

# ひと夏のあと（番外編29）
e_empty_veranda() {
    narrate "縁側には、いま、誰もいない。"
    narrate "座布団の凹みと、すいかの種の跡だけが、板の上に、残っている。"
    narrate "ひと夏ぶんの時間は、あめ色の板の中に、静かに、しまわれた。"
    pause 0.8
}

# 夜明けの港（番外編30）
x_cover() {
    narrate "夜明け前の港に、最初の、トラックの音が入ってくる。"
    narrate "まだ、空と海の境目が、ひとつの灰色に、溶けている。"
    narrate "これは、ある朝市の、ひと朝ぶんの、話。"
    pause 0.6
}

# 氷の音（番外編30）
x_ice() {
    narrate "荷台から、大きな氷の塊が、ごろんと、下ろされる。"
    narrate "割れる音が、冷たい空気の中で、よく響いた。"
    pause 0.5
}

# 岸壁に並ぶ木箱（番外編30）
art_harbor_crates() {
    art_enabled || return 0
    local lines=(
        ".--------------------------."
        "|  ____  ____  ____  ____  |"
        "| |    ||    ||    ||    | |"
        "| |____||____||____||____| |"
        "| |    ||    ||    ||    | |"
        "| |____||____||____||____| |"
        "'--------------------------'"
        "  ~ 岸壁に並ぶ箱 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 木箱の列（番外編30）
x_crates() {
    art_harbor_crates
    narrate "発泡スチロールの箱が、岸壁に、ずらりと並ぶ。"
    narrate "蓋の隙間から、青い光が、ちらりと、のぞいた。"
    pause 0.5
}

# 消える街灯（番外編30）
x_lamp_off() {
    narrate "岸壁の街灯が、ひとつずつ、静かに消えていく。"
    narrate "かわりに、東の空が、うすい桃色を、にじませはじめた。"
    pause 0.5
}

# 最初のかもめ（番外編30）
x_gull_first() {
    narrate "最初のかもめが、屋根の端に、ふわりと降りた。"
    narrate "それを合図のように、あちこちで、羽音が、重なりはじめる。"
    pause 0.5
}

# 潮の匂い（番外編30）
x_tide() {
    narrate "風が変わるたびに、潮の匂いが、濃くなったり、薄くなったりする。"
    narrate "鼻の奥に、昨日の海が、まだ、少しだけ、残っている。"
    pause 0.5
}

# 入ってくる船（番外編30）
x_boat_in() {
    narrate "沖から、小さな船が、ひとつ、ゆっくり戻ってくる。"
    narrate "舳先が白い波を割って、港の水面に、細い線を引いた。"
    pause 0.5
}

# 水揚げ（番外編30）
x_unload() {
    narrate "網から、銀色の魚が、箱の中へ、滑りこんでいく。"
    narrate "朝の光を、一匹ずつ、少しだけ、持ち帰ってきたようだ。"
    pause 0.5
}

# 青いシート（番外編30）
x_tarp() {
    narrate "仮設の台の上に、青いシートが、ぴんと張られる。"
    narrate "端を、ブロックで押さえる手つきは、毎朝、同じだ。"
    pause 0.5
}

# 店先を整える（番外編30）
x_stall_setup() {
    narrate "台の上に、魚が、種類ごとに、並べられていく。"
    narrate "目と目の向きまで、なんとなく、そろえてある。"
    pause 0.5
}

# 値札の字（番外編30）
x_chalk_price() {
    narrate "小さな黒板に、白いチョークで、値段が書かれる。"
    narrate "三の字だけ、いつも、少しだけ、右に傾いている。"
    pause 0.5
}

# 朝市の古い秤（番外編30）
art_market_scale() {
    art_enabled || return 0
    local lines=(
        ".-------------------."
        "|         |         |"
        "|    .----+----.    |"
        "|    |    |    |    |"
        "|   ( )   |   ( )   |"
        "|    '-.__|__.-'    |"
        "|      [_____]      |"
        "'-------------------'"
        "  ~ 古い秤 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 秤（番外編30）
x_scale() {
    art_market_scale
    narrate "古い秤の針が、ことん、と揺れて、止まる。"
    narrate "いつもの重さに、おまけの分だけ、そっと上乗せされた。"
    pause 0.5
}

# ホースの水（番外編30）
x_hose() {
    narrate "ホースから、勢いよく、水が流れ出す。"
    narrate "濡れた路面が、朝の空を、そのまま映して、揺れた。"
    pause 0.5
}

# 最初のお客（番外編30）
x_first_customer() {
    narrate "最初のお客は、いつもの、早起きの常連さん。"
    narrate "財布から小銭を出す前に、まず、魚の顔を、眺めている。"
    pause 0.5
}

# 呼び声（番外編30）
x_patter() {
    narrate "今朝の呼び声は、少し、かすれていた。"
    narrate "それでも、声が出ると、周りの店も、つられて、張り上げる。"
    pause 0.5
}

# 魚の目（番外編30）
x_fish_eye() {
    narrate "澄んだ目の魚を、指さして、これ、とお客が言う。"
    narrate "売るほうも、買うほうも、目だけは、嘘をつかないと知っている。"
    pause 0.5
}

# 新聞紙の包み（番外編30）
x_wrap_paper() {
    narrate "魚は、新聞紙で、手際よく、くるまれていく。"
    narrate "三度折って、端を、ぽんと押さえるだけで、できあがり。"
    pause 0.5
}

# お釣りの小銭（番外編30）
x_change() {
    narrate "お釣りの小銭が、掌から掌へ、渡される。"
    narrate "指先が、ほんの一瞬だけ、冷たい水のにおいを、運んだ。"
    pause 0.5
}

# 朝の屋台の湯気（番外編30）
art_steam_stall() {
    art_enabled || return 0
    local lines=(
        ".-------------------."
        "|      ~  ~  ~      |"
        "|     (  (  (       |"
        "|   .-----------.   |"
        "|   | o  o  o   |   |"
        "|   |___________|   |"
        "|    |_|     |_|    |"
        "'-------------------'"
        "  ~ 朝の屋台 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 湯気の屋台（番外編30）
x_steam_stall() {
    art_steam_stall
    narrate "市場の端で、屋台の鍋が、白い湯気を立てはじめた。"
    narrate "寒い朝ほど、あの湯気は、遠くからでも、よく見える。"
    pause 0.5
}

# 味噌汁の紙コップ（番外編30）
x_soup_cup() {
    narrate "紙コップの味噌汁を、両手で、包みこむ。"
    narrate "指の先から、ゆっくり、朝が、あたたまってくる。"
    pause 0.5
}

# 帽子の老人（番外編30）
x_old_cap() {
    narrate "古い帽子をかぶった老人が、岸壁の端に、腰をおろす。"
    narrate "何も買わずに、ただ、船の出入りを、見ている。"
    pause 0.5
}

# 袋を持つ子（番外編30）
x_child_bag() {
    narrate "小さな子が、自分の背丈ほどの袋を、両手で提げている。"
    narrate "中身は、きっと、今夜の、いちばん大きな話題だ。"
    pause 0.5
}

# 待つ犬（番外編30）
x_dog() {
    narrate "店の脇で、犬が、行儀よく、座って待っている。"
    narrate "尻尾だけが、足音に合わせて、小さく、揺れていた。"
    pause 0.5
}

# 猫の分け前（番外編30）
x_cat_share() {
    narrate "台の下で、猫が、そっと、顔を上げる。"
    narrate "小さな魚の頭が、ひとつ、黙って、そこへ置かれた。"
    pause 0.5
}

# 塩の白（番外編30）
x_salt() {
    narrate "干物に、ひとつかみの塩が、ぱらりと振られる。"
    narrate "白い粒が、朝日を拾って、小さな星屑のように、光った。"
    pause 0.5
}

# 干物の列（番外編30）
x_dried_fish() {
    narrate "軒先の縄に、干物が、同じ間隔で、並んでいる。"
    narrate "風が通るたびに、順番に、ひとつずつ、揺れた。"
    pause 0.5
}

# 海藻の籠（番外編30）
x_seaweed() {
    narrate "竹の籠の中で、海藻が、しっとりと、濡れている。"
    narrate "手に取ると、海の匂いが、指の間から、こぼれた。"
    pause 0.5
}

# 台車の音（番外編30）
x_cart() {
    narrate "狭い通路を、台車が、ごとごとと、通っていく。"
    narrate "みんな、慣れた動きで、半歩ずつ、体をずらす。"
    pause 0.5
}

# 迷う旅人（番外編30）
x_traveller() {
    narrate "大きな鞄の旅人が、どの店を見ようか、迷っている。"
    narrate "三軒目で、ようやく、笑顔の店先に、足を止めた。"
    pause 0.5
}

# 味見の一切れ（番外編30）
x_sample() {
    narrate "小さく切った身が、爪楊枝に刺して、差し出される。"
    narrate "口に入れた途端、遠慮が、ふっとほどけた。"
    pause 0.5
}

# 高くなる日（番外編30）
x_sun_up() {
    narrate "日が、屋根の高さまで、昇ってきた。"
    narrate "ガラスの箱も、氷も、いっせいに、きらきらと、騒ぎだす。"
    pause 0.5
}

# 庇の影（番外編30）
x_awning_shadow() {
    narrate "庇の影が、少しずつ、台の上を、動いていく。"
    narrate "魚の上に光が当たらないよう、店の人が、そっと台を引いた。"
    pause 0.5
}

# 長靴（番外編30）
x_boots() {
    narrate "並んだ長靴が、どれも、同じように、濡れて光っている。"
    narrate "それでも、持ち主の足音は、ちゃんと、ひとつずつ、違う。"
    pause 0.5
}

# 港の拡声器（番外編30）
x_loudspeaker() {
    narrate "港の拡声器から、今日の潮の時刻が、ゆっくりと流れる。"
    narrate "聞き流していても、体のほうが、先に、うなずいていた。"
    pause 0.5
}

# 競りの鐘（番外編30）
x_bell() {
    narrate "遠くで、競りの鐘が、一度だけ、鳴った。"
    narrate "それを聞くと、市場全体が、少しだけ、背筋を伸ばす。"
    pause 0.5
}

# 値切り（番外編30）
x_bargain() {
    narrate "値切る声と、渋る声が、軽く、ぶつかりあう。"
    narrate "最後は、笑い声で、ちょうど真ん中に、落ち着いた。"
    pause 0.5
}

# おまけ（番外編30）
x_omake() {
    narrate "袋の口から、小さな貝が、ひとつ、こぼれ落ちた。"
    narrate "おまけだよ、と言われて、受け取った手が、あたたかくなった。"
    pause 0.5
}

# かもめの横取り（番外編30）
x_gull_steal() {
    narrate "一瞬の隙に、かもめが、台の端から、小魚をさらっていく。"
    narrate "怒鳴り声のあとに、誰かが、小さく、噴きだした。"
    pause 0.5
}

# 濡れた床（番外編30）
x_wet_floor() {
    narrate "通路の床は、いつも、うっすらと濡れている。"
    narrate "歩く人の靴底が、小さな、拍子を刻んでいた。"
    pause 0.5
}

# 風向き（番外編30）
x_wind_turn() {
    narrate "風向きが、ふいに、変わった。"
    narrate "旗も、のれんも、いっせいに、向きを変える。"
    pause 0.5
}

# 昼の汽笛（番外編30）
x_noon_horn() {
    narrate "昼の汽笛が、港いっぱいに、ひと息で、響きわたった。"
    narrate "市場の声が、一拍だけ、止まって、また、動きだす。"
    pause 0.5
}

# まばらになる人（番外編30）
x_thin_crowd() {
    narrate "人影が、少しずつ、まばらになっていく。"
    narrate "台の上の魚も、ひとつ、またひとつ、数が減る。"
    pause 0.5
}

# 売れ残り（番外編30）
x_leftover() {
    narrate "売れ残った魚が、氷の上で、静かに、待っている。"
    narrate "夕方の、まかないの匂いを、みんな、もう思い浮かべていた。"
    pause 0.5
}

# 溶けた氷（番外編30）
x_ice_melt() {
    narrate "氷は、いつのまにか、小さな丸い石になっていた。"
    narrate "ひとかけらを、指で、つまむと、あっという間に水になる。"
    pause 0.5
}

# 洗い流す（番外編30）
x_wash_down() {
    narrate "店の人たちが、水を撒いて、床を洗いはじめる。"
    narrate "鱗が、小さな光になって、排水溝へ、流れていった。"
    pause 0.5
}

# シートをたたむ（番外編30）
x_fold_tarp() {
    narrate "青いシートが、ばさりと、はがされる。"
    narrate "端と端を合わせて、二人で、歩み寄りながら、たたんだ。"
    pause 0.5
}

# 最後のお客（番外編30）
x_last_customer() {
    narrate "最後のお客が、小さな袋をひとつ、提げて去っていく。"
    narrate "その背中を、店の人は、いつもより、少し長く、見送った。"
    pause 0.5
}

# たたまれた庇（番外編30）
art_folded_awning() {
    art_enabled || return 0
    local lines=(
        ".----------------------."
        "|    _______________   |"
        "|   |===============|  |"
        "|   |_______________|  |"
        "|    | |         | |   |"
        "'----------------------'"
        "  ~ たたまれた庇 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 庇をたたむ（番外編30）
x_fold_awning() {
    art_folded_awning
    narrate "庇が、ゆっくりと、たたまれていく。"
    narrate "朝のあいだじゅう、広げられていたものが、細い棒に、もどった。"
    pause 0.5
}

# 小銭を数える（番外編30）
x_count_coins() {
    narrate "缶の中の小銭を、掌に、あけて、数える。"
    narrate "音で数えると、今日の朝が、だいたい、わかる。"
    pause 0.5
}

# 静かな岸壁（番外編30）
x_empty_harbor() {
    narrate "岸壁は、ふたたび、波の音だけになった。"
    narrate "水の上に、朝の名残の羽根が、ひとつ、ゆらゆら、浮かんでいる。"
    narrate "あしたも、ここで、朝が、始まる。"
    pause 0.8
}

# 最初の便せん（番外編31）
z_cover() {
    narrate "海に突き出た小さな灯台の、いちばん上の部屋で、便せんを広げる。"
    narrate "宛名は、書かない。あなた、とだけ、一行目に置いた。"
    narrate "これは、ある灯台守の、ひと巡りの季節の手紙。"
    pause 0.6
}

# 螺旋の階段（番外編31）
z_stairs() {
    narrate "百段あまりの階段を、毎晩、同じ歩幅で、のぼる。"
    narrate "手すりの冷たさは、季節ごとに、少しずつ、違う。"
    pause 0.5
}

# 灯室のレンズ（番外編31）
art_lighthouse_lamp() {
    art_enabled || return 0
    local lines=(
        ".-----------------."
        "|       .-.       |"
        "|      ( * )      |"
        "|     .-'-'-.     |"
        "|     |  O  |     |"
        "|     |_____|     |"
        "|       | |       |"
        "'-----------------'"
        "  ~ 灯室のレンズ ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 灯室（番外編31）
z_lamp_room() {
    art_lighthouse_lamp
    narrate "いちばん上の灯室には、大きなレンズが、ひとつだけある。"
    narrate "夕方、そこに、最初の光が灯るのを、最初に見るのが、役目だ。"
    pause 0.5
}

# レンズの磨き（番外編31）
z_lens_polish() {
    narrate "やわらかい布で、レンズを、円を描くように、磨く。"
    narrate "ひとつのくもりも、遠い船には、星の欠けに見えるかもしれないから。"
    pause 0.5
}

# 春の海（番外編31）
z_spring_sea() {
    narrate "春の海は、色が、冬より、やさしい。"
    narrate "波の縁が、薄い緑にほどけて、岩に、そっと、触れている。"
    pause 0.5
}

# 月に一度の補給船（番外編31）
art_supply_boat() {
    art_enabled || return 0
    local lines=(
        ".----------------------."
        "|          |>          |"
        "|     _____|______     |"
        "|    (___o__o__o__)    |"
        "|  ~~~~~~~~~~~~~~~~~~  |"
        "'----------------------'"
        "  ~ 月に一度の補給船 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 補給船（番外編31）
z_supply_boat() {
    art_supply_boat
    narrate "月に一度、補給船が、白い波を引いて、やってくる。"
    narrate "荷を受け取る手より先に、挨拶が、ひとつ、上陸する。"
    pause 0.5
}

# やかん（番外編31）
z_kettle() {
    narrate "小さなやかんが、窓辺で、細く、湯気をあげる。"
    narrate "海の見える部屋の湯は、なぜか、いつも、少しだけ、おいしい。"
    pause 0.5
}

# かもめの巣（番外編31）
z_gull_nest() {
    narrate "手すりの陰に、かもめが、巣をつくりはじめた。"
    narrate "追い払わずに、そっと、洗濯物を、一枚ぶん、避けて干す。"
    pause 0.5
}

# 灯台日誌（番外編31）
z_logbook() {
    narrate "その日の天気と、風の向きを、日誌に、書きとめる。"
    narrate "同じ言葉が並ぶ頁ほど、ほんとうは、静かな日々の証だ。"
    pause 0.5
}

# 雨の窓（番外編31）
z_rain_window() {
    narrate "雨の日は、窓の外が、白一色になる。"
    narrate "灯りだけが、見えない船に向かって、まっすぐ、伸びている。"
    pause 0.5
}

# 最初の嵐（番外編31）
z_first_storm() {
    narrate "夏のはじめ、最初の嵐が、岬を、まるごと包んだ。"
    narrate "塔の壁が、波のたびに、低く、うなずくように、鳴った。"
    pause 0.5
}

# 嵐の夜の灯り（番外編31）
z_storm_night() {
    narrate "その夜は、一睡もせずに、灯りを守った。"
    narrate "光の筋の向こうで、波が、白い腕のように、立ちあがっては、崩れた。"
    pause 0.5
}

# 汽笛への答え（番外編31）
z_ship_horn() {
    narrate "闇の向こうから、低い汽笛が、ひとつ、聞こえた。"
    narrate "答えのかわりに、灯りを、二度だけ、瞬かせる。"
    pause 0.5
}

# 嵐のあと（番外編31）
z_morning_after() {
    narrate "夜が明けると、海は、嘘のように、凪いでいた。"
    narrate "岩の上に、昨夜の波の跡が、白く、残っている。"
    pause 0.5
}

# 打ち上げられた物（番外編31）
z_driftwood() {
    narrate "波打ち際に、木片や、縄や、小さな瓶が、打ち上げられていた。"
    narrate "どれも、遠い誰かの、昨日の、続きだったものだ。"
    pause 0.5
}

# 夏の海（番外編31）
z_summer_sea() {
    narrate "夏の海は、空よりも、深い青をしている。"
    narrate "水平線が、ひと筆で引いたように、まっすぐだった。"
    pause 0.5
}

# 熱い手すり（番外編31）
z_hot_rail() {
    narrate "昼間の手すりは、触れないほど、熱くなる。"
    narrate "夕方には、同じ鉄が、風を吸って、ひんやり、落ち着く。"
    pause 0.5
}

# 遠い水泳（番外編31）
z_swimmers() {
    narrate "岬の向こうの砂浜で、小さな影が、波と遊んでいる。"
    narrate "歓声は、風に千切られて、笑い声の欠片だけ、届いた。"
    pause 0.5
}

# 子どもの訪問（番外編31）
z_child_visit() {
    narrate "補給船に乗って、小さな子どもが、一緒に、のぼってきた。"
    narrate "階段の数を、大きな声で数えて、八十七で、やめてしまった。"
    pause 0.5
}

# 窓辺の紙の舟（番外編31）
art_paper_boat() {
    art_enabled || return 0
    local lines=(
        ".---------------------."
        "|         /|          |"
        "|        / |          |"
        "|       /  |          |"
        "|    __/___|___       |"
        "|   (_________)       |"
        "|  ~~~~~~~~~~~~~~~~~  |"
        "'---------------------'"
        "  ~ 窓辺の紙の舟 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SAKURA}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 紙の舟（番外編31）
z_paper_boat() {
    art_paper_boat
    narrate "帰りぎわ、子どもが、小さな紙の舟を、置いていった。"
    narrate "灯室の窓辺で、レンズの光を、静かに、浮かべている。"
    pause 0.5
}

# クレヨンの絵（番外編31）
z_crayon() {
    narrate "紙の裏に、赤と黄色のクレヨンで、灯台が描かれていた。"
    narrate "光の線だけが、画用紙の外まで、はみ出している。"
    pause 0.5
}

# 満天の星（番外編31）
z_stars() {
    narrate "雲のない夜は、星が、海まで、降りてくる。"
    narrate "レンズの光と星の光が、水面で、ひとつに、重なった。"
    pause 0.5
}

# 灯に寄る蛾（番外編31）
z_moth() {
    narrate "灯室の窓に、小さな蛾が、何度も、ぶつかる。"
    narrate "窓を、少しだけ開けて、闇のほうへ、そっと、送り返した。"
    pause 0.5
}

# 夜の手紙（番外編31）
z_night_letter() {
    narrate "夜勤の合間に、ペンを取って、続きを書く。"
    narrate "届くかどうかは、どうでもよくて、ただ、書きたい夜がある。"
    pause 0.5
}

# インクの減り（番外編31）
z_ink_low() {
    narrate "万年筆の、インクが、残りわずかになった。"
    narrate "次の補給船まで、一行ずつ、大事に、使うことにする。"
    pause 0.5
}

# 秋の風（番外編31）
z_autumn_wind() {
    narrate "秋の風は、海の匂いに、枯れ草の匂いを、混ぜて運ぶ。"
    narrate "窓を開けると、頁が、ぱらぱらと、勝手にめくれた。"
    pause 0.5
}

# 渡り鳥（番外編31）
z_migrating() {
    narrate "夕暮れの空を、鳥の群れが、長い線になって、渡っていく。"
    narrate "灯りを点けるのは、その影が、塔の上を、通り過ぎてからにした。"
    pause 0.5
}

# 最初の霧（番外編31）
z_first_fog() {
    narrate "朝、窓を開けたら、世界が、真っ白だった。"
    narrate "海も、空も、岩も、すべてが、ひとつの息の中にいる。"
    pause 0.5
}

# 霧の夜（番外編31）
z_fog_night() {
    narrate "霧の夜は、灯りの筋が、ふだんより、太く見える。"
    narrate "光が、空気の粒に触れながら、ゆっくり、進んでいく。"
    pause 0.5
}

# 霧笛の返事（番外編31）
z_fog_horn() {
    narrate "霧笛を、一定の間隔で、鳴らしつづける。"
    narrate "しばらくして、遠くから、細い汽笛が、ひとつ、返ってきた。"
    pause 0.5
}

# ひとりの夜食（番外編31）
z_lonely_supper() {
    narrate "夜食は、冷めたおにぎりと、熱いお茶。"
    narrate "窓の外の闇を、器の湯気が、ほんのり、曇らせた。"
    pause 0.5
}

# 遠い船の灯（番外編31）
z_far_ship() {
    narrate "水平線の近くを、遠い船の灯が、ゆっくり横切っていく。"
    narrate "あの灯の下にも、誰かの、夜食が、あるのだろう。"
    pause 0.5
}

# 錆止め（番外編31）
z_rust() {
    narrate "手すりの錆を、ブラシで、そっと落とす。"
    narrate "海風は、毎年、同じ場所から、静かに、爪を立てる。"
    pause 0.5
}

# 白い塗り直し（番外編31）
z_repaint() {
    narrate "晴れた日に、塔の壁を、白く塗り直した。"
    narrate "刷毛の跡が、少しだけ、波の形に、似ていた。"
    pause 0.5
}

# 冬の入り口（番外編31）
z_winter_door() {
    narrate "朝の水たまりに、薄い氷が、張っていた。"
    narrate "靴の先で、そっと割ると、ちいさな、鈴のような音がした。"
    pause 0.5
}

# 凍る手すり（番外編31）
z_ice_rail() {
    narrate "手すりに、霜が降りて、白い筋ができる。"
    narrate "手袋の指先で、そこだけ、ひとすじ、文字を書いた。"
    pause 0.5
}

# 雪の海（番外編31）
z_snow_sea() {
    narrate "雪が、灰色の海へ、音もなく、降りつづける。"
    narrate "波に触れた雪は、一瞬も、形を残さない。"
    pause 0.5
}

# 小さなストーブ（番外編31）
z_small_stove() {
    narrate "小さなストーブの上で、みかんの皮が、ゆっくり、乾く。"
    narrate "甘い匂いが、冬の部屋を、少しだけ、広くした。"
    pause 0.5
}

# 冬の小包（番外編31）
z_winter_parcel() {
    narrate "補給船が、ひとつの小さな包みを、運んできた。"
    narrate "差出人の名前は、うすく、にじんで、読めなかった。"
    pause 0.5
}

# 年の暮れ（番外編31）
z_year_end() {
    narrate "年の暮れの夜も、灯りは、いつも通り、点く。"
    narrate "遠くの港から、除夜の鐘が、風の端に、かすかに混ざった。"
    pause 0.5
}

# 点けた夜の数（番外編31）
z_count_nights() {
    narrate "日誌の余白に、今年、灯りを点けた夜の数を、数えてみる。"
    narrate "数字にすると、思ったより、ずっと、ささやかだった。"
    pause 0.5
}

# 灯台守の机（番外編31）
art_keeper_desk() {
    art_enabled || return 0
    local lines=(
        ".---------------------------."
        "|    ____________________   |"
        "|   |  [___]   ~~~~~     |  |"
        "|   |____________________|  |"
        "|    ||                ||   |"
        "'---------------------------'"
        "  ~ 灯台守の机 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_NIGHT}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 机の上（番外編31）
z_desk() {
    art_keeper_desk
    narrate "机の上には、便せんと、ペンと、古い栞だけがある。"
    narrate "ほかの物は、いつのまにか、引き出しの奥へ、しまわれた。"
    pause 0.5
}

# 読み返す束（番外編31）
z_reread() {
    narrate "書き溜めた便せんを、一枚ずつ、読み返す。"
    narrate "同じ海の話ばかりなのに、どの頁も、色が違って見えた。"
    pause 0.5
}

# 届いた返事（番外編31）
z_reply() {
    narrate "補給船が、細い封筒を、ひとつ、置いていった。"
    narrate "封を切る前に、お茶を、一杯、いれなおした。"
    pause 0.5
}

# また春（番外編31）
z_spring_again() {
    narrate "春の海が、また、やさしい色を、取り戻す。"
    narrate "岩のすきまに、小さな花が、ひとつ、遅れて、咲いた。"
    pause 0.5
}

# 灯の点検（番外編31）
z_lamp_check() {
    narrate "今夜も、灯りの点検から、一日の終わりが始まる。"
    narrate "電球を、ひとつ、指で、確かめるように、なでた。"
    pause 0.5
}

# 通り過ぎる船（番外編31）
z_ship_pass() {
    narrate "夕暮れの沖を、一隻の船が、静かに通り過ぎる。"
    narrate "名前は読めない。でも、同じ夜を、行く、仲間だ。"
    pause 0.5
}

# 手を振る（番外編31）
z_wave_hand() {
    narrate "船のデッキで、小さな人影が、手を振った気がした。"
    narrate "こちらも、窓を開けて、大きく、手を振り返す。"
    pause 0.5
}

# 棚のもの（番外編31）
z_shelf() {
    narrate "灯室の隅の棚に、いつのまにか、小さなものが、集まっていた。"
    narrate "忘れられたものも、贈られたものも、同じ高さで、並んでいる。"
    pause 0.6
}

# 最後の頁（番外編31）
z_last_page() {
    narrate "最後の頁に、棚のものの名前を、ひとつずつ、書き写した。"
    narrate "紺の傘。小さなマッチ箱。一行だけの葉書。"
    narrate "古い手帳。ひとつの鍵。擦り切れたカセットテープ。"
    narrate "どれも、誰かの手から、誰かの手へ、静かに、渡ってきたものだ。"
    narrate "誰かを呼ぶ声は、風にほどけても、灯りは、朝まで、消えない。"
    narrate "便せんを、そっと、折りたたむ。宛名は、やはり、書かない。"
    narrate "あなたへ。これで、ひと巡りの手紙は、おしまいです。"
    pause 1.0
}

# 目覚める前の静けさ（番外編32）
sn_cover() {
    narrate "目を覚ます前から、朝が、いつもと違うことに、気づいていた。"
    narrate "音が、ない。車の音も、人の声も、薄い布の向こうに、押しやられている。"
    narrate "これは、ある雪の朝の、ひと朝ぶんの、話。"
    pause 0.6
}

# 音のない朝（番外編32）
sn_silence() {
    narrate "雪の朝は、世界の音量が、ひとつ下がる。"
    narrate "自分の呼吸だけが、やけに近くで、聞こえた。"
    pause 0.5
}

# 雪の朝の窓（番外編32）
art_morning_window() {
    art_enabled || return 0
    local lines=(
        ".-------------."
        "|  _________  |"
        "| |  *   .  | |"
        "| | .  *   *| |"
        "| |*   .  . | |"
        "| |_________| |"
        "| |_________| |"
        "'-------------'"
        "  ~ 雪の朝の窓 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 曇った窓（番外編32）
sn_window() {
    art_morning_window
    narrate "窓ガラスが、内側から、白く曇っている。"
    narrate "指でなぞると、細い線の向こうに、まぶしい白がのぞいた。"
    pause 0.5
}

# 窓枠の雪（番外編32）
sn_sill() {
    narrate "窓の外の枠に、ふかふかの雪が、細長く積もっている。"
    narrate "誰も触れていない白は、まだ、何の跡も、持っていない。"
    pause 0.5
}

# 目覚まし（番外編32）
sn_alarm() {
    narrate "枕元の目覚ましが、いつもの時刻に、鳴りはじめる。"
    narrate "止めたあとの静けさが、いつもより、少しだけ、深かった。"
    pause 0.5
}

# 毛布のぬくもり（番外編32）
sn_blanket() {
    narrate "毛布の中は、まだ、昨夜の温度を、覚えている。"
    narrate "足先だけ出して、外の冷たさを、そっと確かめた。"
    pause 0.5
}

# 床の冷たさ（番外編32）
sn_floor() {
    narrate "素足で踏んだ床が、驚くほど、冷たい。"
    narrate "思わず、爪先立ちで、スリッパを、探した。"
    pause 0.5
}

# やかん（番外編32）
sn_kettle() {
    narrate "やかんを火にかけると、底が、ことことと鳴りはじめる。"
    narrate "待つ時間さえ、今朝は、ゆっくり流れていく。"
    pause 0.5
}

# 湯気（番外編32）
sn_steam() {
    narrate "注ぎ口から、白い湯気が、真っ直ぐに、立ちのぼる。"
    narrate "窓の外の白と、部屋の中の白が、ガラス越しに、向かい合った。"
    pause 0.5
}

# 天気予報（番外編32）
sn_radio() {
    narrate "ラジオが、今朝の、雪の予報を、淡々と読み上げる。"
    narrate "電車の遅れの知らせが、いくつも、続いていく。"
    pause 0.5
}

# カーテンを開ける（番外編32）
sn_curtain() {
    narrate "カーテンを、一気に、開けた。"
    narrate "目の前の景色が、すっかり、別の街に、なっていた。"
    pause 0.6
}

# 白い街（番外編32）
sn_street() {
    narrate "屋根も、電線も、ポストも、同じ白に、そろえられている。"
    narrate "いつもの道が、知らない道の顔で、そこに、あった。"
    pause 0.5
}

# 最初の足跡（番外編32）
sn_footprint() {
    narrate "路地に、最初の足跡が、ひとつ、ついていた。"
    narrate "少し大きめの歩幅は、急ぎ足の、朝の人のものだ。"
    pause 0.5
}

# 雪をかぶった自転車（番外編32）
sn_bike() {
    narrate "停めてあった自転車の、サドルに、丸い雪が、のっている。"
    narrate "ベルを、指で、はじくと、澄んだ音だけが、遠くへ、飛んだ。"
    pause 0.5
}

# 自販機の灯り（番外編32）
sn_vending() {
    narrate "角の自販機だけが、ぼんやり、白い光を、放っている。"
    narrate "光の中を、細かい雪が、ゆっくり、横切っていく。"
    pause 0.5
}

# マフラー（番外編32）
sn_scarf() {
    narrate "玄関で、マフラーを、二重に、巻いた。"
    narrate "鼻先まで埋めると、自分の息の温度が、顔に、戻ってくる。"
    pause 0.5
}

# 片方の手袋（番外編32）
sn_glove() {
    narrate "手袋は、片方しか、見つからなかった。"
    narrate "空いたほうの手は、ポケットの中で、小さな拳に、なっている。"
    pause 0.5
}

# 玄関の戸（番外編32）
sn_door() {
    narrate "戸を開けると、冷たい空気が、まっすぐ、胸に入ってきた。"
    narrate "一歩目の足元が、きゅっ、と、小さく、鳴いた。"
    pause 0.5
}

# 階段の雪（番外編32）
sn_stairs() {
    narrate "外階段に、雪が、うっすら、積もっている。"
    narrate "手すりの冷たさを、確かめながら、一段ずつ、下りた。"
    pause 0.5
}

# 雪かき（番外編32）
sn_shovel() {
    narrate "どこかで、雪かきの、規則正しい音が、している。"
    narrate "ざくっ、ざくっ、と、朝が、少しずつ、削られていく。"
    pause 0.5
}

# ご近所の挨拶（番外編32）
sn_neighbor() {
    narrate "向かいの人が、白い息を吐きながら、手を挙げた。"
    narrate "おはようございます、の声が、雪に、やわらかく吸われた。"
    pause 0.5
}

# ポストの上の雪だるま（番外編32）
art_snow_figure() {
    art_enabled || return 0
    local lines=(
        ".--------------."
        "|     .--.     |"
        "|    ( oo )    |"
        "|   (  --  )   |"
        "|    '-..-'    |"
        "'--------------'"
        "  ~ ちいさな雪だるま ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 小さな雪だるま（番外編32）
sn_snowman() {
    art_snow_figure
    narrate "ポストの上に、手のひらほどの、雪だるまが、いた。"
    narrate "目は、小石、口は、小枝。誰かの、朝いちばんの、いたずらだ。"
    pause 0.5
}

# 枝から落ちる雪（番外編32）
sn_branch() {
    narrate "街路樹の枝から、ふわっ、と、雪の塊が、落ちた。"
    narrate "粉になった白が、陽の光に、きらきら、舞い上がる。"
    pause 0.5
}

# カラス（番外編32）
sn_crow() {
    narrate "電柱の上で、カラスが、一羽、首をすくめている。"
    narrate "黒いものが、白い世界に、ひとつだけ、よく、目立った。"
    pause 0.5
}

# 雀の足跡（番外編32）
sn_sparrow() {
    narrate "ベランダの手すりに、雀の足跡が、点々と、続いている。"
    narrate "小さな足跡は、パンくずの、あったあたりで、止まっていた。"
    pause 0.5
}

# 駅へ向かう道（番外編32）
sn_station() {
    narrate "駅へ向かう人の列が、白い道に、一本の、黒い線を、描く。"
    narrate "誰もが、同じ歩幅で、慎重に、足元だけを、見つめている。"
    pause 0.5
}

# 構内放送（番外編32）
sn_announce() {
    narrate "駅の構内放送が、遅れの、お詫びを、繰り返している。"
    narrate "改札の前に、ため息と、傘の雫が、たまっていく。"
    pause 0.5
}

# 紺の傘（番外編32）
sn_umbrella() {
    narrate "傘立ての中に、見覚えのある、紺の傘が、一本ある。"
    narrate "今朝は、雪が積もるのを、ただ、受け止めている。"
    pause 0.5
}

# ホームの白（番外編32）
sn_platform() {
    narrate "屋根のないホームの端に、雪が、薄く、降り積もる。"
    narrate "白線が、白に、溶けて、境目が、わからなくなっていた。"
    pause 0.5
}

# 白い息（番外編32）
sn_breath() {
    narrate "待つ人たちの口元から、白い息が、ほどけては、消える。"
    narrate "誰かがつぶやいた、寒い、が、列に、静かに、伝わった。"
    pause 0.5
}

# 遅れてきた電車（番外編32）
sn_train() {
    narrate "ようやく、ホームの向こうから、ヘッドライトが、見えた。"
    narrate "雪を巻き上げて入る車体は、思いのほか、やさしく、止まった。"
    pause 0.5
}

# 車窓の白（番外編32）
sn_window_train() {
    narrate "走りだした電車の窓を、白い景色が、流れていく。"
    narrate "畑も、屋根も、川も、同じ静けさで、眠っているようだ。"
    pause 0.5
}

# パン屋の湯気（番外編32）
sn_bakery() {
    narrate "角のパン屋だけは、いつも通りに、開いていた。"
    narrate "戸を引くと、焼きたての匂いが、冷たい頬に、触れた。"
    pause 0.5
}

# 焼きたてのパン（番外編32）
sn_bread() {
    narrate "渡された紙袋が、驚くほど、あたたかい。"
    narrate "両手で抱えて歩くと、懐に、小さな、日だまりが、できた。"
    pause 0.5
}

# 雪道のバス（番外編32）
sn_bus() {
    narrate "チェーンを巻いたバスが、ごとごと、通りを、行く。"
    narrate "窓の内側で、誰かが、曇りを、手袋で、拭いた。"
    pause 0.5
}

# 通学の子どもたち（番外編32）
sn_school() {
    narrate "ランドセルの列が、雪の上を、跳ねるように、進む。"
    narrate "転んだ子が、笑いながら、真っ先に、雪を、かき集めた。"
    pause 0.5
}

# 長靴の音（番外編32）
sn_boots() {
    narrate "長靴が、ざくざく、新しい雪を、踏みしめる。"
    narrate "足跡のかたちは、あっという間に、並んで、模様になる。"
    pause 0.5
}

# マッチ箱（番外編32）
sn_matchbox() {
    narrate "ポケットの底で、小さなマッチ箱が、かたり、と鳴る。"
    narrate "指先で、触れるだけで、ほんのり、温かい気がした。"
    pause 0.5
}

# 雲の切れ間（番外編32）
sn_sun() {
    narrate "雲が、少しだけ、ほどけて、日が差した。"
    narrate "白い街が、一斉に、まぶしさを、取り戻す。"
    pause 0.6
}

# きらめく雪面（番外編32）
sn_glitter() {
    narrate "雪の表面が、細かい光を、いっぱいに、散らしている。"
    narrate "目を細めても、白は、白のまま、あたたかそうに、見えた。"
    pause 0.5
}

# 青い影（番外編32）
sn_shadow() {
    narrate "電柱の影が、雪の上に、青く、長く、伸びる。"
    narrate "白いはずの地面にも、ちゃんと、色が、あるのだと知る。"
    pause 0.5
}

# 軒先のつらら（番外編32）
art_eave_icicle() {
    art_enabled || return 0
    local lines=(
        ".---------------."
        "| ============= |"
        "|  |  |  |  |   |"
        "|  |  |  |  |   |"
        "|  v  |  v  v   |"
        "|     v         |"
        "'---------------'"
        "  ~ 軒先のつらら ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 軒先のつらら（番外編32）
sn_icicle() {
    art_eave_icicle
    narrate "軒先から、透きとおった氷柱が、何本も、下がっている。"
    narrate "先端に、ひとつぶ、光が、とどまっては、落ちていく。"
    pause 0.6
}

# しずくの音（番外編32）
sn_drip() {
    narrate "つららの先から、しずくが、ぽつ、ぽつ、と落ちる。"
    narrate "雪の下で、春の予感のような、小さな音が、鳴った。"
    pause 0.5
}

# 一行だけの葉書（番外編32）
sn_postcard() {
    narrate "郵便受けの底に、雪を避けるように、葉書が、一枚あった。"
    narrate "たった一行の、見慣れた文字が、白い朝に、よく、似合った。"
    pause 0.5
}

# あたたかいお茶（番外編32）
sn_tea() {
    narrate "帰り道に、買った缶の、お茶が、手のひらを、あたためる。"
    narrate "ふたを開けると、白い湯気が、また、空へ、のぼっていった。"
    pause 0.5
}

# 猫の足跡（番外編32）
sn_cat() {
    narrate "塀の上を、小さな足跡が、ひと筋、歩いていた。"
    narrate "途中で、ふっと、途切れているのは、きっと、飛び降りた場所だ。"
    pause 0.5
}

# カイロ（番外編32）
sn_warmer() {
    narrate "ポケットの中の、使い捨てカイロが、じんわり、熱を持つ。"
    narrate "握りしめると、冬の朝が、少しだけ、味方になった。"
    pause 0.5
}

# 鍵の冷たさ（番外編32）
sn_keyring() {
    narrate "玄関の鍵は、金属の冷たさを、指先に、まっすぐ伝える。"
    narrate "鍵穴に差す前に、息で、そっとあたためた。"
    pause 0.5
}

# 雪の朝の終わり（番外編32）
sn_last() {
    narrate "昼が近づくにつれて、街の白は、少しずつ、解けはじめる。"
    narrate "朝いちばんの足跡も、雪だるまも、静かに、小さくなっていく。"
    narrate "それでも、今朝の静けさは、ひとつの音のように、胸に残った。"
    narrate "雪は、音を消して、思い出だけを、そっと、残していく。"
    narrate "窓を閉めると、部屋の中に、湯気と、パンの匂いだけが、残った。"
    narrate "あしたも、きっと、こんなふうに、静かに、朝が来る。"
    narrate "雪の朝は、そうして、ゆっくり、ふつうの朝へ、戻っていった。"
    pause 1.0
}

# からっぽの部屋（番外編33）
mv_cover() {
    narrate "朝の光が、家具のなくなった部屋に、まっすぐ、差しこんでいる。"
    narrate "壁も、床も、こんなに、広かったのかと、今さら、思う。"
    narrate "これは、ある引っ越しの日の、ひと日ぶんの、話。"
    pause 0.6
}

# 積まれた段ボール（番外編33）
art_box_stack() {
    art_enabled || return 0
    local lines=(
        ".-------------."
        "|   _______   |"
        "|  |  ___  |  |"
        "|  | |___| |  |"
        "|  |_______|  |"
        "|  |_______|  |"
        "'-------------'"
        "  ~ 段ボールの山 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 積まれた段ボール（番外編33）
mv_boxes() {
    art_box_stack
    narrate "部屋の隅に、段ボール箱が、背の順に、積み上がっている。"
    narrate "どの箱にも、油性ペンで、中身の名前が、几帳面に、書いてある。"
    pause 0.5
}

# ガムテープ（番外編33）
mv_tape() {
    narrate "ガムテープを引く音が、がらんとした部屋に、よく、響く。"
    narrate "箱の口が、ひとつ閉じるたびに、何かが、確かに、決まっていった。"
    pause 0.5
}

# 新聞紙の包み（番外編33）
mv_newspaper() {
    narrate "湯のみも、小皿も、古い新聞紙に、ひとつずつ、くるまれる。"
    narrate "見出しの日付が、いつの間にか、遠い昔の、日付だった。"
    pause 0.5
}

# いつものマグカップ（番外編33）
mv_cup() {
    narrate "いちばん最後に、洗ったマグカップを、そっと、包んだ。"
    narrate "縁の欠けたところに、指が、自然に、行ってしまう。"
    pause 0.5
}

# 壁の跡（番外編33）
mv_wall() {
    narrate "ポスターを外した壁に、そこだけ、四角く、白い跡が残った。"
    narrate "長く、そこにあったものは、いなくなっても、形を、置いていく。"
    pause 0.5
}

# 壁の釘（番外編33）
mv_nail() {
    narrate "壁に、小さな釘が、一本だけ、刺さったままだった。"
    narrate "何を掛けていたのか、すぐには、思い出せなかった。"
    pause 0.5
}

# 外したカーテン（番外編33）
mv_curtain() {
    narrate "カーテンを外すと、窓が、急に、裸になる。"
    narrate "部屋の外の光が、遠慮なく、床まで、届いた。"
    pause 0.5
}

# カーテンレール（番外編33）
mv_rail() {
    narrate "からっぽになった、カーテンレールが、光の中で、細く、光る。"
    narrate "ここに、毎朝の天気が、掛かっていたのだと、気づく。"
    pause 0.5
}

# 柱の傷（番外編33）
mv_height() {
    narrate "柱の低いところに、鉛筆で引いた、細い線が、並んでいる。"
    narrate "背比べの跡だ。誰の背だったのか、日付だけが、ほほえんでいる。"
    pause 0.5
}

# 光の中の埃（番外編33）
mv_dust() {
    narrate "動かした家具の跡から、細かい埃が、舞い上がる。"
    narrate "光に、さらされて、きらきらと、少しだけ、きれいだった。"
    pause 0.5
}

# 最後の掃除（番外編33）
mv_broom() {
    narrate "ほうきで、隅から、丁寧に、掃いていく。"
    narrate "出てきた、輪ゴムも、ビー玉も、小さな、昔話のかけらだ。"
    pause 0.5
}

# 転がるビー玉（番外編33）
mv_marble() {
    narrate "ビー玉が、ひとつ、床の傾きに、沿って、ゆっくり転がる。"
    narrate "部屋のいちばん低いところで、こつん、と、止まった。"
    pause 0.5
}

# 到着したトラック（番外編33）
art_moving_truck() {
    art_enabled || return 0
    local lines=(
        ".---------------------."
        "|  ________________   |"
        "| |  ___________  |_  |"
        "| | |           | | | |"
        "| |_|___________|_|_| |"
        "|    (O)       (O)    |"
        "'---------------------'"
        "  ~ 引っ越しのトラック ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# トラックの到着（番外編33）
mv_truck() {
    art_moving_truck
    narrate "窓の下に、引っ越しのトラックが、重たい音で、停まった。"
    narrate "エンジンの震えが、床から、足の裏へ、伝わってくる。"
    pause 0.6
}

# 作業の人たち（番外編33）
mv_movers() {
    narrate "作業服の人たちが、手際よく、廊下に、並んだ。"
    narrate "よろしくお願いします、の声が、がらんとした部屋で、弾んだ。"
    pause 0.5
}

# 運び出される箱（番外編33）
mv_carry() {
    narrate "箱が、ひとつ、またひとつと、階段を、下りていく。"
    narrate "足音のリズムだけで、中身の重さが、わかる気がした。"
    pause 0.5
}

# ソファの角度（番外編33）
mv_sofa() {
    narrate "ソファは、玄関の戸の前で、少しだけ、斜めになる。"
    narrate "ぎりぎりで抜けた拍手が、狭い廊下に、小さく、鳴った。"
    pause 0.5
}

# 空になった棚（番外編33）
mv_shelf() {
    narrate "本棚から、最後の一冊が、抜かれた。"
    narrate "背板に、ほんの、うすい、日焼けの線が、残っている。"
    pause 0.5
}

# 本に挟まった栞（番外編33）
mv_bookmark() {
    narrate "段ボールに詰める手前で、本のあいだから、栞が、落ちた。"
    narrate "押し花の、色は、すっかり、褪せていた。"
    pause 0.5
}

# 古い手帳（番外編33）
mv_diary() {
    narrate "引き出しの奥から、擦り切れた、手帳が、出てきた。"
    narrate "開く前に、表紙を、そっと、手のひらで、撫でた。"
    pause 0.5
}

# カセットテープ（番外編33）
mv_tape_cassette() {
    narrate "ラベルの滲んだ、カセットテープが、一本、出てきた。"
    narrate "再生する機械は、もう、箱の底に、しまってしまった。"
    pause 0.5
}

# 転居届（番外編33）
mv_mail() {
    narrate "郵便局の、転居届に、新しい住所を、ひとつずつ、書いた。"
    narrate "知らない町名の字が、自分の字に、まだ、なじまない。"
    pause 0.5
}

# お隣への挨拶（番外編33）
mv_neighbor() {
    narrate "お隣に、小さな菓子折りを、持って、挨拶に行った。"
    narrate "お元気でと言われて、はじめて、別れだと、実感した。"
    pause 0.5
}

# 大家さん（番外編33）
mv_landlord() {
    narrate "大家さんが、廊下の端から、ゆっくり、近づいてくる。"
    narrate "長い間、ありがとうと、頭を下げる、背中が、小さく見えた。"
    pause 0.5
}

# 部屋の確認（番外編33）
mv_inspect() {
    narrate "二人で、部屋を、順番に、見て回る。"
    narrate "傷の場所を、指で、さしながら、静かに、うなずいた。"
    pause 0.5
}

# お昼のおにぎり（番外編33）
mv_lunch() {
    narrate "昼は、玄関の段に、腰かけて、おにぎりを、食べた。"
    narrate "海苔の音が、からっぽの部屋に、ぱりっと、響いた。"
    pause 0.5
}

# 水筒のお茶（番外編33）
mv_tea() {
    narrate "水筒のお茶が、紙コップの中で、ゆらゆら、揺れる。"
    narrate "飲み干すころには、箱のほとんどが、外に、出ていた。"
    pause 0.5
}

# 階段の往復（番外編33）
mv_stair() {
    narrate "何度も、上り下りした階段が、足の裏に、まだ、残っている。"
    narrate "踊り場の窓から、見える空は、今日も、同じ色だった。"
    pause 0.5
}

# 鉢植え（番外編33）
mv_plant() {
    narrate "窓辺の鉢植えは、いちばん最後に、そっと、抱えられる。"
    narrate "葉に触れるたび、昨日の、水の匂いが、した。"
    pause 0.5
}

# 紺の傘（番外編33）
mv_umbrella() {
    narrate "玄関の傘立てに、紺の傘が、一本、残っていた。"
    narrate "持ち主を待つように、傘は、静かに、立っている。"
    pause 0.5
}

# マッチ箱（番外編33）
mv_matchbox() {
    narrate "靴箱の上に、小さなマッチ箱が、ぽつんと、置いてある。"
    narrate "ひと箱ぶんの火は、まだ、そのまま、残っているらしい。"
    pause 0.5
}

# 一行だけの葉書（番外編33）
mv_postcard() {
    narrate "壁に、画鋲で、留めていた葉書を、はずした。"
    narrate "たった一行の、文字は、日に焼けても、読み取れる。"
    pause 0.5
}

# 合鍵（番外編33）
mv_key_spare() {
    narrate "引き出しの、いちばん奥から、合鍵が、もう一本、出てきた。"
    narrate "使わなかった鍵は、使った鍵より、少しだけ、重かった。"
    pause 0.5
}

# がらんどうの部屋（番外編33）
art_bare_room() {
    art_enabled || return 0
    local lines=(
        ".---------------------."
        "|  _________________  |"
        "| |                 | |"
        "| |      .   .      | |"
        "| |                 | |"
        "| |_________________| |"
        "'---------------------'"
        "  ~ がらんどうの部屋 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# がらんどうの響き（番外編33）
mv_empty_room() {
    art_bare_room
    narrate "声を出すと、からっぽの部屋が、少しだけ、返事をする。"
    narrate "壁も、床も、天井も、今日は、ちゃんと、聞いていてくれた。"
    pause 0.6
}

# 最後の窓（番外編33）
mv_window_last() {
    narrate "窓を、全部、閉めて、錠を、ひとつずつ、確かめる。"
    narrate "外の風の音が、ふっと、遠ざかった。"
    pause 0.5
}

# 電気を消す（番外編33）
mv_light() {
    narrate "スイッチを、ぱちん、と、落とす。"
    narrate "暗くなっても、窓の光で、部屋の形は、ちゃんと、見えた。"
    pause 0.5
}

# ガスの元栓（番外編33）
mv_gas() {
    narrate "ガスの元栓を、閉めて、ブレーカーを、ゆっくり、落とす。"
    narrate "ひとつずつ、暮らしの音が、静かに、止まっていく。"
    pause 0.5
}

# 最後の靴（番外編33）
mv_shoes() {
    narrate "玄関で、靴を、履いたあと、振り返って、一礼した。"
    narrate "誰に、というわけでもなく、ただ、そうしたかった。"
    pause 0.5
}

# 戸が閉まる音（番外編33）
mv_door() {
    narrate "戸を、静かに、閉めた。"
    narrate "かちゃり、という音が、思ったより、軽く、胸の底で、響いた。"
    pause 0.6
}

# 鍵を返す（番外編33）
mv_key_return() {
    narrate "大家さんの手のひらに、鍵を、ひとつ、返す。"
    narrate "金属の音が、重ならずに、ことり、と、落ちた。"
    pause 0.5
}

# 名札を外す（番外編33）
mv_mailbox() {
    narrate "郵便受けの名札を、そっと、抜き取った。"
    narrate "そこに、何も書かれていない、白い窓だけが、残った。"
    pause 0.5
}

# 走りだすトラック（番外編33）
mv_truck_go() {
    narrate "荷台の扉が、下ろされて、トラックが、ゆっくり、動きだす。"
    narrate "角を曲がるまで、後ろ姿を、最後まで、見送った。"
    pause 0.5
}

# 歩く道（番外編33）
mv_walk() {
    narrate "荷物を、少しだけ、手に持って、駅まで、歩く。"
    narrate "いつもの商店街が、今日は、知らない顔を、していた。"
    pause 0.5
}

# 振り返る（番外編33）
mv_look_back() {
    narrate "坂の途中で、一度だけ、立ち止まって、振り返った。"
    narrate "あの窓は、昼の光を、反射して、もう、誰の窓でも、なかった。"
    pause 0.5
}

# 電車の窓（番外編33）
mv_train() {
    narrate "電車の窓に、流れていく街並みが、少しずつ、遠くなる。"
    narrate "大きな荷物を、膝に抱えて、そっと、息を吐いた。"
    pause 0.5
}

# 新しい町（番外編33）
mv_new_town() {
    narrate "降り立った駅の、空気の匂いが、いつもと、少し違う。"
    narrate "看板の字も、人の歩き方も、全部が、新しい。"
    pause 0.5
}

# 新しい玄関（番外編33）
mv_new_door() {
    narrate "新しい部屋の鍵を、ゆっくり、回す。"
    narrate "戸が開いた瞬間、知らない、木の匂いが、迎えてくれた。"
    pause 0.5
}

# 最初に開ける箱（番外編33）
mv_first_box() {
    narrate "最初に開ける箱は、いつも、同じと、決めている。"
    narrate "ほんの、小さな箱で、中身は、あの、六つのものだけだ。"
    pause 0.5
}

# 新しい台所のやかん（番外編33）
mv_kettle_new() {
    narrate "新しい台所で、やかんに、水を入れて、火にかける。"
    narrate "湯の沸く音は、どこへ行っても、同じ声で、話しかけてくる。"
    pause 0.5
}

# ひと日の終わり（番外編33）
mv_last() {
    narrate "窓際に、紺の傘を、立てかけた。"
    narrate "棚の上に、小さなマッチ箱と、一行だけの葉書を、並べる。"
    narrate "古い手帳を、開き、ひとつの鍵と、カセットテープを、そっと、そばに置いた。"
    narrate "どれも、引っ越しの箱の底で、静かに、時間を、待っていたものたちだ。"
    narrate "知らない町の窓に、夕方の灯りが、ひとつ、ふたつと、ともっていく。"
    narrate "新しい部屋は、まだ、他人の顔をしている。でも、もうすぐ、自分の部屋になる。"
    narrate "引っ越しの日は、そうして、静かに、終わっていった。"
    pause 1.0
}

# 放課後のはじまり（番外編34）
cr_cover() {
    narrate "終業のチャイムが、校舎のすみずみに、ゆっくりと、ほどけていく。"
    narrate "さっきまでのざわめきが、廊下の向こうへ、遠ざかっていった。"
    narrate "これは、ある学期の、放課後の教室の、話。"
    pause 0.6
}

# チャイムの余韻（番外編34）
cr_bell() {
    narrate "チャイムの最後の一音が、天井の隅に、しばらく、残っている。"
    narrate "それが消えると、教室は、急に、広くなった。"
    pause 0.5
}

# 帰っていく足音（番外編34）
cr_footsteps() {
    narrate "廊下を、いくつもの足音が、ばらばらに、通りすぎていく。"
    narrate "やがて、数えられるほどに、まばらになった。"
    pause 0.5
}

# 斜めの光（番外編34）
cr_slant() {
    narrate "午後の光が、窓から、斜めに、床へ届いている。"
    narrate "机の脚の影が、長い縞になって、並んでいた。"
    pause 0.5
}

# 放課後の斜めの光（番外編34）
art_afterschool_light() {
    art_enabled || return 0
    local lines=(
        ".----------------."
        "|   /  /  /  /   |"
        "|  /  /  /  /    |"
        "| /  /  /  /  .  |"
        "| _._._._._._._. |"
        "'----------------'"
        "  ~ 斜めの光 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 舞う白墨の粉（番外編34）
cr_chalk_dust() {
    art_afterschool_light
    narrate "光の筋の中を、白墨の粉が、ゆっくりと、漂っている。"
    narrate "息をひそめると、粉の動きまで、見えるようだった。"
    pause 0.5
}

# 黒板の消し残し（番外編34）
cr_board_remains() {
    narrate "黒板には、消し残した式の端が、薄く、残っている。"
    narrate "誰かの字の癖だけが、白い跡になって、読み取れた。"
    pause 0.5
}

# 黒板消し（番外編34）
cr_eraser() {
    narrate "黒板消しが、溝の上に、斜めに、置かれている。"
    narrate "粉をたっぷり含んだ布は、触れると、柔らかく、沈んだ。"
    pause 0.5
}

# 短いチョーク（番外編34）
cr_chalk_stub() {
    narrate "粉受けに、親指ほどの、短いチョークが、転がっている。"
    narrate "使い切る一歩手前の、まぶしい白さだった。"
    pause 0.5
}

# 机の上の椅子（番外編34）
cr_chairs() {
    narrate "掃除のために、椅子が、机の上に、逆さに載せられている。"
    narrate "四本の脚が、小さな林のように、並んでいた。"
    pause 0.5
}

# ずれた机の列（番外編34）
cr_desk_rows() {
    narrate "机の列は、少しずつ、前後に、ずれている。"
    narrate "整えきれなかった、ひと日の名残だった。"
    pause 0.5
}

# 忘れ物の筆箱（番外編34）
cr_pencil_case() {
    narrate "窓際の机の中に、筆箱が、ひとつ、残っている。"
    narrate "ファスナーが、半分ほど、開いたままだった。"
    pause 0.5
}

# 筆箱の中身（番外編34）
cr_case_inside() {
    narrate "のぞくと、短くなった鉛筆と、角の丸い消しゴムが入っている。"
    narrate "持ち主の、几帳面な削り方が、見て取れた。"
    pause 0.5
}

# 当番表の板（番外編34）
art_duty_board() {
    art_enabled || return 0
    local lines=(
        ".------------------------."
        "| | 日直 | 黒板 |  窓  | |"
        "| | [A]  | [B]  | [C]  | |"
        "| | [D]  | [E]  | [F]  | |"
        "'------------------------'"
        "  ~ 当番表 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 当番表（番外編34）
cr_roster() {
    art_duty_board
    narrate "後ろの壁に、当番表の板が、掛かっている。"
    narrate "名前の札が、日直、黒板、窓、と、順に並んでいる。"
    pause 0.5
}

# 札のずれ（番外編34）
cr_roster_flip() {
    narrate "札は、一週間ごとに、ひとつずつ、ずらされていく。"
    narrate "今週は、窓の欄に、新しい札が、かかっていた。"
    pause 0.5
}

# 遠くの吹奏楽（番外編34）
cr_band_far() {
    narrate "校舎のどこかから、金管の音が、薄く、流れてくる。"
    narrate "どの楽器かも分からないまま、耳が、そちらへ向いた。"
    pause 0.5
}

# 音階の練習（番外編34）
cr_band_scale() {
    narrate "同じ音階が、何度も、上って、下りていく。"
    narrate "つまずく場所は、毎回、同じところだった。"
    pause 0.5
}

# 少し開いた窓（番外編34）
cr_window_ajar() {
    narrate "窓がひとつ、指の幅ほど、開いたままになっている。"
    narrate "そこから、外の匂いが、細く、入りこんでいた。"
    pause 0.5
}

# カーテンのふくらみ（番外編34）
cr_curtain() {
    narrate "風が通ると、カーテンが、ふくらんで、また、しぼむ。"
    narrate "息をしているみたいだ、と、思った。"
    pause 0.5
}

# 校庭の声（番外編34）
cr_playground() {
    narrate "校庭から、部活の掛け声が、遠く、重なって聞こえる。"
    narrate "教室の静けさが、かえって、くっきりした。"
    pause 0.5
}

# 窓の外の花びら（番外編34）
cr_petal() {
    narrate "窓の外で、散り残った桜の花びらが、一枚、小さく、渦を巻いた。"
    narrate "春の学期の、いちばん最初の放課後だった。"
    pause 0.5
}

# 黒板の上の時計（番外編34）
art_wall_clock() {
    art_enabled || return 0
    local lines=(
        ".----------------."
        "|   _.-12-._     |"
        "|  (    |    )   |"
        "| 9(    +--   )3 |"
        "|  (         )   |"
        "|   '-._6_.-'    |"
        "'----------------'"
        "  ~ 壁の時計 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SHADOW}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 壁の時計（番外編34）
cr_clock() {
    art_wall_clock
    narrate "黒板の上の時計が、四時を、少し過ぎている。"
    narrate "針の音だけが、教室の、いちばん確かな音だった。"
    pause 0.5
}

# 秒針（番外編34）
cr_second_hand() {
    narrate "秒針は、一周するたびに、わずかに、ためらうように見える。"
    narrate "見つめているうちに、数える気が、なくなっていった。"
    pause 0.5
}

# 雨の窓（番外編34）
cr_rain() {
    narrate "梅雨に入って、窓ガラスに、細かい雨粒が、つきはじめた。"
    narrate "教室の光は、薄い灰色に、変わっている。"
    pause 0.5
}

# 傘立て（番外編34）
cr_umbrella_stand() {
    narrate "入口の傘立てに、色とりどりの傘が、押しこまれている。"
    narrate "どれが誰のものか、持ち主だけが、知っている。"
    pause 0.5
}

# 湿ったチョーク（番外編34）
cr_wet_chalk() {
    narrate "湿気で、チョークが、いつもより、重く、書き味が鈍い。"
    narrate "黒板の文字が、少し、太って見えた。"
    pause 0.5
}

# 席替えのあと（番外編34）
cr_seat_change() {
    narrate "席替えのたびに、机の隅の、小さな貼り紙は、貼り替えられる。"
    narrate "剥がし残した、糊の四角だけが、前の席の名残だった。"
    pause 0.5
}

# 天板の星（番外編34）
cr_desk_star() {
    narrate "天板に、鉛筆で、小さな星が、ひとつ、描かれている。"
    narrate "消そうとして、消しきれなかった、薄い線だった。"
    pause 0.5
}

# 掲示板（番外編34）
cr_bulletin() {
    narrate "掲示板に、行事の予定が、色画用紙で、貼られている。"
    narrate "角の画鋲が、ひとつ、取れかけていた。"
    pause 0.5
}

# 窓辺の花瓶（番外編34）
cr_vase() {
    narrate "窓辺の小さな花瓶に、紫陽花が、一輪、挿してある。"
    narrate "水が、先週より、少し、減っていた。"
    pause 0.5
}

# 落とし物の箱（番外編34）
cr_lost_found() {
    narrate "教卓の脇の箱に、片方だけの靴下や、ハンカチが、入っている。"
    narrate "持ち主を待つものたちは、みんな、静かだった。"
    pause 0.5
}

# 筆箱のゆくえ（番外編34）
cr_case_gone() {
    narrate "翌朝、窓際の机を見ると、あの筆箱は、もう、なかった。"
    narrate "ちゃんと、持ち主の手に、戻ったらしい。"
    pause 0.5
}

# 夏の熱（番外編34）
cr_summer_heat() {
    narrate "七月の午後は、教室の空気ごと、あたためている。"
    narrate "机の天板が、ほんのり、日向の温度をしていた。"
    pause 0.5
}

# 扇風機（番外編34）
cr_fan() {
    narrate "後ろの扇風機が、首を振りながら、貼り紙を、はためかせる。"
    narrate "紙の角が、そのたびに、ぱたぱたと、鳴った。"
    pause 0.5
}

# 蝉の声（番外編34）
cr_cicada() {
    narrate "窓の外の木で、蝉が、一斉に、鳴きはじめた。"
    narrate "吹奏楽の音が、その向こうで、細く、重なっている。"
    pause 0.5
}

# 鍵の束（番外編34）
art_key_ring() {
    art_enabled || return 0
    local lines=(
        ".---------------------."
        "|   .--.              |"
        "|  ( () )-----.       |"
        "|   '--'  o==-+-+     |"
        "|         o==-+-+     |"
        "|         o==-+       |"
        "'---------------------'"
        "  ~ 用務員さんの鍵 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 用務員さんの鍵（番外編34）
cr_caretaker_keys() {
    art_key_ring
    narrate "廊下のほうから、じゃらり、と、鍵の束の音が、近づいてくる。"
    narrate "用務員さんの、決まった時刻の、見回りだった。"
    pause 0.5
}

# 見回り（番外編34）
cr_caretaker_nod() {
    narrate "用務員さんは、戸口で、ひと目だけ、教室を見渡す。"
    narrate "異常なし、とでも言うように、軽く、うなずいて、去っていった。"
    pause 0.5
}

# 夏休みまでの日数（番外編34）
cr_countdown() {
    narrate "黒板の隅に、夏休みまでの日数が、小さく、書かれている。"
    narrate "数字は、日ごとに、ひとつずつ、削られていく。"
    pause 0.5
}

# 大掃除（番外編34）
cr_big_clean() {
    narrate "終業式の前日、机が、すべて、後ろに寄せられた。"
    narrate "空いた床に、窓の形の光が、大きく、広がった。"
    pause 0.5
}

# ロッカーの戸（番外編34）
cr_lockers() {
    narrate "ロッカーの戸が、並んで、半開きになっている。"
    narrate "持ち帰った荷物の分だけ、教室が、軽くなった。"
    pause 0.5
}

# 秋の光（番外編34）
cr_autumn_light() {
    narrate "九月の光は、夏より、ずっと低く、深く、差しこんでくる。"
    narrate "床に伸びる机の影が、ひと回り、長くなった。"
    pause 0.5
}

# 曲になる音（番外編34）
cr_band_piece() {
    narrate "遠くの吹奏楽が、音階から、ひとつの曲に、変わっている。"
    narrate "つまずいていた場所を、今日は、そっと、越えていった。"
    pause 0.5
}

# 窓の外の葉（番外編34）
cr_leaves() {
    narrate "窓の外の木の葉が、端のほうから、色を変えはじめている。"
    narrate "風が吹くたび、赤と緑が、入れ替わるように、揺れた。"
    pause 0.5
}

# 冷たい窓枠（番外編34）
cr_cold_frame() {
    narrate "窓を閉めようとすると、枠が、ひんやりと、指に冷たい。"
    narrate "あの、少し開いていた窓も、ようやく、閉じる季節になった。"
    pause 0.5
}

# 当番表のひと巡り（番外編34）
cr_roster_round() {
    narrate "当番表の札は、学期のあいだに、ぐるりと、ひと巡りした。"
    narrate "最初の札が、また、先頭に、戻ってきている。"
    pause 0.5
}

# 早くなる夕暮れ（番外編34）
cr_early_dusk() {
    narrate "時計は、同じ四時を指していても、窓は、もう、夕方の色をしている。"
    narrate "季節が、針より先に、動いていた。"
    pause 0.5
}

# 学期の終わりの一行（番外編34）
cr_term_end() {
    narrate "終業式の日、黒板の隅に、先生の、短い一行が、書かれていた。"
    narrate "それは、消されずに、そのまま、残されている。"
    pause 0.5
}

# 降りてくる粉（番外編34）
cr_dust_settle() {
    narrate "斜めの光の中の粉は、さっきより、ずっと、ゆっくり、降りている。"
    narrate "一日の終わりの重さが、そこにも、あった。"
    pause 0.5
}

# 最後の和音（番外編34）
cr_band_end() {
    narrate "遠くの金管が、最後の和音を、長く、伸ばして、やんだ。"
    narrate "音が消えたあとに、教室の静けさが、そっと、戻ってくる。"
    pause 0.5
}

# 近づく鍵の音（番外編34）
cr_keys_near() {
    narrate "じゃらり、と、鍵の束が、廊下で、鳴った。"
    narrate "戸口の影が、ゆっくり、教室の中へ、伸びてくる。"
    pause 0.5
}

# 戸が閉まるまで（番外編34）
cr_last() {
    narrate "用務員さんが、窓の鍵を、ひとつずつ、確かめていく。"
    narrate "少し開いていた窓は、とうに、閉まっている。"
    narrate "黒板には、薄い白墨の跡が、まだ、淡く、残っている。"
    narrate "逆さの椅子の脚も、当番表の札も、壁の時計も、そのままだ。"
    narrate "鍵の束が、一度だけ、澄んだ音を、立てた。"
    narrate "戸が静かに閉まり、斜めの光だけが、誰もいない教室に、残った。"
    narrate "放課後の教室は、そうして、また、次の朝を、待つ。"
    pause 1.0
}

# 閉館までの時間（番外編35）
lb_cover() {
    narrate "閉館まで、あと一時間。図書館には、頁をめくる音だけが、残っている。"
    narrate "窓の外は、すっかり、夜の色だ。"
    narrate "これは、ある雨の夜の、図書館の、閉館までの、話。"
    pause 0.6
}

# 夜の入口（番外編35）
lb_entrance() {
    narrate "自動ドアが、ひと呼吸おいて、静かに、開く。"
    narrate "外の冷たい空気が、館内の温度に、すぐ、溶けていった。"
    pause 0.5
}

# 絨毯の静けさ（番外編35）
lb_carpet() {
    narrate "厚い絨毯が、足音を、すっかり、吸いこんでいる。"
    narrate "歩いても、自分の影だけが、ついてくるようだった。"
    pause 0.5
}

# 静けさの音（番外編35）
lb_hush() {
    narrate "静けさにも、音がある。空調の低い唸りと、遠くの、紙の擦れる音。"
    narrate "耳が慣れるまで、少し、時間がかかった。"
    pause 0.5
}

# 閲覧机の灯り（番外編35）
art_reading_lamp() {
    art_enabled || return 0
    local lines=(
        ".---------------."
        "|   .-------.   |"
        "|  (_________)  |"
        "|      | |      |"
        "|   ___|_|___   |"
        "|  [_________]  |"
        "'---------------'"
        "  ~ 机の灯り ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_GOLD}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 机に残った灯り（番外編35）
lb_lamp() {
    art_reading_lamp
    narrate "閲覧机の上に、緑の笠の灯りが、ひとつ、つけたままになっている。"
    narrate "座っていた人の姿は、もう、見えない。"
    pause 0.5
}

# 引かれたままの椅子（番外編35）
lb_chair_pulled() {
    narrate "椅子は、立ち上がった形のまま、少し、後ろへ引かれている。"
    narrate "ついさっきまで、誰かがいた、温度が、座面に残っていた。"
    pause 0.5
}

# 返却口（番外編35）
lb_return_chute() {
    narrate "壁の返却口が、かたん、と、小さく、鳴った。"
    narrate "誰かが、本を、一冊、返していったらしい。"
    pause 0.5
}

# 返却の台車（番外編35）
lb_return_cart() {
    narrate "台車の上に、返された本が、背を揃えて、積まれていく。"
    narrate "高さの違う背表紙が、小さな街の屋根のように、並んでいた。"
    pause 0.5
}

# カウンターのスタンプ台（番外編35）
art_stamp_pad() {
    art_enabled || return 0
    local lines=(
        ".--------------."
        "|    .---.     |"
        "|    | o |     |"
        "|   _|___|_    |"
        "|  [#######]   |"
        "|  [_______]   |"
        "'--------------'"
        "  ~ スタンプ台 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SUNSET}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# スタンプ台（番外編35）
lb_stamp_pad() {
    art_stamp_pad
    narrate "貸出カウンターに、スタンプ台が、蓋を開けたまま、置いてある。"
    narrate "朱色が、少し、乾きかけていた。"
    pause 0.5
}

# 日付の判（番外編35）
lb_date_stamp() {
    narrate "判を押すと、返却期限の日付が、紙に、にじむように、並ぶ。"
    narrate "押す手の重みで、文字の濃さが、毎回、少しずつ、違った。"
    pause 0.5
}

# 背表紙の列（番外編35）
lb_spines() {
    narrate "書架の間に入ると、背表紙の色が、静かに、両側から、迫ってくる。"
    narrate "どの本も、自分の場所を、知っているような顔をしていた。"
    pause 0.5
}

# 書架の梯子とレール（番外編35）
art_ladder_rail() {
    art_enabled || return 0
    local lines=(
        ".------------------------."
        "|  ==========o========== |"
        "|       ||------||       |"
        "|       ||------||       |"
        "|       ||------||       |"
        "|  ==========o========== |"
        "'------------------------'"
        "  ~ 梯子のレール ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_SKY}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 梯子のレール（番外編35）
lb_ladder_rail() {
    art_ladder_rail
    narrate "高い書架に沿って、梯子の金属のレールが、横に、伸びている。"
    narrate "梯子は、いちばん端に、寄せられて、休んでいた。"
    pause 0.5
}

# すり減った段（番外編35）
lb_ladder_step() {
    narrate "梯子の段は、何人もの足で、中央だけ、すり減って、光っている。"
    narrate "その光り方が、この場所の、長い年月を、物語っていた。"
    pause 0.5
}

# 天窓（番外編35）
lb_skylight() {
    narrate "吹き抜けの天窓の向こうは、真っ暗な、夜の空だ。"
    narrate "星は、見えない。ただ、雲の厚みだけが、ぼんやり、わかる。"
    pause 0.5
}

# 雨の天窓（番外編35）
art_skylight_rain() {
    art_enabled || return 0
    local lines=(
        ".---------------------."
        "| +-----------------+ |"
        "| |  '   .   '    . | |"
        "| | .   '    .   '  | |"
        "| |  .    '   .    '| |"
        "| +-----------------+ |"
        "'---------------------'"
        "  ~ 天窓の雨 ~"
    )
    echo ""
    for line in "${lines[@]}"; do
        echo -e "  ${C_TEAR}${line}${C_RESET}"
        sleep 0.05
    done
    echo ""
}

# 天窓の雨（番外編35）
lb_rain() {
    art_skylight_rain
    narrate "天窓に、雨が、ぱらぱらと、当たりはじめた。"
    narrate "屋根の上の音は、館内の静けさを、かえって、深くした。"
    pause 0.5
}

# 伝う雫（番外編35）
lb_drops() {
    narrate "ガラスを伝う雫が、天窓の枠で、いくつも、合流していく。"
    narrate "街灯の光を、細い線に、引き伸ばしながら。"
    pause 0.5
}

# 返された本（番外編35）
lb_returned_book() {
    narrate "台車の本を、一冊ずつ、確かめていく。"
    narrate "表紙を開くたびに、紙の匂いが、ふわり、と、立った。"
    pause 0.5
}

# 挟まれたメモ（番外編35）
lb_note() {
    narrate "ある一冊の、中ほどから、小さなメモが、すべり落ちた。"
    narrate "二つに折られた、淡い方眼紙だった。"
    pause 0.5
}

# メモの文字（番外編35）
lb_note_text() {
    narrate "短い鉛筆の字で、続きは、また来週、とだけ、書かれている。"
    narrate "読まれるつもりのなかった言葉が、そこに、静かにあった。"
    pause 0.5
}

# メモを戻す（番外編35）
lb_note_back() {
    narrate "メモは、元の頁に、そっと、挟み直された。"
    narrate "次にその本を開く人が、同じ場所で、立ち止まるように。"
    pause 0.5
}

# 奥の席の人（番外編35）
lb_patron() {
    narrate "奥の席に、ひとり、まだ、本を読んでいる人がいる。"
    narrate "背中を丸めて、頁の中へ、すっかり、沈んでいた。"
    pause 0.5
}

# 頁をめくる音（番外編35）
lb_page_turn() {
    narrate "頁をめくる音が、一定の間をおいて、聞こえてくる。"
    narrate "その間隔が、時計の代わりに、なっていた。"
    pause 0.5
}

# 閉館十五分前（番外編35）
lb_closing_clock() {
    narrate "壁の時計は、閉館の十五分前を、指している。"
    narrate "針の影が、白い壁に、うっすら、重なっていた。"
    pause 0.5
}

# 閉館の放送（番外編35）
lb_announce() {
    narrate "放送が、閉館の時刻を、低い声で、静かに、告げる。"
    narrate "いつも同じ調子の言葉なのに、夜は、少し、やさしく聞こえた。"
    pause 0.5
}

# カウンターの内側（番外編35）
lb_counter() {
    narrate "カウンターの内側で、貸出の記録が、きちんと、閉じられていく。"
    narrate "鉛筆の先が、帳面の上で、小さく、音を立てた。"
    pause 0.5
}

# 児童書の踏み台（番外編35）
lb_step_stool() {
    narrate "児童書の棚の前に、小さな踏み台が、ぽつんと、置かれている。"
    narrate "低い棚の、いちばん下の本だけが、少し、斜めに、傾いていた。"
    pause 0.5
}

# 地球儀（番外編35）
lb_globe() {
    narrate "閲覧室の隅の地球儀に、天窓の薄明かりが、かすかに、映っている。"
    narrate "青い海の上を、雨の影が、ゆっくり、横切った。"
    pause 0.5
}

# 新聞架（番外編35）
lb_paper_rack() {
    narrate "新聞架の木の棒に、今日の朝刊が、きれいに、折りたたまれて掛かっている。"
    narrate "どの頁も、一日ぶんの、世の中を、静かに、抱えていた。"
    pause 0.5
}

# 大きな辞典（番外編35）
lb_dictionary() {
    narrate "台の上の、厚い辞典は、開かれたまま、重しの下に、置かれている。"
    narrate "ある一語の頁で、紙が、わずかに、波打っていた。"
    pause 0.5
}

# 目録の引き出し（番外編35）
lb_card_drawer() {
    narrate "古い目録の引き出しが、ひとつだけ、少し、開いている。"
    narrate "指で押し戻すと、木の滑る音が、奥まで、続いていった。"
    pause 0.5
}

# 暖房の音（番外編35）
lb_heater() {
    narrate "足もとの暖房が、ことり、と、小さく、鳴った。"
    narrate "古い建物の、鼓動のような、音だった。"
    pause 0.5
}

# 濡れた外套（番外編35）
lb_wet_coat() {
    narrate "椅子の背に、濡れたコートが、掛けられている。"
    narrate "肩のあたりから、雨の匂いが、かすかに、立ちのぼっていた。"
    pause 0.5
}

# 栞の紐（番外編35）
lb_bookmark_cord() {
    narrate "分厚い本の栞紐が、頁のあいだから、長く、垂れている。"
    narrate "どこまで読んだかを、紐だけが、覚えていた。"
    pause 0.5
}

# 棚へ戻す（番外編35）
lb_reshelving() {
    narrate "返された本を、元の棚に、ひとつずつ、戻していく。"
    narrate "背と背のあいだに、指の入る隙間が、ちょうど、空いていた。"
    pause 0.5
}

# 棚の隙間（番外編35）
lb_shelf_gap() {
    narrate "借りられていった本のぶんだけ、棚に、細い隙間が、できている。"
    narrate "その隙間は、いつか戻る本の、居場所だった。"
    pause 0.5
}

# 照明のスイッチ（番外編35）
lb_switch_panel() {
    narrate "壁の照明のスイッチが、ずらりと、並んでいる。"
    narrate "それぞれに貼られた小さな札が、区画の名前を、教えていた。"
    pause 0.5
}

# 最初の消灯（番外編35）
lb_first_off() {
    narrate "最初に、児童書の区画の灯りが、ぱちり、と、消えた。"
    narrate "闇の縁が、絨毯の上を、すこしだけ、広がった。"
    pause 0.5
}

# 二つ目の消灯（番外編35）
lb_second_off() {
    narrate "雑誌の棚の灯りも、続けて、落ちる。"
    narrate "残った明かりが、いっそう、あたたかく、見えた。"
    pause 0.5
}

# 最後の利用者（番外編35）
lb_last_patron() {
    narrate "奥の席の人が、ようやく、本を閉じた。"
    narrate "表紙を、一度、撫でてから、静かに、立ち上がる。"
    pause 0.5
}

# 小さな会釈（番外編35）
lb_nod() {
    narrate "その人は、帰り際に、カウンターへ、小さく、頭を下げた。"
    narrate "返された会釈は、言葉より、ずっと、短くて、確かだった。"
    pause 0.5
}

# 借りていく本（番外編35）
lb_borrow() {
    narrate "その人の腕には、本が、二冊、抱えられている。"
    narrate "貸出の判が、押される音が、夜の館内に、ことり、と、響いた。"
    pause 0.5
}

# 出ていく背中（番外編35）
lb_door_out() {
    narrate "自動ドアが、開き、雨の音が、いっとき、流れこんだ。"
    narrate "閉まると、また、館内は、静けさに、満たされた。"
    pause 0.5
}

# 机の灯りを消す（番外編35）
lb_lamp_off() {
    narrate "閲覧机の、緑の笠の灯りに、手が、伸びる。"
    narrate "かちり、と、小さく、スイッチが、鳴った。"
    pause 0.5
}

# 灯りのあと（番外編35）
lb_after_lamp() {
    narrate "灯りが消えたあとも、机の上には、丸いぬくもりの跡が、ある気がした。"
    narrate "目が、闇に、少しずつ、慣れていく。"
    pause 0.5
}

# 書架の消灯（番外編35）
lb_shelves_off() {
    narrate "奥の書架の灯りが、一列ずつ、順番に、消えていく。"
    narrate "背表紙の色が、ひとつずつ、夜に、溶けていった。"
    pause 0.5
}

# 闇の梯子（番外編35）
lb_dark_ladder() {
    narrate "闇の中で、梯子のレールだけが、天窓の光を、細く、返している。"
    narrate "さっきまで休んでいた梯子は、そのまま、眠りについた。"
    pause 0.5
}

# 弱まる雨（番外編35）
lb_rain_soft() {
    narrate "天窓の雨が、いつのまにか、細く、静かになっていた。"
    narrate "最後の雫が、ガラスの端で、ためらい、そして、落ちた。"
    pause 0.5
}

# 最後の見回り（番外編35）
lb_flashlight() {
    narrate "懐中電灯の丸い光が、書架の間を、ゆっくり、なぞっていく。"
    narrate "光の通ったあとに、本の影が、ひとつずつ、立ち上がった。"
    pause 0.5
}

# 非常口の灯り（番外編35）
lb_exit_sign() {
    narrate "最後に残るのは、非常口の、小さな、緑の灯りだけだ。"
    narrate "それは、夜の図書館の、小さな見張り番のようだった。"
    pause 0.5
}

# 最後の灯り（番外編35）
lb_last() {
    narrate "最後の灯りが、ぱちり、と、落ちた。"
    narrate "返却口には、さっき返された本の、かすかな気配が、残っている。"
    narrate "挟まれたメモは、元の頁で、次の誰かを、静かに、待っている。"
    narrate "天窓の向こうで、雨雲が、ほんの少し、切れた。"
    narrate "絨毯の上に、淡い月明かりが、細く、四角く、置かれる。"
    narrate "書架の本たちは、暗闇の中で、それぞれの頁を、閉じたまま、呼吸している。"
    narrate "夜の図書館は、そうして、朝の最初の足音を、待つ。"
    pause 1.0
}

# ===== タイトル画面 =====

show_title() {
    if [[ "$g_quiet" == true ]]; then
        return 0
    fi
    clear
    echo ""
    echo ""
    pause 0.5

    echo -e "${C_GOLD}"
    cat <<EOF
  ╔══════════════════════════════════════════════════════════╗
  ║                                                          ║
  ║    東  京  ラ  ブ  ス  ト  ー  リ  ー                    ║
  ║                                                          ║
  ║              〜 カンチ！カンチ！カンチ！ 〜               ║
  ║                                                          ║
  ║                      version  ${VERSION}                       ║
  ╚══════════════════════════════════════════════════════════╝
EOF
    echo -e "${C_RESET}"
    echo ""

    typewriter "          1991年、東京。あの夏の物語が、今蘇る。" 0.05 "$C_NARR"
    echo ""
    pause 0.8
    typewriter "          愛することの眩しさ。傷つくことの美しさ。" 0.05 "$C_SAKURA"
    echo ""
    pause 1.0
    echo -e "          ${C_RIKA}赤名リカ${C_RESET}  と  ${C_KANCHI}永尾完治（カンチ）${C_RESET}"
    echo ""
    pause 1.0
    heart_animation 3
    pause 0.5
}

# ===== シーン1: 出会い =====

scene_1() {
    chapter_title "【第1話】 出会い — 東京の街で"

    narrate "1991年8月。東京・新宿。夕暮れの熱気が、まだ街に漂っていた。"
    pause 0.5
    narrate "赤名リカは、この街に転勤してきたばかりだった。"
    pause 0.8
    beat_rain_washed_street
    beat_city_sounds
    beat_city_pace
    beat_escalator_side
    beat_card_case
    beat_commuter_pass

    kanchi_says "あの…すみません、この辺に喫茶店はありますか？"
    pause 0.5
    rika_says "えっ？ あ、あるよ！あそこの角を曲がって！"
    pause 0.5
    kanchi_says "ありがとうございます。えっと…もしかして、こっちに来たばかりですか？"
    pause 0.5
    rika_says "なんでわかるの！？"
    pause 0.5
    kanchi_says "なんとなく…雰囲気が、東京っぽくないっていうか。"
    pause 0.8

    narrate "リカはカンチを見た瞬間、胸の奥で何かが弾けた。"
    narrate "それは理屈じゃない。ただの、直感だった。"
    pause 0.5

    rika_says "ねえ、お名前は？"
    pause 0.5
    kanchi_says "永尾…永尾完治といいます。"
    pause 0.5
    beat_cafe_hesitation
    rika_says "カンチ！ カンチって呼んでいい？"
    pause 0.5
    kanchi_says "え…まあ、いいですけど。"
    pause 0.8
    beat_kanchi_nickname
    beat_dialect_slip
    beat_two_sugars
    beat_scuffed_heel
    beat_hand_memo
    beat_matchbox_pocketed
    beat_light_on_table
    beat_sleeve_rolled
    beat_water_glass
    beat_bread_halves
    beat_daijoubu
    beat_name_notebook
    beat_napkin_rabbit
    beat_window_reflection

    narrate "リカはまっすぐにカンチを見つめ、笑った。"
    narrate "その笑顔が、眩しすぎた。"
    beat_door_bell
    beat_receipt_map
    beat_shoelace
    beat_streetlights_on
    beat_balloon_sky
    beat_tower_between_buildings
    beat_parting_wave
    beat_distant_fireworks
    beat_blinking_signal
    beat_map_upside_down
    beat_rika_hum_setup
    beat_rika_empty_train
    beat_first_neon

    echo ""
    rika_kanchi 1 "soft"
    pause 0.5
    art_meeting
    sparkle_effect "その日から、リカの「カンチ！」は始まった。" "$C_PINK"
    pause 0.5
    beat_divider
    beat_rika_boxes
    beat_dark_room_switch
    beat_guidebook_tabs
    beat_divider
    beat_vending_walk
    beat_crosswalk_lines
    beat_kanchi_room
    beat_alarm_early
    beat_mikami_phone
    beat_divider
    beat_satomi_far_town
}

# ===== シーン2: 追いかけるリカ =====

scene_2() {
    chapter_title "【第2話】 追いかけて — 渋谷の交差点"

    beat_cicadas
    narrate "二人は仕事仲間になった。リカはカンチを、毎日追いかけた。"
    beat_morning_gate
    pause 0.5
    beat_copier_jam
    beat_memo_smile
    beat_office_fan
    beat_stairwell_echo
    beat_cafeteria_tray
    beat_big_bento
    beat_late_birthday
    beat_blind_shadow
    beat_whiteboard_doodle
    beat_last_blue_pen
    beat_desk_calendar
    beat_two_stamps
    beat_wrong_coffee
    beat_souvenir_sweets
    beat_crooked_tie
    beat_ten_yen
    beat_entrance_rain_wait
    beat_rooftop_mikami
    beat_divider
    beat_mikami_window
    beat_mikami_bookmark
    beat_elevator_numbers
    beat_elevator_mirror
    beat_hand_cream
    narrate "カンチには、故郷に好きな人がいた。でもリカは、止まれなかった。"
    pause 0.8
    beat_satomi_letter
    beat_satomi_letter_text
    beat_satomi_pressed_flower
    beat_photo_drawer
    beat_envelope_glimpse

    beat_phone_card
    beat_crowded_train_corner
    beat_hachiko_waiting
    narrate "渋谷のスクランブル交差点。人の波の中でリカはカンチを見つけた。"
    art_shibuya
    beat_crossing_neon
    beat_rain_smell
    pause 0.3

    rika_kanchi 2 "normal"
    pause 0.5
    kanchi_says "え？リカ？なんでここに？"
    pause 0.5
    rika_says "探してたんだよ！ずっと！なんで電話出ないの！"
    pause 0.5
    kanchi_says "ちょっと…さとみと電話で話してた。"
    pause 1.0
    narrate "一瞬、リカの笑顔が凍りついた。"
    beat_bag_strap
    pause 0.8

    rika_says "…そっか。"
    pause 0.5
    rika_says "でも今夜、海行こうよ。海！"
    pause 0.5
    kanchi_says "急すぎだろ…。"
    pause 0.5
    rika_says "いいじゃん！ 夜の海！ カンチと！"
    pause 0.8
    beat_crowd_hands
    beat_listening_booth
    beat_used_book_same
    beat_melting_ice
    beat_taxi_lights
    beat_taxi_window_faces
    beat_taxi_shoulder

    narrate "二人は深夜、湘南の海辺へ向かった。"
    art_seaside
    beat_closed_beach_hut
    beat_seaside_phone_booth
    pause 0.3

    beat_two_cans
    narrate "波の音の中で、リカは走った。"
    rika_kanchi 3 "normal"
    pause 0.5
    kanchi_says "待って、リカ！靴が濡れる！"
    pause 0.5
    rika_says "いいじゃん！ 濡れたって！"
    pause 0.8
    beat_shonan_footprints
    beat_small_shell
    beat_driftwood
    narrate "カンチに届けたい気持ちで、胸がいっぱいだった。"
    pause 0.5
    rika_kanchi 1 "loud"
    pause 0.5
    narrate "リカの笑い声が、夜の波に混じって消えた。"
    beat_seawall_jacket
    beat_watch_off
    beat_unsaid_thanks
    beat_horizon_dawn
    beat_first_train_sound
    beat_sunburn_neck
    beat_divider
    beat_mikami_tea
    beat_divider
    beat_satomi_silent_phone
    beat_satomi_postman
}

# ===== シーン3: 電話越しに =====

scene_3() {
    chapter_title "【第3話】 夜の電話 — 別れと再会"

    narrate "深夜2時。外は冷たい雨が降っていた。"
    rain_animation 3
    beat_gutter_drip
    art_phone
    beat_number_note
    beat_rika_hangs_up
    beat_phone_cord
    beat_kanchi_kettle
    beat_fluorescent_hum
    beat_kanchi_by_phone

    if [[ "$g_quiet" != true ]]; then
        echo -e "${C_NARR}  ☎  プルルル… プルルル… プルルル…${C_RESET}"
    fi
    pause 1.2
    kanchi_says "もしもし…"
    pause 0.5
    rika_kanchi 1 "soft"
    pause 0.3
    rika_says "ねえ…今、何してるの？"
    pause 0.5
    kanchi_says "寝てた…。リカ、こんな時間に何？"
    pause 0.5
    rika_says "会いたくなっちゃった。今すぐ会いに行っていい？"
    pause 0.8
    kanchi_says "え…今すぐ？ もうこんな時間だぞ。"
    pause 0.5
    rika_says "いいじゃん。私、今すごく会いたいんだもん。"
    pause 0.8

    narrate "長い沈黙が続いた。"
    narrate "カンチには、さとみがいた。"
    narrate "でも今、電話越しに聞こえるリカの声は、妙に小さかった。"
    pause 1.2

    rika_says "ねえ…"
    pause 0.5
    rika_kanchi 1 "soft"
    pause 0.5
    rika_says "私のこと、好きじゃないの？"
    pause 1.0
    kanchi_says "リカ…それは…"
    pause 0.8

    rain_animation 2

    rika_kanchi 2 "normal"
    pause 0.3
    rika_says "正直に言って！ 私には正直に言って！"
    pause 1.0
    kanchi_says "……"
    pause 1.5
    narrate "カンチは、答えられなかった。"
    narrate "受話器の向こうで、かすかに息を吸う音がした。"
    pause 0.8
    narrate "それはリカが、泣くのを堪えている音だった。"
    beat_second_hand
    beat_neighbor_tv
    beat_dial_tone
    beat_cooling_pillow
    beat_kanchi_dials_back
    beat_answering_machine
    beat_unplugged_phone
    beat_laundry_rain
    beat_wet_shoes_newspaper
    beat_rainy_window
    beat_empty_fridge
    beat_ceiling_stain
    beat_satomi_tin_roof
    beat_stray_cat
    beat_power_cut_candle
    beat_hairclip
    beat_under_tracks
    beat_window_fog
    beat_siren_far
    beat_convenience_light
    beat_newspaper_bike
    beat_forecast_clear
    beat_last_drop
    beat_puddle_sky
    beat_mirror_smile
    beat_morning_smile
    beat_mug_washed
    beat_mikami_umbrella
    beat_mikami_warm_beer
    beat_mikami_closes_window
    beat_satomi_call
    beat_spare_button
    beat_blank_letter_paper
    beat_night_radio
    beat_prepared_towel
    beat_divider
    beat_satomi_after_call
    beat_satomi_winds_clock
    beat_mikami_asks
    beat_divider
    beat_onigiri
    beat_office_lights
    beat_divider
    beat_diary_date
    beat_three_minutes
    beat_divider
    beat_mikami_dark_window
}

# ===== シーン4: 駅のホームで =====

scene_4() {
    chapter_title "【第4話】 さよなら — 駅のホーム"

    beat_rika_lipstick
    beat_empty_room
    beat_zipper_shirt
    beat_walk_to_station
    beat_station_smell
    beat_station_florist
    beat_ticket_window
    beat_gate_punch
    beat_message_board
    beat_timetable_finger
    beat_kiosk_lady
    beat_two_chopsticks

    narrate "夕暮れの東京駅。空が燃えるように赤かった。"
    sunset_bar
    beat_muffler
    beat_hair_retie
    narrate "リカはカンチの背中を、遠くから見つけた。"
    beat_receipt_pocket
    beat_watch_hidden
    pause 0.5
    narrate "背負っていたのは、大きなトランクだった。"
    beat_trunk_weight
    beat_ticket_corner
    beat_platform_ticket_stub
    pause 0.8

    rika_says "カンチ、待って！"
    pause 0.5
    kanchi_says "リカ…来てたのか。"
    pause 0.5
    rika_says "どこ行くの。ねえ、どこ行くの。"
    pause 0.5
    kanchi_says "故郷に帰る。さとみのところに…。"
    pause 1.0
    rika_says "行かないで。ねえ、行かないでよ。"
    beat_mikami_stairs
    pause 0.8
    narrate "電車の到着を告げるアナウンスが流れた。"
    pause 0.5
    beat_yellow_line
    beat_sleeve_hand_stops
    beat_handle_switch
    beat_porter_cart
    beat_matchbox_in_trunk
    beat_trunk_nametag
    beat_pigeon_beam
    beat_old_couple_candy

    art_station
    if [[ "$g_quiet" != true ]]; then
        echo -e "${C_NARR}  📢 まもなく、4番線に電車が参ります。ご注意ください…${C_RESET}"
    fi
    beat_count_windows
    beat_ballast_stones
    pause 1.0

    rika_kanchi 1 "normal"
    pause 0.3
    rika_says "私といてくれなきゃやだ！ カンチがいいの！"
    pause 0.8
    kanchi_says "リカ…俺には…さとみが…さとみとの約束が…"
    pause 0.5
    rika_kanchi 3 "loud"
    pause 0.5

    narrate "涙をこらえながら、リカは笑った。"
    narrate "あの、眩しい笑顔で。"
    pause 0.8

    rika_says "カンチって、ほんとバカ。"
    pause 0.5
    rika_says "でも…好きだよ。ずっと、好きだったよ。"
    beat_almost_said
    beat_train_wind
    beat_long_shadows
    pause 1.0
    beat_wrapped_package
    beat_platform_clock
    beat_platform_weed
    beat_conductor_whistle
    beat_before_doors_close

    narrate "電車の扉が、静かに閉まった。"
    beat_small_wave
    beat_window_breath
    art_winter_farewell
    pause 0.5
    heart_animation 4
    beat_knot_thumb
    beat_empty_seat
    beat_memo_in_pocket
    beat_rika_alone_platform
    beat_sound_returns
    beat_attendant_thanks
    beat_gate_flow_against
    beat_divider
    beat_satomi_timetable
    beat_rice_cooker_timer
    beat_satomi_entrance
    beat_mikami_empty_desk
}

# ===== シーン5: 最後の叫び =====

scene_5() {
    chapter_title "【最終話】 カンチ！カンチ！カンチ！"

    beat_first_step
    beat_heels_echo
    beat_shoes_off
    beat_commuters_part
    beat_bag_slips
    beat_child_watches
    beat_white_breath
    beat_side_stitch
    beat_tactile_blocks

    narrate "別れの日。リカは走った。走り続けた。"
    narrate "カンチの名前を、喉が枯れるまで叫んだ。"
    art_shout
    pause 0.5
    beat_long_breath
    beat_wheel_rhythm
    beat_kiosk_radio_down

    rika_kanchi 5 "desperate"
    pause 0.5

    narrate "カンチは振り返らなかった。"
    pause 1.0

    flash_text "カンチ！！ セックスしよ！！" "$C_RIKA" 2
    pause 0.5

    narrate "…あの有名なセリフが、東京の風に溶けていった。"
    pause 1.5

    kanchi_says "（振り返れなかった…振り返ったら…もう行けない…）"
    pause 0.8
    narrate "それでもリカは叫び続けた。"
    beat_rails_end
    beat_unsaid_send_off
    beat_wind_carries_back
    pause 0.5

    echo ""
    for i in 1 2 3; do
        echo -ne "  ${C_RIKA}"
        typewriter_inline "カ" 0.15
        typewriter_inline "ン" 0.15
        typewriter_inline "チ！！！" 0.1
        echo -e "${C_RESET}"
        pause 0.4
    done
    echo ""
    beat_name_through_glass
    beat_palm_on_glass
    beat_notebook_name
    beat_girder_light
    beat_strap_sway
    beat_conductor_ticket
    beat_package_lap
    beat_stranger_handkerchief
    beat_tail_lamp

    pause 0.5
    rika_kanchi 1 "echo"
    pause 1.0

    beat_mikami_footbridge
    beat_sparrows_rise
    narrate "声が、東京の空に吸い込まれていった。"
    narrate "その声は、きっとカンチの心の奥深くに届いていた。"
    pause 1.0
    beat_voice_cracks
    beat_station_clock_last
    beat_tears_and_smile
    beat_bench_trembling
    beat_divider
    beat_satomi_laundry
    beat_divider
    beat_hot_can
    beat_first_star
    beat_lamps_off
    beat_dawn_umbrella
    beat_humming_stops
    beat_key_in_door
}

# ===== エピローグ =====

epilogue() {
    chapter_title "【エピローグ】 東京、いつかの夏の終わりに"

    narrate "あれから何年が経っただろう。"
    pause 0.8
    narrate "東京の街は変わっても、あの夏の記憶は変わらない。"
    narrate "リカの笑顔も、カンチを呼ぶ声も、ずっと鮮やかなまま。"
    beat_night_before_reunion
    beat_invitation_card
    beat_shoe_polish
    beat_old_letter
    beat_quiet_home
    beat_satomi_note
    beat_satomi_collar
    beat_ginkgo_morning
    beat_new_announcement
    beat_laugh_on_street
    beat_hall_tie
    beat_hall_corridor_mirror
    beat_hall_door_breath
    beat_divider
    beat_cloak_tag
    beat_name_tag
    beat_grey_mikami
    beat_mikami_checks_list
    beat_toast_glasses
    beat_formal_greeting
    beat_old_group_photo
    beat_old_song_speaker
    beat_empty_chair
    beat_window_seats_two
    beat_divider
    beat_old_cafe_gone
    beat_phone_booth_pass
    beat_bench_umbrella
    beat_sugar_again
    beat_napkin_rabbit_again
    beat_taxi_tune
    beat_walk_after_party
    beat_travel_magazine
    beat_chalk_hopscotch
    beat_postcard
    beat_postcard_picture
    beat_first_snow_postcard
    beat_one_match
    beat_cassette_reveal
    beat_cassette_play
    beat_satomi_notices
    beat_satomi_two_cups
    beat_sow_seeds
    beat_balcony_windows
    beat_festival_lanterns
    beat_light_rain_umbrella
    beat_last_train_window
    art_tokyo
    pause 0.5

    if [[ "$g_quiet" != true ]]; then
        echo -e "  ${C_HEART}♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥${C_RESET}"
        echo ""
        typewriter "    「カンチ」と呼ぶ声が、東京に響き渡る。" 0.06 "$C_PINK"
        typewriter "    それは愛の叫びだった。" 0.06 "$C_PINK"
        typewriter "    真っ直ぐで、眩しくて、少し痛い — それが愛だった。" 0.05 "$C_SAKURA"
        echo ""
        echo -e "  ${C_HEART}♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥♥${C_RESET}"
        echo ""
    fi
    pause 1.0
    beat_final_line
    beat_postcard_drawer
    beat_wind_chime
    beat_matching_steps
    beat_divider
    beat_choosing_stamp
    beat_rika_posts_card
    beat_rika_sugar
    beat_packing_mug
    beat_divider
    beat_city_lights_close
    beat_final_dawn_bike
    beat_new_leaf

    if [[ "$g_quiet" != true ]]; then
        show_credits
    fi
}

# ===== ランダムな場面（--random-beat） =====

# 場面関数（beat_* / m_* / s_* / r_*）からひとつ選んで再生する（--seed で固定可能）
play_random_beat() {
    local fn
    local -a beats=()
    while IFS= read -r fn; do
        if [[ "$fn" =~ ^(beat|m|s|r|d|c|g|h|i|j|k|l|n|o|p|q|t|u|v|w|y|f|b|e|x|z|sn|mv|cr|lb)_[a-z0-9_]+$ && "$fn" != "beat_divider" ]]; then
            beats+=("$fn")
        fi
    done < <(compgen -A function)
    if (( ${#beats[@]} == 0 )); then
        echo "エラー: 再生できる場面が見つかりません" >&2
        exit 1
    fi
    fn="${beats[$((RANDOM % ${#beats[@]}))]}"
    echo ""
    echo -e "${C_SCENE}  ── ランダムな場面: ${fn} ──${C_RESET}"
    echo ""
    "$fn"
    echo ""
}

# ===== エンドクレジット（エピローグの締め・--credits で単独再生） =====

show_credits() {
    local line
    echo -e "  ${C_GOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    echo -e "  ${C_GOLD}  東 京 ラ ブ ス ト ー リ ー  〜 完 〜${C_RESET}"
    echo -e "  ${C_GOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    echo ""
    for line in \
        "リカ　　　赤名リカ" \
        "カンチ　　永尾完治" \
        "三上　　　同じ職場の人" \
        "さとみ　　遠い町の人"; do
        echo -e "  ${C_NARR}${line}${C_RESET}"
        sleep 0.3
    done
    echo ""
    echo -e "  ${C_NARR}原作：柴門ふみ  （シェル版 v${VERSION}：My-infra Entertainment）${C_RESET}"
    echo ""
}

# ===== 番外編7: 三上の視点 =====

scene_7() {
    chapter_title "【番外編】 三上の視点 — 言わなかったこと"

    m_first_arrival
    m_kanchi_new
    m_black_coffee
    m_laugh_floor
    m_pencil_marks
    m_roof_alone
    m_late_call
    m_buy_umbrella
    m_warm_cup
    m_window_practice
    m_farewell_gift
    m_count_steps
    m_two_plants
    m_next_morning
    m_letter_from_kanchi
    m_notebook
    m_rika_leaves
    m_years_later
    m_name_card
    m_last_light
}

# ===== 番外編8: さとみの手紙 =====

scene_8() {
    chapter_title "【番外編】 さとみの手紙 — 遠い町から"

    s_morning_buds
    s_first_line
    s_red_mailbox
    s_pickles
    s_collar_button
    s_timetable
    s_phone_notepad
    s_autumn_drums
    s_friend_asks
    s_first_frost
    s_seed_envelope
    s_unsent_letter
    s_new_year_card
    s_spring_airing
    s_radio_low
    s_far_whistle
    s_evening_class
    s_summer_again
    s_homecoming
    s_new_letter
}

# ===== 番外編9: リカの手帳 =====

scene_9() {
    chapter_title "【番外編】 リカの手帳 — 余白に書いたこと"

    r_cover
    r_first_page
    r_sugar_note
    r_margin_rabbit
    r_weather_column
    r_route_map
    r_quiet_dates
    r_egg_recipe
    r_unsaid_list
    r_glued_ticket
    r_blotted_page
    r_pressed_leaf
    r_mikami_words
    r_new_pen
    r_new_town_map
    r_good_things
    r_fewer_entries
    r_postcard_drafts
    r_last_entry
    r_close_notebook
}

# ===== 番外編10: カンチの日記 =====

scene_10() {
    chapter_title "【番外編】 カンチの日記 — 書かれたことと、書かれなかったこと"

    d_cover
    d_first_entry
    d_weather_note
    d_nickname_page
    d_first_pay
    d_same_lunch
    d_overtime_page
    d_letter_draft
    d_sea_page
    d_crossed_out_line
    d_empty_rain_page
    d_mikami_remark
    d_timetable_page
    d_station_ink_blot
    d_train_scrawl
    d_hometown_morning
    d_walk_with_satomi
    d_torn_pages
    d_new_year_line
    d_last_page_kanchi
}

# ===== 番外編11: 街のスケッチ =====

scene_11() {
    chapter_title "【番外編】 街のスケッチ — 名前を呼ばれない街の、ひとまわり"

    c_dawn_shinjuku
    c_shutters_rise
    c_commuter_tide
    c_plaza_pigeons
    c_office_noon
    c_cafe_window_afternoon
    c_first_drops
    c_crossing_wait
    c_neon_hour
    c_phone_booth_row
    c_station_clock_night
    c_last_train_leaves
    c_street_stall
    c_sea_before_dawn
    c_beach_after_season
    c_river_bridge
    c_vending_glow
    c_rooftop_tanks
    c_balcony_laundry
    c_first_light_again
}

# ===== 番外編12: 少女のころのリカ =====

scene_12() {
    chapter_title "【番外編】 少女のころのリカ — ひとつずつ、積もっていったもの"

    g_cover
    g_big_school_bag
    g_kitchen_stool
    g_neighbor_dog
    g_green_sun
    g_name_tag_upside
    g_puddle_morning
    g_seed_packet
    g_petal_in_book
    g_cicada_shell
    g_seed_spitting
    g_paddling_pool
    g_veranda_fireworks
    g_sunburn_line
    g_training_wheels
    g_scraped_knee
    g_ice_pop_stick
    g_corridor_run
    g_acorn_pocket
    g_recital_row
    g_kitchen_steam
    g_grandma_hands
    g_rain_promise
    g_shared_umbrella
    g_borrowed_pencil
    g_white_breath
    g_snowman_scarf
    g_kotatsu_feet
    g_first_new_year_card
    g_fever_night
    g_bedtime_sequel
    g_uniform_sleeves
    g_corridor_whispers
    g_hill_bicycle
    g_locked_diary
    g_burnt_omelet
    g_friend_quarrel
    g_folded_apology
    g_yukata_sash
    g_exam_snack
    g_behind_camera
    g_first_solo_train
    g_platform_stranger
    g_short_bangs
    g_through_sliding_door
    g_graduation_song
    g_dog_goodbye
    g_first_packing
    g_lunch_box_handed
    g_album_last_page
}

# ===== 番外編13: 少年のころのカンチ =====

scene_13() {
    chapter_title "【番外編】 少年のころのカンチ — 缶のなかにしまったもの"

    h_cover
    h_quiet_desk
    h_river_walk
    h_flat_stone
    h_first_notebook
    h_pencil_shavings
    h_eraser_swap
    h_hand_me_down_bike
    h_grass_smell
    h_dragonfly
    h_bridge_echo
    h_returned_test
    h_father_back
    h_kitchen_phone
    h_grandfather_watch
    h_lantern_night
    h_composition_prize
    h_read_aloud
    h_new_shoes
    h_snow_morning
    h_kerosene_heater
    h_lend_gloves
    h_shrine_wish
    h_broken_radio
    h_school_trip_bus
    h_class_vote
    h_borrowed_book
    h_night_study
    h_telescope_stars
    h_friend_moves
    h_unanswered_letter
    h_barber_chair
    h_voice_change
    h_first_station
    h_exam_hall
    h_result_board
    h_dinner_news
    h_packing_trunk
    h_fathers_bill
    h_first_ticket
    h_platform_mother
    h_river_goodbye
    h_last_room_look
    h_window_seat
    h_tunnel_dark
    h_first_night_alone
    h_call_home
    h_new_notebook_page
    h_river_remembered
    h_tin_close
}

# ===== 番外編14: 喫茶店の主人 =====

scene_14() {
    chapter_title "【番外編】 喫茶店の主人 — カウンターの内側から見ていたこと"

    i_cover
    i_grind_beans
    i_siphon
    i_chalk_menu
    i_regular_seat
    i_morning_paper
    i_cup_choice
    i_sugar_jar
    i_window_drops
    i_notice_board
    i_lunch_rush
    i_quiet_afternoon
    i_wipe_counter
    i_late_clock
    i_toast_smell
    i_student_notes
    i_black_phone
    i_wrong_order
    i_first_pair
    i_umbrella_stand
    i_apron_pocket
    i_ice_sound
    i_fan_turn
    i_west_sun
    i_menu_stare
    i_laugh_table
    i_never_ask
    i_extra_cookie
    i_closed_plate
    i_chairs_up
    i_dishes
    i_radio_jazz
    i_ledger
    i_cold_morning
    i_coat_hooks
    i_steam_profile
    i_lost_glove
    i_new_cups
    i_alone_girl
    i_empty_seat
    i_postcard_wall
    i_fallen_leaves
    i_coins
    i_last_order
    i_milk_pitcher
    i_young_self
    i_spring_door
    i_door_bell
    i_usual_coffee
    i_last_light
}

# ===== 番外編15: 駅員の日誌 =====

scene_15() {
    chapter_title "【番外編】 駅員の日誌 — 毎日書かれ、毎日少しだけ違った一行"

    j_cover
    j_first_check
    j_lamp_check
    j_dew_rails
    j_whistle
    j_gate_rotation
    j_announce_script
    j_lost_umbrella
    j_timetable_swap
    j_footstep_ear
    j_child_ticket
    j_shared_bag
    j_chime
    j_noon_bench
    j_cleaning_cart
    j_vending_refill
    j_pair_regular
    j_man_alone
    j_stair_run
    j_last_car_check
    j_night_round
    j_stray_cat
    j_rain_platform
    j_wet_floor
    j_snow_table
    j_cup_shelf
    j_thermos
    j_cold_hands
    j_petals
    j_new_staff
    j_senior_advice
    j_logbook_pen
    j_heat_haze
    j_water_sprinkle
    j_station_fan
    j_cicada_voice
    j_fireworks_night
    j_fall_leaf
    j_typhoon_stop
    j_waiting_silence
    j_dropped_envelope
    j_platform_post
    j_wave_goodbye
    j_returning_face
    j_meeting_pillar
    j_morning_frost
    j_blank_column
    j_signal_green
    j_daily_close
    j_final
}

# ===== 番外編16: 手紙の旅 =====

scene_16() {
    chapter_title "【番外編】 手紙の旅 — 一枚の葉書が、誰かの手に届くまで"

    k_cover
    k_stationery_shelf
    k_paper_feel
    k_pen_choice
    k_first_line
    k_crossed_out
    k_handwriting
    k_short_words
    k_unsaid
    k_address
    k_stamp_choose
    k_stamp_press
    k_warm_hands
    k_walk_out
    k_post_box
    k_half_slot
    k_let_go
    k_inside_box
    k_night_street
    k_collect_morning
    k_key_turn
    k_into_bag
    k_mail_van
    k_morning_road
    k_big_building
    k_sorting_room
    k_machine
    k_postmark
    k_neighbors
    k_night_worker
    k_wrong_tray
    k_noticed
    k_back_on_track
    k_before_dawn
    k_truck
    k_long_road
    k_beside_rails
    k_other_town_room
    k_morning_bag
    k_carrier
    k_route
    k_bicycle
    k_stairs
    k_dog
    k_rain_cover
    k_letterbox
    k_slip_in
    k_door_far
    k_pick_up
    k_read_it
}

# ===== 番外編17: 傘の旅 =====

scene_17() {
    chapter_title "【番外編】 傘の旅 — 紺色の一本が、雨のなかを通りぬけたこと"

    l_cover
    l_cloth
    l_ribs
    l_sewn
    l_box
    l_shelf
    l_price_tag
    l_waiting
    l_rain_sign
    l_chosen
    l_test_open
    l_paper_bag
    l_first_step
    l_new_smell
    l_shake
    l_hook
    l_hall_neighbors
    l_dry
    l_morning_sky
    l_carried
    l_shared
    l_wet_shoulder
    l_wind
    l_hand_fix
    l_fold_again
    l_train
    l_dozing
    l_forgotten
    l_door_closed
    l_terminal
    l_attendant_hand
    l_tag
    l_lost_shelf
    l_shelf_neighbors
    l_counting_days
    l_window_rain
    l_cleaning
    l_stranger
    l_not_owner
    l_kindness
    l_walking_again
    l_broken_rib
    l_repair_shop
    l_tools
    l_mended
    l_rethread
    l_open_check
    l_note
    l_return
    l_end
}

# ===== 番外編18: 新聞配達の朝 =====

scene_18() {
    chapter_title "【番外編】 新聞配達の朝 — 夜と朝のあいだを、自転車で走りぬける"

    n_cover
    n_alarm
    n_cold_floor
    n_old_jacket
    n_depot
    n_ink_smell
    n_inserts
    n_count
    n_bike_check
    n_basket
    n_first_street
    n_mail_slot
    n_porch_lamp
    n_dawn_blue
    n_rain_season
    n_plastic_bag
    n_rain_cape
    n_puddle
    n_wet_edge
    n_under_eaves
    n_kitchen_light
    n_candy
    n_short_night
    n_dew
    n_towel
    n_sprinkler
    n_bakery
    n_park_shortcut
    n_first_cicada
    n_summer_return
    n_cool_wind
    n_leaf_road
    n_persimmon
    n_fog
    n_wave
    n_bell
    n_dark_window
    n_light_returns
    n_frost
    n_other_glove
    n_white_breath
    n_icy_slope
    n_year_end
    n_new_year
    n_snow
    n_tracks
    n_door_can
    n_warm_hands
    n_same_street
    n_morning_comes
}

# ===== 番外編19: 窓辺の植木鉢 =====

scene_19() {
    chapter_title "【番外編】 窓辺の植木鉢 — 小さな鉢が、四つの季節をすごすこと"

    o_cover
    o_market
    o_paper_bag
    o_doorway
    o_soil
    o_sill
    o_first_water
    o_label
    o_morning_sun
    o_no_name
    o_friend_remark
    o_first_shoot
    o_rain_window
    o_damp_air
    o_too_much_water
    o_snail
    o_droop
    o_finger_test
    o_turn_pot
    o_humming
    o_first_clear_day
    o_recovers
    o_strong_sun
    o_curtain
    o_evening_water
    o_fan
    o_leaving
    o_neighbor_note
    o_return
    o_visitor_remark
    o_stretching
    o_night_window
    o_evening_storm
    o_after_storm
    o_cool_morning
    o_roots
    o_bigger_pot
    o_repot
    o_old_soil
    o_new_soil
    o_fallen_leaf
    o_low_sun
    o_cold_night
    o_foggy_glass
    o_resting
    o_dust
    o_still_green
    o_bud
    o_first_flower
    o_morning_end
}

# ===== 番外編20: 公園のベンチ =====

scene_20() {
    chapter_title "【番外編】 公園のベンチ — 一年のあいだ、ひとつの席が見つづけたもの"

    p_cover
    p_morning_dew
    p_first_sitter
    p_paint_flake
    p_pigeon
    p_cherry_buds
    p_cherry_petals
    p_picnic_sheet
    p_sketch_child
    p_lost_ball
    p_crow
    p_rain_start
    p_shared_umbrella
    p_wet_seat
    p_sparrow_bath
    p_young_leaves
    p_lunch_workers
    p_long_call
    p_crying_stranger
    p_paper_cup
    p_summer_heat
    p_cicada
    p_shade
    p_melting_ice
    p_paper_fan
    p_evening_cool
    p_night_walker
    p_lamp_on
    p_moths
    p_night_reader
    p_autumn_wind
    p_acorns
    p_dropped_glove
    p_glove_returns
    p_red_leaves
    p_carved_letters
    p_old_couple
    p_game_board
    p_dusk_bell
    p_first_frost
    p_first_snow
    p_snow_seat
    p_footprints
    p_snowball_voices
    p_new_year
    p_thaw
    p_repaint
    p_new_plank
    p_spring_again
    p_bench_end
}

# ===== 番外編21: ラジオの夜 =====

scene_21() {
    chapter_title "【番外編】 ラジオの夜 — 台所の小さな箱から聞こえてくる声"

    q_cover
    q_shelf
    q_antenna
    q_switch_click
    q_dial
    q_static
    q_first_voice
    q_kettle
    q_cup_steam
    q_program_opening
    q_postcard_read
    q_request_read
    q_hum_along
    q_weather_report
    q_road_notice
    q_night_shift
    q_window_view
    q_listener_call
    q_shared_laugh
    q_between_songs
    q_small_hand
    q_grandma_radio
    q_sleepy_child
    q_sleepless
    q_unsent_letter
    q_time_signal
    q_two_oclock
    q_dog_sigh
    q_rain_drip
    q_old_radio
    q_drift_station
    q_found_again
    q_tired_voice
    q_throat_clear
    q_thank_you_note
    q_lonely_listener
    q_birthday_message
    q_season_talk
    q_snow_news
    q_old_tune_hum
    q_battery_fade
    q_new_battery
    q_dawn_near
    q_first_birds
    q_last_hour
    q_goodbye_words
    q_final_song
    q_off_air
    q_switch_off
    q_dawn_window
}

# ===== 番外編22: 古い写真館 =====

scene_22() {
    chapter_title "【番外編】 古い写真館 — 路地の奥で、いくつもの顔を受けとめてきた部屋"

    t_cover
    t_shop_sign
    t_door_bell
    t_curtain_backdrop
    t_round_stool
    t_tall_tripod
    t_black_cloth
    t_flash_bulb
    t_count_three
    t_serious_child
    t_bird_whistle
    t_parent_hand
    t_school_entry
    t_stiff_collar
    t_wedding_group
    t_trembling_bouquet
    t_old_couple
    t_family_of_five
    t_blinked_shot
    t_retake_offer
    t_darkroom_lamp
    t_developer_tray
    t_face_appears
    t_clothespin_line
    t_paper_sleeve
    t_pickup_day
    t_display_window
    t_faded_sample
    t_passerby_pause
    t_rainy_quiet
    t_window_cat
    t_summer_heat
    t_fan_swing
    t_festival_lineup
    t_leaving_town
    t_caption_ink
    t_ledger_names
    t_negative_drawer
    t_hold_to_light
    t_dust_sunbeam
    t_new_machine_talk
    t_first_color
    t_rush_order
    t_apprentice_hands
    t_owner_back
    t_after_tea
    t_closing_notice
    t_uncollected_prints
    t_last_exposure
    t_door_closing
}

# ===== 番外編23: 商店街の夕暮れ =====

scene_23() {
    chapter_title "【番外編】 商店街の夕暮れ — 屋根の下の、ひと晩と、ひと巡りの季節"

    u_cover
    u_shutters_rise
    u_tofu_bell
    u_fish_ice
    u_bargain_sticker
    u_crate_cat
    u_flower_buckets
    u_bicycle_bell
    u_school_bags
    u_croquette_smell
    u_shop_television
    u_clock_shop
    u_bookshop_reader
    u_futon_cotton
    u_rice_scale
    u_shoe_repair
    u_barber_pole
    u_faded_banner
    u_lantern_hanging
    u_festival_eve
    u_drum_practice
    u_yukata_child
    u_goldfish_scoop
    u_rain_on_roof
    u_leak_bucket
    u_power_cut
    u_candle_lit
    u_dark_voices
    u_light_returns
    u_blown_leaves
    u_roasted_potato
    u_north_wind
    u_new_year_decor
    u_mochi_steam
    u_snow_morning
    u_snow_shoveling
    u_spring_flags
    u_new_shop_open
    u_closing_thanks
    u_old_shopkeeper
    u_grandchild_helper
    u_cat_nap
    u_town_announce
    u_five_chime
    u_lights_in_turn
    u_glass_reflection
    u_sky_gap
    u_last_customer
    u_last_shop_lit
    u_arcade_night
}

# ===== 番外編24: 銭湯の湯気 =====

scene_24() {
    chapter_title "【番外編】 銭湯の湯気 — 路地の奥で、ひと巡りの季節をあたためてきた湯"

    v_cover
    v_noren
    v_shoe_lockers
    v_counter_seat
    v_coin_dish
    v_changing_room
    v_old_scale
    v_wall_clock
    v_faucet_row
    v_wooden_bucket
    v_steam_ceiling
    v_mural
    v_first_splash
    v_hot_tub
    v_mild_tub
    v_childs_first
    v_floating_duck
    v_towel_on_head
    v_tub_talk
    v_echo_hum
    v_summer_afternoon
    v_cold_tub
    v_fan_turn
    v_milk_bottle
    v_paper_cap
    v_long_bench
    v_massage_chair
    v_autumn_leaf
    v_wood_pile
    v_boiler_keeper
    v_chimney_smoke
    v_cold_tile
    v_citrus_bath
    v_citrus_scent
    v_snow_window
    v_red_cheeks
    v_soap_box
    v_old_dryer
    v_regular_spot
    v_quiet_night
    v_left_behind
    v_new_year_bath
    v_new_year_deco
    v_plumber_visit
    v_patched_tile
    v_cat_on_wall
    v_bucket_stack
    v_drain_sound
    v_night_mop
    v_tomorrow_smoke
}

# ===== 番外編25: 終電後の改札 =====

scene_25() {
    chapter_title "【番外編】 終電後の改札 — 最後の電車のあと、夜の番をする扉"

    w_cover
    w_tail_lights
    w_gate_quiet
    w_last_footsteps
    w_late_runner
    w_clock_click
    w_staff_bow
    w_shutter_down
    w_light_half
    w_cleaner_cart
    w_broom_rhythm
    w_cleaner_radio
    w_bench_sleeper
    w_warm_can
    w_forgotten_bag
    w_lost_label
    w_vending_hum
    w_station_cat
    w_cat_spot
    w_rail_ticking
    w_platform_wind
    w_rain_roof
    w_puddle_light
    w_gutter_song
    w_recorded_voice
    w_ticket_machine
    w_coin_return
    w_notice_board
    w_taxi_line
    w_driver_can
    w_shop_glow
    w_star_gap
    w_summer_heat
    w_moth_lamp
    w_winter_cold
    w_white_breath
    w_night_kettle
    w_night_note
    w_alarm_ring
    w_patrol_lamp
    w_track_crew
    w_hammer_taps
    w_orange_vest
    w_first_birds
    w_pale_sky
    w_first_check
    w_gate_power
    w_first_beep
    w_first_rider
    w_morning_return
}

# ===== 番外編26: 屋上の洗濯物 =====

scene_26() {
    chapter_title "【番外編】 屋上の洗濯物 — 二本の支柱のあいだで、ひと巡りの季節を干してきた紐"

    y_cover
    y_iron_door
    y_basket
    y_two_poles
    y_first_sheet
    y_pegs
    y_spring_wind
    y_sparrow
    y_other_roof
    y_skyline
    y_towel_row
    y_sun_smell
    y_small_socks
    y_one_sock
    y_stiff_shirt
    y_kite_string
    y_dark_cloud
    y_rain_rush
    y_wet_footprints
    y_line_drops
    y_rehang
    y_summer_heat
    y_shade_sheet
    y_hose
    y_bigger_clothes
    y_summer_dress
    y_night_laundry
    y_autumn_sky
    y_crisp_air
    y_dragonfly
    y_knit_flat
    y_stuck_leaf
    y_futon
    y_small_boots
    y_early_dusk
    y_first_frost
    y_frozen_sheet
    y_pegging_breath
    y_gloves
    y_heavy_coats
    y_retie
    y_snow_dust
    y_cold_empty_day
    y_new_year_shirt
    y_size_row
    y_line_shadow
    y_wave_neighbor
    y_second_spring
    y_last_peg
    y_empty_line
}

# ===== 番外編27: 古本屋の午後 =====

scene_27() {
    chapter_title "【番外編】 古本屋の午後 — 光とほこりと背表紙のあいだを流れる、ひと巡りの季節"

    f_cover
    f_door_bell
    f_paper_smell
    f_dust_light
    f_counter
    f_step_stool
    f_tall_shelves
    f_faded_spines
    f_cat_shelf
    f_outdoor_crate
    f_regular_browser
    f_pencil_margin
    f_dog_ear
    f_pressed_flower
    f_dedication
    f_sticker_war
    f_haggle
    f_grocery_list
    f_desk_lamp
    f_forgotten_tea
    f_spring_window
    f_student_coins
    f_ten_yen_box
    f_rain_on_roof
    f_damp_box
    f_wiping_covers
    f_fanned_books
    f_umbrella_stand
    f_fan
    f_cool_floor
    f_nap_reader
    f_barley_tea
    f_child_reader
    f_street_sale
    f_hand_cart
    f_leaf_in_book
    f_long_search
    f_brown_paper
    f_coin_change
    f_kerosene_stove
    f_kettle_steam
    f_scarf_visitor
    f_snow_window
    f_year_end_tidy
    f_inventory
    f_new_year_open
    f_dedication_again
    f_last_customer
    f_closing_sign
    f_shutter
}

# ===== 番外編28: 夜行バスの窓 =====

scene_28() {
    chapter_title "【番外編】 夜行バスの窓 — ひとつの窓の向こうを、夜が通り過ぎて朝になるまで"

    b_cover
    b_terminal
    b_queue
    b_ticket
    b_luggage
    b_seat_number
    b_curtain
    b_recline
    b_blanket
    b_driver_voice
    b_door_close
    b_pull_out
    b_city_lights
    b_neighbor
    b_phone_glow
    b_cough
    b_toll_gate
    b_expressway
    b_lights_out
    b_tyre_hum
    b_first_doze
    b_shoulder
    b_stranger_sleep
    b_service_area
    b_stretch
    b_vending
    b_return_bus
    b_count_heads
    b_fog_glass
    b_finger_draw
    b_dream
    b_tunnel_orange
    b_tunnel_hum
    b_loose_curtain
    b_wake_midnight
    b_bridge
    b_distant_town
    b_hum_song
    b_cold_air
    b_second_stop
    b_lone_passenger
    b_blue_dark
    b_first_birds
    b_mist
    b_sunrise_edge
    b_sunrise
    b_wake_cabin
    b_folding_blanket
    b_arrival_announce
    b_alight
}

# ===== 番外編29: 縁側の夏 =====

scene_29() {
    chapter_title "【番外編】 縁側の夏 — 風鈴と西瓜と夕立のあいだを、ひと夏が過ぎていく板の上"

    e_cover
    e_sliding_door
    e_cushion
    e_wind_chime
    e_wooden_floor
    e_cicada
    e_morning_glory
    e_sprinkler
    e_mosquito_coil
    e_fan
    e_grandmother
    e_watermelon
    e_seeds
    e_barley_tea
    e_ice
    e_afternoon_nap
    e_shadow_edge
    e_gecko
    e_thunder_far
    e_evening_shower
    e_rain_smell
    e_dripping_eaves
    e_cool_after
    e_snail
    e_neighbor_voice
    e_cicada_evening
    e_sparkler
    e_firefly
    e_diary
    e_crayon
    e_homework
    e_ant_line
    e_straw_hat
    e_shaved_ice
    e_brain_freeze
    e_tatami
    e_radio_voice
    e_moon
    e_stars
    e_welcome_fire
    e_postcard
    e_dusk_cooler
    e_end_of_august
    e_cicada_fewer
    e_first_cool
    e_chime_store
    e_red_dragonfly
    e_diary_last
    e_autumn_air
    e_empty_veranda
}

# ===== 番外編30: 港の朝市 =====

scene_30() {
    chapter_title "【番外編】 港の朝市 — 氷と網とかもめのあいだで、朝が売り切れるまで"

    x_cover
    x_ice
    x_crates
    x_lamp_off
    x_gull_first
    x_tide
    x_boat_in
    x_unload
    x_tarp
    x_stall_setup
    x_chalk_price
    x_scale
    x_hose
    x_first_customer
    x_patter
    x_fish_eye
    x_wrap_paper
    x_change
    x_steam_stall
    x_soup_cup
    x_old_cap
    x_child_bag
    x_dog
    x_cat_share
    x_salt
    x_dried_fish
    x_seaweed
    x_cart
    x_traveller
    x_sample
    x_sun_up
    x_awning_shadow
    x_boots
    x_loudspeaker
    x_bell
    x_bargain
    x_omake
    x_gull_steal
    x_wet_floor
    x_wind_turn
    x_noon_horn
    x_thin_crowd
    x_leftover
    x_ice_melt
    x_wash_down
    x_fold_tarp
    x_last_customer
    x_fold_awning
    x_count_coins
    x_empty_harbor
}

# ===== 番外編31: 灯台守の手紙 =====

scene_31() {
    chapter_title "【番外編】 灯台守の手紙 — 宛名のない便せんに、ひと巡りの季節を書きとめる"

    z_cover
    z_stairs
    z_lamp_room
    z_lens_polish
    z_spring_sea
    z_supply_boat
    z_kettle
    z_gull_nest
    z_logbook
    z_rain_window
    z_first_storm
    z_storm_night
    z_ship_horn
    z_morning_after
    z_driftwood
    z_summer_sea
    z_hot_rail
    z_swimmers
    z_child_visit
    z_paper_boat
    z_crayon
    z_stars
    z_moth
    z_night_letter
    z_ink_low
    z_autumn_wind
    z_migrating
    z_first_fog
    z_fog_night
    z_fog_horn
    z_lonely_supper
    z_far_ship
    z_rust
    z_repaint
    z_winter_door
    z_ice_rail
    z_snow_sea
    z_small_stove
    z_winter_parcel
    z_year_end
    z_count_nights
    z_desk
    z_reread
    z_reply
    z_spring_again
    z_lamp_check
    z_ship_pass
    z_wave_hand
    z_shelf
    z_last_page
}

# ===== 番外編32: 雪の朝 =====

scene_32() {
    chapter_title "【番外編】 雪の朝 — 音が消えた街に、湯気と足跡だけが残るころ"

    sn_cover
    sn_silence
    sn_window
    sn_sill
    sn_alarm
    sn_blanket
    sn_floor
    sn_kettle
    sn_steam
    sn_radio
    sn_curtain
    sn_street
    sn_footprint
    sn_bike
    sn_vending
    sn_scarf
    sn_glove
    sn_door
    sn_stairs
    sn_shovel
    sn_neighbor
    sn_snowman
    sn_branch
    sn_crow
    sn_sparrow
    sn_station
    sn_announce
    sn_umbrella
    sn_platform
    sn_breath
    sn_train
    sn_window_train
    sn_bakery
    sn_bread
    sn_bus
    sn_school
    sn_boots
    sn_matchbox
    sn_sun
    sn_glitter
    sn_shadow
    sn_icicle
    sn_drip
    sn_postcard
    sn_tea
    sn_cat
    sn_warmer
    sn_keyring
    sn_last
}

# ===== 番外編33: 引っ越しの日 =====

scene_33() {
    chapter_title "【番外編】 引っ越しの日 — からっぽの部屋に、六つのものを連れていく"

    mv_cover
    mv_boxes
    mv_tape
    mv_newspaper
    mv_cup
    mv_wall
    mv_nail
    mv_curtain
    mv_rail
    mv_height
    mv_dust
    mv_broom
    mv_marble
    mv_truck
    mv_movers
    mv_carry
    mv_sofa
    mv_shelf
    mv_bookmark
    mv_diary
    mv_tape_cassette
    mv_mail
    mv_neighbor
    mv_landlord
    mv_inspect
    mv_lunch
    mv_tea
    mv_stair
    mv_plant
    mv_umbrella
    mv_matchbox
    mv_postcard
    mv_key_spare
    mv_empty_room
    mv_window_last
    mv_light
    mv_gas
    mv_shoes
    mv_door
    mv_key_return
    mv_mailbox
    mv_truck_go
    mv_walk
    mv_look_back
    mv_train
    mv_new_town
    mv_new_door
    mv_first_box
    mv_kettle_new
    mv_last
}

# ===== 番外編34: 放課後の教室 =====

scene_34() {
    chapter_title "【番外編】 放課後の教室 — 斜めの光と白墨の粉のなかで、ひと学期が過ぎていく"

    cr_cover
    cr_bell
    cr_footsteps
    cr_slant
    cr_chalk_dust
    cr_board_remains
    cr_eraser
    cr_chalk_stub
    cr_chairs
    cr_desk_rows
    cr_pencil_case
    cr_case_inside
    cr_roster
    cr_roster_flip
    cr_band_far
    cr_band_scale
    cr_window_ajar
    cr_curtain
    cr_playground
    cr_petal
    cr_clock
    cr_second_hand
    cr_rain
    cr_umbrella_stand
    cr_wet_chalk
    cr_seat_change
    cr_desk_star
    cr_bulletin
    cr_vase
    cr_lost_found
    cr_case_gone
    cr_summer_heat
    cr_fan
    cr_cicada
    cr_caretaker_keys
    cr_caretaker_nod
    cr_countdown
    cr_big_clean
    cr_lockers
    cr_autumn_light
    cr_band_piece
    cr_leaves
    cr_cold_frame
    cr_roster_round
    cr_early_dusk
    cr_term_end
    cr_dust_settle
    cr_band_end
    cr_keys_near
    cr_last
}

# ===== 番外編35: 夜の図書館 =====

scene_35() {
    chapter_title "【番外編】 夜の図書館 — 返却口の音から、最後の灯りが落ちるまで"

    lb_cover
    lb_entrance
    lb_carpet
    lb_hush
    lb_lamp
    lb_chair_pulled
    lb_return_chute
    lb_return_cart
    lb_stamp_pad
    lb_date_stamp
    lb_spines
    lb_ladder_rail
    lb_ladder_step
    lb_skylight
    lb_rain
    lb_drops
    lb_returned_book
    lb_note
    lb_note_text
    lb_note_back
    lb_patron
    lb_page_turn
    lb_closing_clock
    lb_announce
    lb_counter
    lb_step_stool
    lb_globe
    lb_paper_rack
    lb_dictionary
    lb_card_drawer
    lb_heater
    lb_wet_coat
    lb_bookmark_cord
    lb_reshelving
    lb_shelf_gap
    lb_switch_panel
    lb_first_off
    lb_second_off
    lb_last_patron
    lb_nod
    lb_borrow
    lb_door_out
    lb_lamp_off
    lb_after_lamp
    lb_shelves_off
    lb_dark_ladder
    lb_rain_soft
    lb_flashlight
    lb_exit_sign
    lb_last
}

# ===== ボーナスモード: カンチ連呼 =====

kanchi_loop() {
    clear 2>/dev/null || true
    echo ""
    echo -e "${C_SCENE}  ★ カンチ連呼モード ★${C_RESET}"
    echo ""
    narrate "リカが止まらない！！"
    echo ""

    local kanchi_list=(
        "カンチ！"
        "カンチ…"
        "ねえ、カンチ。"
        "カンチってば！"
        "カンチ〜！ こっち、こっち！"
        "カ・ン・チ！"
        "カンチ、ネクタイ曲がってる！"
        "カンチ、お弁当、全部食べてくれたでしょ？"
        "カンチ、砂糖はふたつだよね？"
        "カンチ、海、見に行こう！"
        "カンチ、電話に出てよ！"
        "カンチ！待って！"
        "カンチ！好きだよ！"
        "カンチ！バカ！"
        "カンチ！振り向いて！"
        "カンチ！置いてかないで！"
        "カンチ！いってらっしゃい！"
        "カンチ！！！！！！"
        "カンチ……（笑）"
    )

    for line in "${kanchi_list[@]}"; do
        transcript_line "リカ：$line"
        echo -ne "  ${C_RIKA}リカ：${C_RESET}"
        typewriter "$line" 0.08 "$C_RIKA"
        pause "0.$(( RANDOM % 4 + 2 ))"
    done

    echo ""
    flash_text "― リカの「カンチ！」は、永遠に続く ―" "$C_HEART" 3
    echo ""
}

# ===== 自己診断（--check） =====

declare g_check_tmp=""

# 子プロセスで高速再生し、異常終了やシェルのエラー文言がないか確認する
run_check() {
    local out="$1"
    shift
    TLS_OPTS="" TERM="${TERM:-dumb}" bash "${BASH_SOURCE[0]}" --fast --no-color "$@" >"$out" 2>&1 || return 1
    ! grep -qE 'unbound variable|command not found|syntax error|: line [0-9]+:' "$out"
}

# 診断の結果を 1 件ずつ表示する（--quiet のときは表示せず、要約だけにする）
check_report() {
    if [[ "$g_quiet" != true ]]; then
        printf '  %s  %s  %s\n' "$1" "$2" "$3"
    fi
}

# 終了コード: すべて OK なら 0、NG が 1 件でもあれば 1
check_all() {
    local idx n ng=0 total=0 ng_list=""
    g_check_tmp=$(mktemp)
    for idx in "${!SCENES[@]}"; do
        n=$((idx + 1))
        total=$((total + 1))
        if run_check "$g_check_tmp" --scene "$n"; then
            check_report OK "$n" "${SCENE_TITLES[$idx]}"
        else
            check_report NG "$n" "${SCENE_TITLES[$idx]}"
            ng=$((ng + 1))
            ng_list+="${ng_list:+,}${n}"
        fi
    done
    total=$((total + 1))
    if run_check "$g_check_tmp" --loop; then
        check_report OK - "カンチ連呼モード (--loop)"
    else
        check_report NG - "カンチ連呼モード (--loop)"
        ng=$((ng + 1))
        ng_list+="${ng_list:+,}loop"
    fi
    echo "診断結果: ${total} 件中 ${ng} 件が NG"
    if (( ng > 0 )); then
        if [[ "$g_quiet" == true ]]; then
            echo "NG: ${ng_list}"
        fi
        exit 1
    fi
}

# ===== カラーテーマ（--theme） =====

declare g_theme="classic"

# 選んだテーマの配色に差し替え、色定数を readonly にする（起動時に 1 度だけ呼ぶ）
apply_theme() {
    case "$g_theme" in
        classic)
            ;;
        night)
            C_RIKA='\033[38;5;177m'; C_KANCHI='\033[38;5;75m'; C_NARR='\033[38;5;246m'
            C_SCENE='\033[38;5;179m'; C_HEART='\033[38;5;167m'; C_TITLE='\033[38;5;111m'
            C_PINK='\033[38;5;176m'; C_SKY='\033[38;5;110m'; C_SUNSET='\033[38;5;172m'
            C_NIGHT='\033[38;5;61m'; C_GOLD='\033[38;5;222m'; C_SAKURA='\033[38;5;182m'
            C_TEAR='\033[38;5;110m'; C_SHADOW='\033[38;5;238m'; C_NEON='\033[38;5;134m'
            C_SATOMI='\033[38;5;180m'; C_MIKAMI='\033[38;5;72m'
            ;;
        sepia)
            C_RIKA='\033[38;5;174m'; C_KANCHI='\033[38;5;137m'; C_NARR='\033[38;5;180m'
            C_SCENE='\033[38;5;178m'; C_HEART='\033[38;5;131m'; C_TITLE='\033[38;5;180m'
            C_PINK='\033[38;5;181m'; C_SKY='\033[38;5;144m'; C_SUNSET='\033[38;5;172m'
            C_NIGHT='\033[38;5;95m'; C_GOLD='\033[38;5;179m'; C_SAKURA='\033[38;5;181m'
            C_TEAR='\033[38;5;151m'; C_SHADOW='\033[38;5;241m'; C_NEON='\033[38;5;139m'
            C_SATOMI='\033[38;5;223m'; C_MIKAMI='\033[38;5;101m'
            ;;
    esac
    readonly C_RIKA C_KANCHI C_NARR C_SCENE C_HEART C_TITLE C_PINK C_SKY \
        C_SUNSET C_NIGHT C_GOLD C_SAKURA C_TEAR C_SHADOW C_NEON C_SATOMI C_MIKAMI
}

# ===== 台本の書き出し（--transcript） =====

declare g_transcript_file=""
declare g_force=false

# 台本ファイルを開く。既存ファイルは --force なしでは上書きしない
open_transcript() {
    local file="$g_transcript_file"
    if [[ -d "$file" ]]; then
        echo "エラー: --transcript にはファイルを指定してください（ディレクトリです）: ${file}" >&2
        exit 1
    fi
    if [[ "$g_force" == true ]]; then
        if ! { exec {g_transcript_fd}>|"$file"; } 2>/dev/null; then
            g_transcript_fd=""
            echo "エラー: 台本ファイルを開けません: ${file}" >&2
            exit 1
        fi
    else
        set -o noclobber
        if ! { exec {g_transcript_fd}>"$file"; } 2>/dev/null; then
            set +o noclobber
            g_transcript_fd=""
            echo "エラー: 台本ファイルを作成できません（既存のファイルは --force で上書き。保存先のフォルダも確認してください）: ${file}" >&2
            exit 1
        fi
        set +o noclobber
    fi
    transcript_line "東京ラブストーリー 台本 (v${VERSION})"
    transcript_line ""
}

# ===== ステップ再生（--step） =====

declare g_step=false

# 場面（beat_* / m_* / s_*）の直前で、キー入力を待つ。q で終了。常に 0 を返す
step_hook() {
    local key=""
    if [[ "$BASH_COMMAND" =~ ^(beat|m|s|r|d|c|g|h|i|j|k|l|n|o|p|q|t|u|v|w|y|f|b|e|x|z|sn|mv|cr|lb)_[a-z0-9_]+$ && "$BASH_COMMAND" != "beat_divider" ]]; then
        printf '\033[2m  ── 何かキーで次の場面へ（q で終了） ──\033[0m\n' >&2
        if ! read -rsn1 key </dev/tty; then
            key="q"
        fi
        if [[ "$key" == "q" || "$key" == "Q" ]]; then
            exit 0
        fi
    fi
    return 0
}

# 場面ごとの一時停止を有効にする（端末でのみ使用可）
enable_step() {
    if [[ ! -t 0 || ! -t 1 ]]; then
        echo "エラー: --step は端末（対話環境）でのみ使用できます" >&2
        exit 1
    fi
    set -T
    trap step_hook DEBUG
}

# ===== シーン選択メニュー（--menu） =====

# シーンを選んで再生する（端末でのみ動作。q で終了）
# 選び方は2通り: 番号を入力する（2桁以上は続けて打つか、Enter で確定）、または 1 文字のキーを押す
# 1 文字のキー: 1〜9 番は数字、10 番目以降は英小文字（a=10, b=11, ...。q は終了に使うので飛ばす）
# キーの足りない後ろのシーンは、番号入力だけで選べる
declare -r MENU_KEYS="123456789abcdefghijklmnoprstuvwxyz"

# 文字列の表示幅（半角=1、全角=2）を返す
menu_text_width() {
    local s="$1" i ch code width=0
    for ((i = 0; i < ${#s}; i++)); do
        ch="${s:i:1}"
        printf -v code '%d' "'$ch"
        if (( code < 128 )); then
            width=$((width + 1))
        else
            width=$((width + 2))
        fi
    done
    echo "$width"
}

# メニューの 1 項目（番号・キー・短い題名）を、指定の表示幅にそろえて返す
menu_cell() {
    local idx="$1" cell_width="$2" key short pad w cell
    key="-"
    if (( idx < ${#MENU_KEYS} )); then
        key="${MENU_KEYS:idx:1}"
    fi
    short="${SCENE_TITLES[$idx]%% — *}"
    if (( cell_width > 0 )); then
        # 長い題名は、列の幅に収まるまで切って「…」を付ける
        while (( $(menu_text_width "$short") > cell_width - 8 )); do
            short="${short%…}"
            short="${short%?}"
            short+="…"
        done
    fi
    printf -v cell '%2d %s %s' "$((idx + 1))" "$key" "$short"
    w=$(menu_text_width "$cell")
    if (( w < cell_width )); then
        printf -v pad '%*s' "$((cell_width - w))" ""
        cell+="$pad"
    fi
    printf '%s' "$cell"
}

# メニューを表示する（シーンが多いときは、幅が足りれば 2 列にする）
show_menu_list() {
    local total="${#SCENES[@]}" cols="${COLUMNS:-}" rows idx right
    if [[ -z "$cols" ]]; then
        cols=$(tput cols 2>/dev/null || echo 80)
    fi
    echo ""
    echo -e "${C_TITLE}  ▼ 観たいシーンを選んでください ▼${C_RESET}"
    echo -e "${C_DIM}  番号を入力（Enter で確定）か、表のキーを 1 回押す。q で終了${C_RESET}"
    if (( total > 12 && cols >= 90 )); then
        rows=$(((total + 1) / 2))
        for ((idx = 0; idx < rows; idx++)); do
            right=$((idx + rows))
            if (( right < total )); then
                printf '  %s  %s\n' "$(menu_cell "$idx" 40)" "$(menu_cell "$right" 40)"
            else
                printf '  %s\n' "$(menu_cell "$idx" 40)"
            fi
        done
    else
        for ((idx = 0; idx < total; idx++)); do
            printf '  %s\n' "$(menu_cell "$idx" 0)"
        done
    fi
    echo "   q  終了"
}

# 選んだシーンを再生して、メニューに戻る前にキー待ちをする
menu_play_scene() {
    local idx="$1" key
    "${SCENES[$idx]}"
    echo ""
    echo -e "${C_DIM}  （何かキーを押すとメニューに戻ります）${C_RESET}"
    read -rsn1 key || return 1
}

run_menu() {
    if [[ ! -t 0 || ! -t 1 ]]; then
        echo "エラー: --menu は端末（対話環境）でのみ使用できます" >&2
        exit 1
    fi
    local key more num pos idx total="${#SCENES[@]}"
    while true; do
        show_menu_list
        if ! read -rsn1 key; then
            break
        fi
        case "$key" in
            q|Q)
                break
                ;;
            [0-9])
                num="$key"
                printf '%s' "$key"
                # 2 桁以上は続けて打つ（1 秒待つか、Enter で確定）
                while (( ${#num} < 4 )); do
                    if ! read -rsn1 -t 1 more; then
                        break
                    fi
                    [[ "$more" =~ ^[0-9]$ ]] || break
                    num+="$more"
                    printf '%s' "$more"
                done
                echo ""
                num=$((10#$num))
                if (( num >= 1 && num <= total )); then
                    menu_play_scene "$((num - 1))" || break
                else
                    echo -e "${C_DIM}  1〜${total} の番号で選んでください${C_RESET}"
                fi
                ;;
            [a-pr-z])
                # キーの位置がそのままシーンの位置になる
                pos="${MENU_KEYS%%"$key"*}"
                idx=${#pos}
                if (( idx < total )); then
                    menu_play_scene "$idx" || break
                fi
                ;;
            *)
                ;;
        esac
    done
}

# ===== 登場人物一覧（--cast） =====

# 登場人物を、セリフと同じ色で紹介する
show_cast() {
    echo ""
    echo -e "${C_TITLE}  ── 登場人物 ──${C_RESET}"
    echo ""
    echo -e "  ${C_RIKA}リカ${C_RESET}    赤名リカ。まっすぐで明るく、思ったことをそのまま口にする。「カンチ！」と呼ぶ人。"
    echo -e "  ${C_KANCHI}カンチ${C_RESET}  永尾完治。故郷に大切な人を残して上京した、不器用で優しい青年。"
    echo -e "  ${C_MIKAMI}三上${C_RESET}    同じ職場の同僚。口数は少ないが、二人のことをいつも静かに見ている。"
    echo -e "  ${C_SATOMI}さとみ${C_RESET}  カンチの故郷の人。遠い町から、手紙で季節の便りを送り続ける。"
    echo ""
    echo -e "${C_DIM}  （色はセリフの表示色と同じです。--theme で変えられます）${C_RESET}"
    echo ""
}

# ===== 使用方法 =====

show_usage() {
    cat <<EOF
使用方法: $PROG_NAME [オプション]

東京ラブストーリー形式でカンチを呼び続けるシェルスクリプト

オプション:
  -h, --help           このヘルプを表示
  -v, --version        バージョン情報を表示
  --loop               カンチ連呼モード（ボーナス）
  --scene <番号>       指定したシーンのみ実行 (1-${#SCENES[@]})。カンマ区切りで複数指定でき、指定した順に再生（例: 1,3,5）
  --from <番号>        指定したシーンから再生 (1-${#SCENES[@]})。番外編の番号なら --to 省略時は最後のシーンまで
  --to <番号>          指定したシーンまで再生 (1-${#SCENES[@]})
  --list               シーン一覧を表示
  --cast               登場人物の一覧を、セリフと同じ色で表示
  --credits            エンドクレジットだけを再生
  -q, --quiet          セリフと章見出しだけを表示（ナレーション・アート・演出を省く）。--check と併用すると結果の要約だけを表示
  --random-beat        場面（小さな出来事）をひとつ選んで再生（--seed で固定できる）
  --synopsis           シーンごとの一行あらすじを表示
  --check              全シーンと連呼モードを高速再生して OK/NG を表示（終了コード: すべて OK なら 0、NG があれば 1）
  --stats              シーン数・場面数・行数など、スクリプト自身から数えた統計を表示
  --verify-art         すべての art_* 関数の表示幅が 60 桁以内か検査（超えたものがあれば終了コード 1）
  --man                マニュアルページ風の説明を表示（man 形式の短い解説）
  --completion <シェル>  シェル補完スクリプトを標準出力へ出す（対応: bash。例: source <($PROG_NAME --completion bash)）
  --menu               シーンを選んで再生（端末のみ。番号を入力して選ぶか、1 文字のキーを押す。q で終了）
  --step               場面ごとにキー入力を待って進める（端末のみ。q で終了）
  --theme <名前>       配色テーマ (classic|night|sepia。既定は classic)
  --transcript <ファイル>  セリフとナレーションをテキストの台本として書き出す
  --force              --transcript の出力先が既存ファイルでも上書きする
  --repeat <回数>      再生するシーン（通し・--scene・--from/--to）を指定回数くり返す (1-9。既定は 1)
  --extras             番外編（シーン $((CORE_SCENE_COUNT + 1))〜${#SCENES[@]}）も通し再生に含める（--scene $((CORE_SCENE_COUNT + 1)) のように個別にも再生可）
  --fast               待機時間を省略して高速に再生
  --speed <倍率>       再生速度の倍率（2 で倍速、0.5 で半分。--fast 指定時は無効）
  --no-art             アスキーアートを表示しない
  --seed <数値>        雨やキラキラの乱数を固定して、毎回同じ表示にする (0-32767)
  --reduced-motion     点滅・雨・ハートなどの動く演出を静止表示にする
  --plain              --no-color --no-art --reduced-motion をまとめて指定
  --no-clear           画面をクリアしない（ログを残したいときやパイプ出力向け）
  --no-color           色指定を出力しない（環境変数 NO_COLOR でも有効）

環境変数:
  TLS_OPTS             既定のオプションを空白区切りで指定（例: TLS_OPTS="--fast --no-art"）。
                       コマンドラインの引数は TLS_OPTS より後に処理され、同じ項目は上書きされます。
                       値に空白は含められません（eval は使いません）。

補足:
  端末の幅が 60 桁未満のときは、アスキーアートを自動で省略します。
  --scene と --from/--to は同時に指定できません。
  シーン $((CORE_SCENE_COUNT + 1))〜${#SCENES[@]} は番外編です。通し再生には --extras を付けたときだけ含まれます。

例:
  $PROG_NAME                      # フル再生
  $PROG_NAME --loop               # カンチ連呼モード
  $PROG_NAME --scene 4            # シーン4のみ
  $PROG_NAME --scene 1,3,5        # シーン1・3・5を、この順に続けて再生
  $PROG_NAME --from 2 --to 4      # シーン2〜4を続けて再生
  $PROG_NAME --from 7             # 番外編をシーン7から最後まで再生
  $PROG_NAME --scene 5 --repeat 3 # 最終話を 3 回くり返す
  $PROG_NAME --fast               # 待ち時間なしでフル再生
  $PROG_NAME --speed 2 --no-art   # 倍速・アートなしで再生
  $PROG_NAME --plain --fast       # 色・アート・点滅なしで素朴に再生
  $PROG_NAME --no-clear --scene 1 # 画面をクリアせずに再生
  $PROG_NAME --seed 7 --scene 3   # 乱数を固定して第3話を再生
  $PROG_NAME --extras             # 番外編（三上・さとみ・リカの手帳）まで通して再生
  $PROG_NAME --scene 7            # 番外編「三上の視点」だけ再生
  $PROG_NAME --scene 9            # 番外編「リカの手帳」だけ再生
  $PROG_NAME --scene 10           # 番外編「カンチの日記」だけ再生
  $PROG_NAME --scene 11           # 番外編「街のスケッチ」だけ再生
  $PROG_NAME --scene 12         # 番外編「少女のころのリカ」だけ再生
  $PROG_NAME --scene 13         # 番外編「少年のころのカンチ」だけ再生
  $PROG_NAME --scene 14         # 番外編「喫茶店の主人」だけ再生
  $PROG_NAME --scene 15         # 番外編「駅員の日誌」だけ再生
  $PROG_NAME --scene 16         # 番外編「手紙の旅」だけ再生
  $PROG_NAME --scene 17         # 番外編「傘の旅」だけ再生
  $PROG_NAME --scene 18         # 番外編「新聞配達の朝」だけ再生
  $PROG_NAME --scene 19         # 番外編「窓辺の植木鉢」だけ再生
  $PROG_NAME --scene 20         # 番外編「公園のベンチ」だけ再生
  $PROG_NAME --scene 21         # 番外編「ラジオの夜」だけ再生
  $PROG_NAME --scene 22         # 番外編「古い写真館」だけ再生
  $PROG_NAME --scene 23         # 番外編「商店街の夕暮れ」だけ再生
  $PROG_NAME --scene 24         # 番外編「銭湯の湯気」だけ再生
  $PROG_NAME --scene 25         # 番外編「終電後の改札」だけ再生
  $PROG_NAME --scene 26         # 番外編「屋上の洗濯物」だけ再生
  $PROG_NAME --scene 27         # 番外編「古本屋の午後」だけ再生
  $PROG_NAME --scene 28         # 番外編「夜行バスの窓」だけ再生
  $PROG_NAME --scene 29         # 番外編「縁側の夏」だけ再生
  $PROG_NAME --scene 30         # 番外編「港の朝市」だけ再生
  $PROG_NAME --scene 31         # 番外編「灯台守の手紙」だけ再生
  $PROG_NAME --scene 32         # 番外編「雪の朝」だけ再生
  $PROG_NAME --scene 33         # 番外編「引っ越しの日」だけ再生
  $PROG_NAME --scene 34         # 番外編「放課後の教室」だけ再生
  $PROG_NAME --scene 35         # 番外編「夜の図書館」だけ再生
  $PROG_NAME --check              # 全シーンの自己診断
  $PROG_NAME --cast               # 登場人物の紹介
  $PROG_NAME --credits            # エンドクレジットだけを再生
  $PROG_NAME --quiet --fast --scene 5 # セリフだけを追う
  $PROG_NAME --random-beat --seed 3   # ランダムな場面をひとつ（seed 固定）
  $PROG_NAME --menu               # メニューからシーンを選んで再生
  $PROG_NAME --step --scene 1     # 場面ごとにキーを押して進める
  $PROG_NAME --theme sepia --scene 6   # セピア調の配色でエピローグを再生
  $PROG_NAME --fast --transcript script.txt   # 台本を script.txt に書き出す
  NO_COLOR=1 $PROG_NAME           # 色なしで再生
  TLS_OPTS="--no-art --seed 7" $PROG_NAME --scene 3   # 既定オプションを環境変数で指定

EOF
}

# ===== シェル補完（--completion） =====

# 補完の候補にするオプション一覧（新しいオプションを足したらここにも足す）
declare -a COMPLETION_OPTIONS=(
    -h --help -v --version -q --loop --scene --from --to --list --cast --credits
    --quiet --random-beat --synopsis --check --repeat --verify-art --stats --man --completion --menu --step --theme
    --transcript --force --extras --fast --speed --no-art --seed --reduced-motion
    --plain --no-clear --no-color
)

# bash 用の補完スクリプトを標準出力へ出す（eval は使わない。出力を source して使う）
print_completion() {
    local shell_name="$1"
    case "$shell_name" in
        bash)
            ;;
        *)
            echo "エラー: --completion が対応しているのは bash のみです: ${shell_name}" >&2
            exit 1
            ;;
    esac
    local scene_numbers="" idx
    for idx in "${!SCENES[@]}"; do
        scene_numbers+="$((idx + 1)) "
    done
    cat <<EOF
# ${PROG_NAME} の bash 補完（source <(${PROG_NAME} --completion bash) で有効になります）
_tokyo_love_story_complete() {
    local cur prev
    cur="\${COMP_WORDS[COMP_CWORD]}"
    prev=""
    if (( COMP_CWORD > 0 )); then
        prev="\${COMP_WORDS[COMP_CWORD-1]}"
    fi
    case "\$prev" in
        --scene|--from|--to)
            COMPREPLY=( \$(compgen -W "${scene_numbers}" -- "\$cur") )
            return 0
            ;;
        --theme)
            COMPREPLY=( \$(compgen -W "classic night sepia" -- "\$cur") )
            return 0
            ;;
        --completion)
            COMPREPLY=( \$(compgen -W "bash" -- "\$cur") )
            return 0
            ;;
        --transcript)
            COMPREPLY=( \$(compgen -f -- "\$cur") )
            return 0
            ;;
        --repeat)
            COMPREPLY=( \$(compgen -W "1 2 3 4 5 6 7 8 9" -- "\$cur") )
            return 0
            ;;
        --speed|--seed)
            return 0
            ;;
    esac
    COMPREPLY=( \$(compgen -W "${COMPLETION_OPTIONS[*]}" -- "\$cur") )
    return 0
}
complete -F _tokyo_love_story_complete ${PROG_NAME} tokyo_love_story.sh
EOF
}

# ===== マニュアル表示（--man） =====

# man ページ風の短い解説を標準出力へ出す
show_man() {
    cat <<EOF
${PROG_NAME}(6)                    ゲームと娯楽                    ${PROG_NAME}(6)

名前
    ${PROG_NAME} - 赤名リカがカンチを呼び続ける、東京ラブストーリー風シェルスクリプト

書式
    ${PROG_NAME} [オプション]

説明
    リカとカンチの物語を、端末の上で再生します。何も指定しなければ、
    第1話から最終話、エピローグまでを通して再生します。番外編
    （三上・さとみ・リカの手帳など）は --extras を付けると通し再生に含まれます。

主なオプション
    --scene <番号>     指定したシーンだけを再生します。
    --from/--to <番号> 指定した範囲のシーンを続けて再生します。
    --list, --synopsis シーンの一覧、一行あらすじを表示します。
    --fast, --speed    待ち時間を省く、または再生速度を変えます。
    --no-color, --no-art, --reduced-motion, --plain
                       色・アート・動く演出を控えます。
    --check            全シーンの自己診断（NG があれば終了コード 1）。
    --menu             一覧からシーンを選んで再生します（番号入力、または 1 文字のキー）。
    --completion bash  bash 補完スクリプトを出力します。

環境変数
    NO_COLOR           設定すると色を出力しません。
    TLS_OPTS           既定のオプションを空白区切りで指定します。

終了ステータス
    0   正常終了
    1   オプションや値の誤り、--check での NG
    130 Ctrl-C による中断

関連
    詳しい一覧は --help を参照してください。

バージョン ${VERSION}
EOF
}

# ===== 統計表示（--stats） =====

# シーン関数の中から呼ばれている場面（beat_ / m_ / s_ / r_ で始まる関数）の数を数える
count_scene_beats() {
    local fn="$1" line count=0
    while IFS= read -r line; do
        # declare -f の出力では、各行が「    関数名;」の形になる（関数の最後の行だけ「;」がつかない）
        if [[ "$line" =~ ^[[:space:]]+(beat|m|s|r|d|c|g|h|i|j|k|l|n|o|p|q|t|u|v|w|y|f|b|e|x|z|sn|mv|cr|lb)_[a-z0-9_]+\;?$ && "$line" != *beat_divider* ]]; then
            count=$((count + 1))
        fi
    done < <(declare -f "$fn")
    echo "$count"
}

# スクリプト自身を読んで、シーン・場面・アート・行数を数えて表示する
show_stats() {
    local idx n fn beats total_beats=0 art_count=0 name total_lines
    echo "統計（${PROG_NAME} version ${VERSION}）"
    for idx in "${!SCENES[@]}"; do
        n=$((idx + 1))
        fn="${SCENES[$idx]}"
        beats=$(count_scene_beats "$fn")
        total_beats=$((total_beats + beats))
        printf '  シーン %2d  %-10s 場面 %3d  %s\n' "$n" "$fn" "$beats" "${SCENE_TITLES[$idx]}"
    done
    while IFS= read -r name; do
        if [[ "$name" == art_* && "$name" != art_enabled ]]; then
            art_count=$((art_count + 1))
        fi
    done < <(compgen -A function)
    total_lines=$(wc -l < "${BASH_SOURCE[0]}")
    echo "  シーン数      : ${#SCENES[@]}（通常 ${CORE_SCENE_COUNT} + 番外編 $((${#SCENES[@]} - CORE_SCENE_COUNT))）"
    echo "  場面（呼び出し）: ${total_beats}"
    echo "  アート関数    : ${art_count}"
    echo "  スクリプト行数: ${total_lines}"
}

# ===== アート幅の検査（--verify-art） =====

# アートの最大幅（端末が 60 桁以上のときだけ表示するため、行頭の余白を含めて 60 桁以内にする）
declare -ri ART_MAX_COLUMNS=60

# 1 行の表示幅を g_display_width に入れる（全角など幅の広い文字は 2 桁、それ以外は 1 桁。制御文字は数えない）
declare -i g_display_width=0
measure_display_width() {
    local text="$1" ch cp
    local -i width=0 i
    g_display_width=0
    for ((i = 0; i < ${#text}; i++)); do
        ch="${text:i:1}"
        printf -v cp '%d' "'$ch"
        if (( (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0x2E80 && cp <= 0x303E) \
            || (cp >= 0x3041 && cp <= 0x33FF) || (cp >= 0x3400 && cp <= 0x4DBF) \
            || (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0xAC00 && cp <= 0xD7A3) \
            || (cp >= 0xF900 && cp <= 0xFAFF) || (cp >= 0xFE30 && cp <= 0xFE6F) \
            || (cp >= 0xFF01 && cp <= 0xFF60) || (cp >= 0xFFE0 && cp <= 0xFFE6) \
            || cp == 0x2728 || cp == 0x2B50 \
            || (cp >= 0x1F300 && cp <= 0x1F64F) || (cp >= 0x1F900 && cp <= 0x1F9FF) )); then
            width=$((width + 2))
        elif (( cp >= 0x20 )); then
            width=$((width + 1))
        fi
    done
    g_display_width=$width
}

# すべての art_* 関数を実行し、各行の表示幅が上限以内かを調べる（超過があれば終了コード 1）
verify_art() {
    # 文字数で数えるため、UTF-8 でないロケールのときは C.UTF-8 に切り替える
    local LC_ALL="${LC_ALL:-C.UTF-8}"
    if [[ "${LC_ALL,,}" != *utf-8* && "${LC_ALL,,}" != *utf8* ]]; then
        LC_ALL="C.UTF-8"
    fi
    local name out line widest ng=0 total=0
    local -a names=()
    while IFS= read -r name; do
        if [[ "$name" == art_* && "$name" != art_enabled ]]; then
            names+=("$name")
        fi
    done < <(compgen -A function | sort)
    for name in "${names[@]}"; do
        total=$((total + 1))
        out=$(COLUMNS=200 g_no_art=false g_quiet=false g_fast=true "$name" 2>/dev/null || true)
        out="${out//$'\033'\[*([0-9;?])[A-Za-z]/}"
        widest=0
        while IFS= read -r line; do
            measure_display_width "$line"
            if (( g_display_width > widest )); then
                widest=$g_display_width
            fi
        done <<< "$out"
        if (( widest > ART_MAX_COLUMNS )); then
            printf '  NG  %-24s 最大 %d 桁（上限 %d 桁）\n' "$name" "$widest" "$ART_MAX_COLUMNS"
            ng=$((ng + 1))
        else
            printf '  OK  %-24s 最大 %d 桁\n' "$name" "$widest"
        fi
    done
    echo "アート検査: ${total} 件中 ${ng} 件が上限（${ART_MAX_COLUMNS} 桁）超え"
    if (( ng > 0 )); then
        exit 1
    fi
}

# ===== 引数解析 =====

# グローバル変数として設定
declare g_mode="full"
declare g_scene_num=""
declare g_from=""
declare g_to=""
declare g_seed=""
declare g_completion_shell=""
declare -i g_repeat=1
# 引数の出どころ（不明なオプションのエラー表示に使う）
declare g_opt_source="コマンドライン"

# シーン一覧（順番どおりに再生される）
declare -a SCENES=(scene_1 scene_2 scene_3 scene_4 scene_5 epilogue scene_7 scene_8 scene_9 scene_10 scene_11 scene_12 scene_13 scene_14 scene_15 scene_16 scene_17 scene_18 scene_19 scene_20 scene_21 scene_22 scene_23 scene_24 scene_25 scene_26 scene_27 scene_28 scene_29 scene_30 scene_31 scene_32 scene_33 scene_34 scene_35)
# 通常の再生に含めるシーン数（これより後ろは --extras のときだけ再生する番外編）
declare -ri CORE_SCENE_COUNT=6
declare g_extras=false
declare -a SCENE_TITLES=(
    "第1話 出会い — 東京の街で"
    "第2話 追いかけて — 渋谷の交差点"
    "第3話 夜の電話 — 別れと再会"
    "第4話 さよなら — 駅のホーム"
    "最終話 カンチ！カンチ！カンチ！"
    "エピローグ 東京、いつかの夏の終わりに"
    "番外編 三上の視点 — 言わなかったこと"
    "番外編 さとみの手紙 — 遠い町から"
    "番外編 リカの手帳 — 余白に書いたこと"
    "番外編 カンチの日記 — 書かれたことと、書かれなかったこと"
    "番外編 街のスケッチ — 名前を呼ばれない街の、ひとまわり"
    "番外編 少女のころのリカ — ひとつずつ、積もっていったもの"
    "番外編 少年のころのカンチ — 缶のなかにしまったもの"
    "番外編 喫茶店の主人 — カウンターの内側から見ていたこと"
    "番外編 駅員の日誌 — 毎日書かれ、毎日少しだけ違った一行"
    "番外編 手紙の旅 — 一枚の葉書が、誰かの手に届くまで"
    "番外編 傘の旅 — 紺色の一本が、雨のなかを通りぬけたこと"
    "番外編 新聞配達の朝 — 夜と朝のあいだを、自転車で走りぬける"
    "番外編 窓辺の植木鉢 — 小さな鉢が、四つの季節をすごすこと"
    "番外編 公園のベンチ — 一年のあいだ、ひとつの席が見つづけたもの"
    "番外編 ラジオの夜 — 台所の小さな箱から聞こえてくる声"
    "番外編 古い写真館 — 路地の奥で、いくつもの顔を受けとめてきた部屋"
    "番外編 商店街の夕暮れ — 屋根の下の、ひと晩と、ひと巡りの季節"
    "番外編 銭湯の湯気 — 路地の奥で、ひと巡りの季節をあたためてきた湯"
    "番外編 終電後の改札 — 最後の電車のあと、夜の番をする扉"
    "番外編 屋上の洗濯物 — 二本の支柱のあいだで、ひと巡りの季節を干してきた紐"
    "番外編 古本屋の午後 — 光とほこりと背表紙のあいだを流れる、ひと巡りの季節"
    "番外編 夜行バスの窓 — ひとつの窓の向こうを、夜が通り過ぎて朝になるまで"
    "番外編 縁側の夏 — 風鈴と西瓜と夕立のあいだを、ひと夏が過ぎていく板の上"
    "番外編 港の朝市 — 氷と網とかもめのあいだで、朝が売り切れるまで"
    "番外編 灯台守の手紙 — 宛名のない便せんに、ひと巡りの季節を書きとめる"
    "番外編 雪の朝 — 音が消えた街に、湯気と足跡だけが残るころ"
    "番外編 引っ越しの日 — からっぽの部屋に、六つのものを連れていく"
    "番外編 放課後の教室 — 斜めの光と白墨の粉のなかで、ひと学期が過ぎていく"
    "番外編 夜の図書館 — 返却口の音から、最後の灯りが落ちるまで"
)

# --from / --to の値が 1〜シーン数の整数か確認する
validate_scene_number() {
    local opt="$1" value="$2"
    if ! [[ "$value" =~ ^[0-9]+$ ]] || (( 10#$value < 1 || 10#$value > ${#SCENES[@]} )); then
        echo "エラー: ${opt} は 1〜${#SCENES[@]} の番号で指定してください: ${value}" >&2
        exit 1
    fi
}

# 各シーンの一行あらすじ（SCENES / SCENE_TITLES と同じ順序）
declare -a SCENE_SYNOPSES=(
    "夕立のあとの新宿。道を尋ねてきた青年に、リカはその場で「カンチ」と呼びかける。"
    "同じ職場で顔を合わせるうちに距離は縮まるが、カンチの心には故郷の人がいる。"
    "雨の夜の電話。言えない気持ちが、受話器の両側で静かに積もっていく。"
    "旅立ちの日の駅のホーム。リカは笑って、小さな包みを手渡す。"
    "走り出したリカは、声が届くかどうかも分からないまま、名前を呼び続ける。"
    "それから何年も経った秋。一枚の絵葉書が、あの夏をそっと呼び戻す。"
    "同じ職場で、二人を静かに見守っていた三上。口にしなかった思いを、彼の目から辿る。"
    "遠い町で手紙を書き続けたさとみ。季節が巡るなかで、彼女が自分の足で立つまで。"
    "リカが鞄の底に入れていた小さな手帳。声に出さなかった言葉が、余白に残っている。"
    "カンチが誰にも見せなかった大学ノートの日記。書かれた一行と、書かれなかった一行。"
    "誰の台詞もない、東京の短い幕間。夜明け前から次の夜明けまで、街だけを静かに見つめる。"
    "東京へ来る前の、リカの小さな日々。台所の踏み台から駅のホームまで、季節ごとの出来事を静かにたどる。"
    "上京する前の、カンチの静かな少年時代。川沿いの道、小さなノート、そして駅のホームまで。"
    "街角の小さな喫茶店のマスターが見ていた、客たちの毎日。カップの湯気と、閉店後の静けさと、訊かないと決めたこと。"
    "ある駅の駅員が書き残した日誌。始発前の点検から、忘れ物の傘、季節のホーム、そして誰かを見送った夜まで。"
    "一枚の葉書が書かれ、ポストに落ち、夜の区分室と朝の道を抜けて、誰かの玄関に届くまでの旅。"
    "ある紺色の傘の一生。店の棚から持ち主の手へ、忘れ物の棚と小さな修理店を経て、また雨の中へ。"
    "新聞配達の一年。暗いうちに目覚め、自転車で同じ街を走りぬけ、雨も雪も、窓から振られる小さな手も、すべて朝の中にある。"
    "共同の部屋の窓辺に置かれた小さな植木鉢。水やり、雨、夏の日差し、植え替え、冬の眠り、そして最初の花まで。"
    "公園の隅の古いベンチが見ていた一年。朝露、花びら、にわか雨、夏の熱、落ちていた手袋、雪をのせた座面と、通りすぎていく人たち。"
    "台所の棚の小さなラジオ。雑音のなかから現れる穏やかな声、読まれる葉書、ずれていく周波数、そして朝の光が差すまでの、ひと晩。"
    "路地の奥の小さな写真館。背景幕の前の丸い腰かけ、フラッシュの光、暗室の赤い灯、引き出しの原板、そして閉店の朝までの、長い年月。"
    "夕方のアーケードに、一軒ずつ灯りがともるまで。豆腐売りの鈴、木箱の猫、祭りの提灯、停電の蝋燭、雪の朝、そして最後に灯る店。"
    "夕方の路地に煙突の煙がのぼり、のれんがゆれる。下駄箱、番台、桶の音、壁の山の絵、冷えた牛乳びん、冬至のゆず、そして閉店後の桶の塔まで、ひと巡りの季節。"
    "最終電車が去ったあとの駅で、尾灯、静まる改札、掃除のほうき、忘れもの、夜の猫、雨音、見回りの光、そして始発の朝までの、いくつもの夜。"
    "古い集合住宅の屋上に渡された一本の紐。春の風、雀、片方だけの靴下、取りこみの雨、夏の熱、秋のとんぼ、初霜、たるむ紐、小さな服が大きくなる列、そして空になった物干し竿まで、ひと巡りの季節。"
    "路地の角の小さな古本屋。戸のベル、光のなかのほこり、余白の鉛筆、見返しの献辞、値札シールの重なり、雨の日の湿った箱、夏の扇風機、冬のストーブ、そして閉店のシャッターまで、ひと巡りの午後。"
    "夜行バスの窓側の席から見るひと晩。乗車の列、倒す背もたれ、肩にもたれる見知らぬ人、サービスエリアの灯、くもる窓、タイヤの子守歌、トンネルのオレンジ、藍色の空、そして日の出と到着まで。"
    "古い家の縁側で過ごすひと夏。風鈴、西瓜の種、蚊取り線香、祖母のうちわ、夕立、ほたる、子どもの絵日記、そして最初の涼しい風が吹いて風鈴をしまうまで。"
    "夜明けの港で開く朝市のひと朝。氷の音、木箱の列、最初のかもめ、水揚げ、秤、呼び声、湯気の屋台、袋を提げた子ども、昼の汽笛、洗い流される床、庇をたたむまで。"
    "海辺の小さな灯台で、灯台守が一年のあいだに綴る手紙。レンズの磨き、補給船、嵐の夜の灯り、霧笛の返事、子どもの置いていった紙の舟、冬の小包、そして棚のものたちを書き写す最後の頁まで。"
    "雪が積もった朝のひと日。曇った窓、やかんの湯気、最初の足跡、雪かき、遅れる電車、パン屋の匂い、つらら、しずくの音、解けはじめる白まで。"
    "引っ越しの日のひと日。段ボールの山、壁の跡、トラックの到着、古い手帳と鍵、がらんどうの響き、戸が閉まる音、新しい町、新しい部屋に並べる六つのものまで。"
    "ひと学期のあいだの放課後の教室。斜めに差す光と白墨の粉、逆さの椅子、忘れ物の筆箱、当番表、遠い吹奏楽、少し開いた窓、壁の時計、用務員さんの鍵、戸が閉まるまで。"
    "雨の夜の図書館の閉館まで。返却口、机に残った灯り、絨毯の静けさ、スタンプ台、梯子のレール、天窓の雨、本に挟まれたメモ、最後の利用者、灯りが一つずつ消えていくまで。"
)

synopsis_scenes() {
    local idx note
    for idx in "${!SCENES[@]}"; do
        note=""
        if (( idx >= CORE_SCENE_COUNT )); then
            note="  （--extras で通し再生に含む）"
        fi
        printf '  %2d  %s%s\n        %s\n' "$((idx + 1))" "${SCENE_TITLES[$idx]}" "$note" "${SCENE_SYNOPSES[$idx]}"
    done
}

list_scenes() {
    local idx note
    for idx in "${!SCENES[@]}"; do
        note=""
        if (( idx >= CORE_SCENE_COUNT )); then
            note="  （--extras で通し再生に含む）"
        fi
        printf '  %2d  %s%s\n' "$((idx + 1))" "${SCENE_TITLES[$idx]}" "$note"
    done
    if (( ${#SCENES[@]} > CORE_SCENE_COUNT )); then
        echo ""
        echo "  番外編はシーン $((CORE_SCENE_COUNT + 1))〜${#SCENES[@]} です。"
        if [[ "$g_extras" == true ]]; then
            echo "  --extras が指定されているため、通し再生に含まれます。"
        else
            echo "  通し再生に含めるには --extras を付けます（--scene <番号> なら個別に再生できます）。"
        fi
    fi
}

parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                show_usage
                exit 0
                ;;
            -v|--version)
                echo "$PROG_NAME version $VERSION"
                exit 0
                ;;
            --loop)
                g_mode="loop"
                shift
                ;;
            --fast)
                g_fast=true
                shift
                ;;
            --no-color)
                g_no_color=true
                shift
                ;;
            --no-clear)
                g_no_clear=true
                shift
                ;;
            --from)
                [[ $# -lt 2 ]] && { echo "エラー: --from には番号が必要です (1-${#SCENES[@]})" >&2; exit 1; }
                g_from="$2"
                shift 2
                ;;
            --to)
                [[ $# -lt 2 ]] && { echo "エラー: --to には番号が必要です (1-${#SCENES[@]})" >&2; exit 1; }
                g_to="$2"
                shift 2
                ;;
            --no-art)
                g_no_art=true
                shift
                ;;
            --seed)
                if [[ $# -lt 2 ]] || ! [[ "$2" =~ ^[0-9]+$ ]] || (( 10#$2 > 32767 )); then
                    echo "エラー: --seed には 0〜32767 の整数が必要です" >&2
                    exit 1
                fi
                g_seed="$2"
                shift 2
                ;;
            --reduced-motion)
                g_reduced_motion=true
                shift
                ;;
            --plain)
                g_no_color=true
                g_no_art=true
                g_reduced_motion=true
                shift
                ;;
            --speed)
                if [[ $# -lt 2 ]] || ! [[ "$2" =~ ^[0-9]+(\.[0-9]+)?$ ]] \
                    || ! awk -v s="$2" 'BEGIN { exit !(s > 0) }'; then
                    echo "エラー: --speed には 0 より大きい数値が必要です (例: 2, 0.5)" >&2
                    exit 1
                fi
                g_speed="$2"
                shift 2
                ;;
            --list)
                g_mode="list"
                shift
                ;;
            --cast)
                g_mode="cast"
                shift
                ;;
            --credits)
                g_mode="credits"
                shift
                ;;
            --random-beat)
                g_mode="random_beat"
                shift
                ;;
            -q|--quiet)
                g_quiet=true
                shift
                ;;
            --check)
                g_mode="check"
                shift
                ;;
            --extras)
                g_extras=true
                shift
                ;;
            --verify-art)
                g_mode="verify_art"
                shift
                ;;
            --repeat)
                if [[ $# -lt 2 ]] || ! [[ "$2" =~ ^[1-9]$ ]]; then
                    echo "エラー: --repeat には 1〜9 の整数が必要です" >&2
                    exit 1
                fi
                g_repeat="$2"
                shift 2
                ;;
            --stats)
                g_mode="stats"
                shift
                ;;
            --man)
                g_mode="man"
                shift
                ;;
            --completion)
                if [[ $# -lt 2 ]]; then
                    echo "エラー: --completion にはシェル名が必要です (bash)" >&2
                    exit 1
                fi
                g_completion_shell="$2"
                g_mode="completion"
                shift 2
                ;;
            --menu)
                g_mode="menu"
                shift
                ;;
            --step)
                g_step=true
                shift
                ;;
            --transcript)
                if [[ $# -lt 2 || -z "$2" ]]; then
                    echo "エラー: --transcript にはファイル名が必要です" >&2
                    exit 1
                fi
                if [[ "$2" == *$'\n'* || "$2" == *$'\r'* ]]; then
                    echo "エラー: --transcript のファイル名に改行は使用できません" >&2
                    exit 1
                fi
                g_transcript_file="$2"
                shift 2
                ;;
            --force)
                g_force=true
                shift
                ;;
            --theme)
                if [[ $# -lt 2 ]] || ! [[ "$2" =~ ^(classic|night|sepia)$ ]]; then
                    echo "エラー: --theme には classic / night / sepia のいずれかが必要です" >&2
                    exit 1
                fi
                g_theme="$2"
                shift 2
                ;;
            --synopsis)
                g_mode="synopsis"
                shift
                ;;
            --scene)
                [[ $# -lt 2 ]] && { echo "エラー: --scene には番号が必要です (1-${#SCENES[@]})" >&2; exit 1; }
                g_scene_num="$2"
                g_mode="scene"
                shift 2
                ;;
            *)
                echo "不明なオプション: $1 （${g_opt_source}）" >&2
                show_usage
                exit 1
                ;;
        esac
    done
}

# ===== 終了処理 =====

# 終了時にカーソルと文字色を元に戻す（Ctrl-C で中断しても端末が崩れないようにする）
cleanup() {
    if [[ -n "$g_check_tmp" ]]; then
        rm -f "$g_check_tmp"
    fi
    if [[ -t 1 ]]; then
        printf '\033[?25h'
        if [[ "$g_no_color" != true ]]; then
            printf '\033[0m'
        fi
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ===== メイン処理 =====

# 渡されたシーン関数を順に再生する。--repeat の回数だけ全体をくり返す
play_sequence() {
    local pass fn
    for ((pass = 1; pass <= g_repeat; pass++)); do
        if (( g_repeat > 1 )); then
            echo -e "${C_DIM}  ── ${pass}/${g_repeat} 回目 ──${C_RESET}"
        fi
        for fn in "$@"; do
            "$fn"
        done
    done
}

main() {
    # 環境変数 TLS_OPTS の既定オプションを先に解釈する（eval は使わず、空白で分割するだけ）
    if [[ -n "${TLS_OPTS:-}" ]]; then
        if [[ "$TLS_OPTS" == *$'\n'* || "$TLS_OPTS" == *$'\r'* ]]; then
            echo "エラー: TLS_OPTS に改行は使用できません" >&2
            exit 1
        fi
        local -a env_opts=()
        read -r -a env_opts <<< "$TLS_OPTS" || true
        g_opt_source="環境変数 TLS_OPTS"
        parse_arguments ${env_opts[@]+"${env_opts[@]}"}
        g_opt_source="コマンドライン"
    fi
    parse_arguments "$@"
    apply_theme
    if [[ -n "$g_seed" ]]; then
        RANDOM=$((10#$g_seed))
    fi
    local mode="$g_mode"
    local scene_num="$g_scene_num"

    if [[ -n "$g_from" || -n "$g_to" ]]; then
        if [[ "$mode" == "scene" ]]; then
            echo "エラー: --scene と --from/--to は同時に指定できません" >&2
            exit 1
        fi
        if [[ "$mode" == "menu" || "$mode" == "random_beat" ]]; then
            echo "エラー: --menu / --random-beat と --from/--to は同時に指定できません" >&2
            exit 1
        fi
        if [[ "$mode" == "full" ]]; then
            mode="range"
        fi
    fi

    if [[ -n "$g_transcript_file" ]]; then
        case "$mode" in
            list|synopsis|check|cast|credits|completion|man|stats|verify_art)
                ;;
            *)
                open_transcript
                ;;
        esac
    fi

    if [[ "$g_step" == true ]]; then
        case "$mode" in
            list|synopsis|check|cast|credits|completion|man|stats|verify_art)
                ;;
            *)
                enable_step
                ;;
        esac
    fi

    case "$mode" in
        loop)
            kanchi_loop
            ;;
        list)
            list_scenes
            ;;
        verify_art)
            verify_art
            ;;
        stats)
            show_stats
            ;;
        man)
            show_man
            ;;
        completion)
            print_completion "$g_completion_shell"
            ;;
        cast)
            show_cast
            ;;
        credits)
            show_credits
            ;;
        random_beat)
            play_random_beat
            ;;
        synopsis)
            synopsis_scenes
            ;;
        check)
            check_all
            ;;
        menu)
            run_menu
            ;;
        scene)
            # カンマ区切りで複数指定できる（例: 1,3,5。指定した順に再生する）
            local -a scene_list=()
            local item
            mapfile -t scene_list < <(printf '%s\n' "${scene_num//,/$'\n'}")
            if (( ${#scene_list[@]} == 0 || ${#scene_list[@]} > 20 )); then
                echo "シーン番号は 1〜${#SCENES[@]} をカンマ区切りで 20 個まで指定してください" >&2
                exit 1
            fi
            for item in "${scene_list[@]}"; do
                if ! [[ "$item" =~ ^[0-9]+$ ]] || (( 10#$item < 1 || 10#$item > ${#SCENES[@]} )); then
                    echo "シーン番号は 1〜${#SCENES[@]} で指定してください（カンマ区切りで複数指定可）: ${item:-空}" >&2
                    exit 1
                fi
            done
            local -a play_fns=()
            for item in "${scene_list[@]}"; do
                play_fns+=("${SCENES[$((10#$item - 1))]}")
            done
            show_title
            play_sequence "${play_fns[@]}"
            echo ""
            ;;
        full)
            local idx
            local -a full_fns=()
            for idx in "${!SCENES[@]}"; do
                if (( idx >= CORE_SCENE_COUNT )) && [[ "$g_extras" != true ]]; then
                    break
                fi
                full_fns+=("${SCENES[$idx]}")
            done
            show_title
            play_sequence "${full_fns[@]}"
            ;;
        range)
            # --to を省略したときの終点: 通常は最終話・エピローグまで。
            # --extras か、番外編の番号を --from に指定したときは最後のシーンまで
            local last="$CORE_SCENE_COUNT"
            if [[ "$g_extras" == true ]]; then
                last="${#SCENES[@]}"
            elif [[ "${g_from:-}" =~ ^[0-9]+$ ]] && (( 10#$g_from > CORE_SCENE_COUNT )); then
                last="${#SCENES[@]}"
            fi
            local from="${g_from:-1}" to="${g_to:-$last}" idx
            validate_scene_number "--from" "$from"
            validate_scene_number "--to" "$to"
            if (( 10#$from > 10#$to )); then
                echo "エラー: --from は --to 以下の番号にしてください (${from} > ${to})" >&2
                exit 1
            fi
            local -a range_fns=()
            for ((idx = 10#$from; idx <= 10#$to; idx++)); do
                range_fns+=("${SCENES[$((idx - 1))]}")
            done
            show_title
            play_sequence "${range_fns[@]}"
            ;;
    esac
}

# スクリプト実行
main "$@"
