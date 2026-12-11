#!/usr/bin/expect

# パスワードは環境変数 AUTOSSH_PASSWORD から取得してください
# 使用前に: export AUTOSSH_PASSWORD="your-password"
set PW $env(AUTOSSH_PASSWORD)
set timeout 5

spawn env LANG=C /usr/bin/ssh 'servername'

# シングルクォートで囲むか、変数を外に出す
expect {
   "(yes/no)?" {
       send "yes\r"
       exp_continue
   }
   "password:" {
       send "${PW}\r"
   }
}

expect {
   "\\$" {
       exit 0
   }
}