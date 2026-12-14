#!/bin/bash
set -euo pipefail
read -p "好きな言葉を入力してください: " input
echo "$input" | rev
