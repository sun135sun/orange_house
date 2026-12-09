#!/bin/bash
# 測試排程用：確認 cron 有照 cron.sh 的時間執行，輸出會出現在 docker compose logs web；測完可以刪掉（cron.sh 那行也要刪）
echo "$(date '+%F %T') hello world"
