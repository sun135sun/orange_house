# cms_template（舊站）Docker 測試環境
test cicd
只用於本機測試。一個指令啟動 PHP 7.4 + Apache、MySQL 5.7（自動匯入資料庫）、Redis。

```
deploy/
├── docker-compose.yml        服務定義；port、帳密、允許的 IP 都有預設值，不需要 .env 就能跑
├── .env.example              可覆蓋的參數與說明（進 git）
├── .env                      選用：要改預設值時才建立（不進 git，從 .env.example 複製）
├── Dockerfile                PHP 7.4 + Apache 映像（php.ini、伪静态規則都寫在裡面；基底是修補版 ghcr.io/sun135sun/php:7.4-apache-patched）
├── Dockerfile.dockerignore   不放進映像檔的檔案
├── db/db_mysql_data.sql      資料庫備份（不進 git）
└── smoke.sh                  冒煙測試
```

`db/db_mysql_data.sql` 是專案根目錄 `db_mysql_data.sql` 的硬連結，兩個是同一個檔案，不多佔空間
（server_app 也用根目錄那份，所以沒有直接搬走）。如果 `db/` 裡沒有這個檔（例如重新 clone），在 `deploy/` 執行：

```bash
mkdir -p db && ln ../../db_mysql_data.sql db/db_mysql_data.sql
```

## 測試步驟

```bash
cd cms_template/deploy

# 1. 建置並啟動
docker compose up -d --build

# 2. 等 mysql 變 healthy、web 變 running。第一次要匯入 1.3GB，需要幾分鐘到十幾分鐘
docker compose ps
docker compose logs -f mysql      # 看匯入進度

# 3. 冒煙測試，最後一行要是 ALL PASSED
./smoke.sh

# 4. Redis 快取（瀏覽幾頁後），大於 0 表示有在用
docker compose exec redis redis-cli dbsize

# 5. 跳轉池 API
curl http://localhost:9980/api.php/link/fetch
```

瀏覽器檢查：

| 網址 | 預期 |
|---|---|
| http://localhost:9980/mnimninminmi/ | 首頁，有影片列表 |
| http://localhost:9980/vodtype/200/ | 分類頁，翻頁正常 |
| 點任一部影片 | 詳情頁 → 播放頁，播放器能播 |
| 搜尋 `SSIS` | 有結果 |
| http://localhost:9980/hwyayl.php | 後台登入頁（帳密和正式站相同） |

## 基底映像

依建置機器的架構自動選（`deploy/Dockerfile` 最上面）：

- amd64（VPS）：`ghcr.io/sun135sun/php:7.4-apache-patched`，自己編譯、修補 CVE-2026-109618、CVE-2026-109619（PHP2Shell）的版本，來源 https://github.com/sun135sun/php-7.4-apache-patched 。官方 `php:7.4-apache` 已不再更新。
- arm64（Apple Silicon 本機）：官方 `php:7.4-apache`，沒有修補，只給本機測試。修補版只有 amd64，用 Rosetta 模擬時 dpkg 會偶發 Illegal instruction，建置失敗。
- 建置卡在 apt（`Get: ... archive.debian.org`）很久：官方封存來源從台灣很不穩，指令前面加 `DEBIAN_MIRROR=https://mirror.nju.edu.cn/debian-archive` 再建置（2026-12-14 實測 apt 這步約 13 秒）。
- 修補版重新發佈後，VPS 部署每次都會 --pull，自動用新版。
- 確認 VPS 有修補：`docker compose exec web grep -c zend_new_array_singleton /usr/lib/apache2/modules/libphp7.so` 大於 0（`php -v` 修補前後都是 7.4.33，不能用來判斷）。

## 常用指令

```bash
docker compose logs web            # PHP 錯誤、Apache log
docker compose up -d --build web   # 改了程式 / 模板後重建
docker compose stop                # 停止，資料保留
docker compose down -v             # 連資料庫一起刪除，下次啟動重新匯入
```

## 問題排除

- **後台出現 Access forbidden**：`docker compose logs web | tail` 看每行最前面的來源 IP，
  加到 `.env` 的 `PHP_ADMIN_ALLOWED_IPS`（逗號分隔，沒有 .env 先 `cp .env.example .env`），再 `docker compose up -d web`。
- **頁面錯誤但看不到原因**：`.env` 的 `PHP_APP_DEBUG` 改成 `true`，再 `docker compose up -d web`。
- **要改 port、帳密、允許 IP**：`cp .env.example .env`，改要改的值，再 `docker compose up -d`。
- **改了 `.env` 的資料庫帳密卻連不上**：`MYSQL_*` 只在第一次建立資料庫時生效，之後要改帳密得進 mysql 改，或 `docker compose down -v` 重新匯入。
- **後台改的系統設定重建後不見**：系統設定存在容器裡的 `application/extra/*.php`，重建 web 會還原；資料庫的修改不受影響。

## 為了在 Docker 裡跑改過的程式

都是「有設環境變數才生效」，正式主機沒有這些變數，行為和原本相同。

| 檔案 | 改動 |
|---|---|
| `application/database.php` | 資料庫連線可用 `PHP_DATABASE_*` 覆蓋 |
| `application/common/behavior/Init.php` | Redis 主機可用 `PHP_CACHE_*` 覆蓋（原本寫死 127.0.0.1） |
| `hwyayl.php`、`application/api/controller/Link.php` | 可用 `PHP_ADMIN_ALLOWED_IPS` 額外允許 IP |
