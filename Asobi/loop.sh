#!/bin/bash
set -euo pipefail

# 猫スクリプト v2.0 - 改善版
# Ctrl+C で終了できます

# 色の定義
if [ -t 1 ] && [ "$(tput colors 2>/dev/null || echo 0)" -ge 8 ]; then
    PINK='\033[0;35m'
    YELLOW='\033[1;33m'
    CYAN='\033[0;36m'
    WHITE='\033[1;37m'
    NC='\033[0m'
else
    PINK=''
    YELLOW=''
    CYAN=''
    WHITE=''
    NC=''
fi

# 猫の鳴き声バリエーション
cat_sounds=(
    "にゃー！ฅ^•ﻌ•^ฅ"
    "にゃーん♪ฅ(ミ・ﻌ・ミ)ฅ"
    "みゃー！(=^･ω･^=)"
    "にゃにゃっ！ฅ(ΦωΦ)ฅ"
    "ごろごろ～♪(ↀДↀ)"
    "にゃ？(ФωФ)"
    "にゃーお！ฅ(⌯͒• ɪ •⌯͒)ฅ"
    "ふにゃあ～(๑ↀᆺↀ๑)"
)

# 猫のアクション
cat_actions=(
    "🐾 あくびをしています..."
    "💤 お昼寝タイムです..."
    "🍚 ごはんが欲しいみたい..."
    "🎾 遊びたいみたい..."
    "✨ 毛づくろい中..."
    "👀 窓の外を見ています..."
    "📦 箱の中に入りました..."
    "🌙 夜のパトロール中..."
)

# トラップ設定（Ctrl+C で終了時のメッセージ）
trap 'echo -e "\n${PINK}またにゃー！ฅ^•ﻌ•^ฅ${NC}"; exit 0' INT TERM

# モード選択
echo -e "${YELLOW}=== 猫モード選択 ===${NC}"
echo "1) シンプル（元のまま）"
echo "2) バリエーション付き"
echo "3) アクション付き"
echo "4) スローモーション"
echo "5) ランダム間隔"
echo ""
read -p "モードを選択 (1-5, デフォルト: 2): " mode
mode=${mode:-2}

# 間隔設定
case $mode in
    4) interval=3 ;;
    *) interval=1 ;;
esac

# カウンター
count=0

echo -e "\n${CYAN}猫が鳴き始めました！ (Ctrl+C で終了)${NC}\n"

# メインループ
while true; do
    count=$((count + 1))
    
    case $mode in
        1)
            # シンプルモード（元のまま）
            echo "にゃー！ฅ^•ﻌ•^ฅ"
            ;;
        2)
            # バリエーション付き
            sound=${cat_sounds[$RANDOM % ${#cat_sounds[@]}]}
            echo -e "${PINK}$sound${NC}"
            ;;
        3)
            # アクション付き
            sound=${cat_sounds[$RANDOM % ${#cat_sounds[@]}]}
            action=${cat_actions[$RANDOM % ${#cat_actions[@]}]}
            echo -e "${PINK}$sound${NC}"
            if [ $((count % 5)) -eq 0 ]; then
                echo -e "${WHITE}$action${NC}"
            fi
            ;;
        4)
            # スローモーション
            sound=${cat_sounds[$RANDOM % ${#cat_sounds[@]}]}
            echo -e "${PINK}$sound${NC}"
            echo -e "${WHITE}（ゆったりモード）${NC}"
            ;;
        5)
            # ランダム間隔
            sound=${cat_sounds[$RANDOM % ${#cat_sounds[@]}]}
            echo -e "${PINK}$sound${NC}"
            interval=$(( (RANDOM % 3) + 1 ))
            ;;
    esac
    
    # 10回ごとに猫のアスキーアート表示
    if [ $((count % 10)) -eq 0 ]; then
        echo -e "${YELLOW}"
        echo "     /\\_/\\"
        echo "    ( o.o )"
        echo "     > ^ <"
        echo -e "${NC}"
        echo -e "${CYAN}${count}回 鳴きました！${NC}"
    fi
    
    sleep "$interval"
done
