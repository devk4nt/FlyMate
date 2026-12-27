#!/bin/sh
# config/<환경>.json의 카카오 키를 iOS URL 스킴용 xcconfig로 옮긴다.
# 사용법: scripts/ios_config.sh config/prod.json
set -eu
key=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["KAKAO_APP_KEY"])' "$1")
printf 'KAKAO_APP_KEY = %s\n' "$key" > "$(dirname "$0")/../ios/Flutter/Kakao.xcconfig"
