# syntax=docker/dockerfile:1
# 舊站（蘋果CMS v10 2021.1000.2000 / ThinkPHP 5.0.24）本機測試用映像，由 docker-compose.yml 建置
# build context 是 cms_template 根目錄；排除的檔案在 Dockerfile.dockerignore
# PHP 用 7.4（線上版本）；ThinkPHP 5.0 會把 PHP 8.1 以後的 Deprecated 當例外丟出，8.x 跑不起來
# 官方 php:7.4-apache（7.4.33）不會再更新，改用自己編譯的修補版（CVE-2026-109618、CVE-2026-109619，PHP2Shell）：
# 1. 來源 github.com/sun135sun/php-7.4-apache-patched，套 php-src 官方 backport 分支 PHP-7.4-CVE-2026-109618-109619 的修補，
#    其他和官方映像相同（Debian 11 bullseye、docker-php-ext-*），底下 docker-php-ext-install 編的擴充也是用修補過的原始碼
# 2. GHCR 套件要維持 public，VPS 建置時才拉得到（沒有 docker login）
# 3. 修補版只有 amd64，依建置機器的架構（TARGETARCH，BuildKit 自動帶）選基底：
#    - amd64（VPS）：修補版
#    - arm64（Apple Silicon 本機）：官方 php:7.4-apache，原生執行、沒有修補，只給本機測試用
#    原因：修補版在 macOS 14 的 Rosetta 模擬下，dpkg 解壓會偶發 Illegal instruction 讓建置失敗（2026-12-14，3 次失敗 1 次），
#    編譯、執行也可能遇到；修補版有 arm64 版本後，改回只寫一行 FROM 修補版
#    BuildKit 只會拉實際用到的那個基底
FROM ghcr.io/sun135sun/php:7.4-apache-patched AS base-amd64
FROM php:7.4-apache AS base-arm64
FROM base-${TARGETARCH}

ENV TZ=Asia/Taipei
# mod_remoteip 信任的反向代理 IP，compose 用 DOCKER_GATEWAY 覆蓋；
# 給預設值是因為 Apache 設定裡的 ${變數} 沒定義時會原樣留下，RemoteIPInternalProxy 解析失敗、Apache 起不來
ENV APACHE_TRUSTED_PROXY=172.30.82.1

# apt 來源，compose 用 .env 的 DEBIAN_MIRROR 覆蓋
# 1. 預設官方 archive.debian.org：從台灣的速度很不穩（2026-12-14 實測同一個檔 60KB/s～1MB/s，apt 這步可能卡十幾分鐘）
# 2. 本機可換成較快的封存鏡像（例如 https://mirror.nju.edu.cn/debian-archive），要有 debian/ 和 debian-security/ 兩個目錄
# 3. 套件有 Debian 的 GPG 簽章，apt 會驗證，用第三方鏡像也不會被換掉內容
ARG DEBIAN_MIRROR=http://archive.debian.org
RUN set -eux; \
    # php:7.4 是 Debian 11 bullseye，2026-08 支援結束，deb.debian.org 的 security 套件檔已移走（索引還在、下載 404），
    # 一律用封存來源；整個覆寫 sources.list，換回官方 php:7.4-apache 也能建置
    printf 'deb %s/debian bullseye main\ndeb %s/debian bullseye-updates main\ndeb %s/debian-security bullseye-security main\n' \
        "$DEBIAN_MIRROR" "$DEBIAN_MIRROR" "$DEBIAN_MIRROR" > /etc/apt/sources.list; \
    rm -f /etc/apt/sources.list.d/*; \
    apt-get -o Acquire::Check-Valid-Until=false update; \
    apt-get install -y --no-install-recommends \
        libpng-dev libjpeg-dev libfreetype6-dev libzip-dev tzdata \
        # 排程（SCHEDULER_ENABLED）：cron 執行 deploy/sh 的腳本，vod_type_del.sh 要 mysql 客戶端
        cron default-mysql-client; \
    # gd：後台驗證碼、縮圖；zip：後台線上升級；mysqli/pdo_mysql：資料庫
    docker-php-ext-configure gd --with-freetype --with-jpeg; \
    docker-php-ext-install -j"$(nproc)" gd mysqli pdo_mysql bcmath exif zip; \
    # 後台快取設定是 redis；phpredis 5.3.7 支援 PHP 7.4
    pecl install redis-5.3.7; \
    docker-php-ext-enable redis; \
    php -m | grep -qi '^Zend OPcache$' || docker-php-ext-enable opcache; \
    rm -rf /var/lib/apt/lists/* /tmp/pear; \
    ln -snf /usr/share/zoneinfo/$TZ /etc/localtime; echo $TZ > /etc/timezone; \
    a2enmod rewrite headers remoteip; \
    { echo 'ServerName localhost'; echo 'ServerTokens Prod'; echo 'ServerSignature Off'; } >> /etc/apache2/apache2.conf; \
    cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

# PHP 設定（疊加在 php.ini-production 上）
COPY <<"EOF" /usr/local/etc/php/conf.d/zz-app.ini
expose_php = Off
memory_limit = 256M
date.timezone = Asia/Taipei
default_charset = "UTF-8"
upload_max_filesize = 50M
post_max_size = 50M
max_input_vars = 5000
; 錯誤寫到 docker compose logs web，不顯示在頁面上（要顯示：compose 的 PHP_APP_DEBUG 改 true）
log_errors = On
error_log = /dev/stderr
display_errors = Off
opcache.enable = 1
opcache.memory_consumption = 128
opcache.max_accelerated_files = 10000
; 後台存設定是改寫 application/extra/*.php，一定要檢查檔案時間，否則改了不生效
opcache.validate_timestamps = 1
opcache.revalidate_freq = 0
; 後台登入只靠 session（common/model/Admin.php），session cookie 要防 XSS 偷取、防 session fixation（登入後沒換 session id）
; cookie_secure 不開：Cloudflare 到容器是 http，開了 cookie 會送不出去
session.cookie_httponly = 1
session.use_strict_mode = 1
session.cookie_samesite = Lax
; 被植入 webshell 時不能直接執行系統指令；程式只有 PHPMailer 的 sendmail 模式用 popen（站上用 SMTP，沒用到）
; 排程（deploy/sh）是 shell + curl，不跑 PHP CLI，不受影響；要用這些函式時從這裡拿掉
disable_functions = exec,shell_exec,system,passthru,proc_open,popen,pcntl_exec
EOF

# Apache 站台：伪静态規則和线上 Nginx（说明文档/伪静态规则/maccms.conf）相同
COPY <<"EOF" /etc/apache2/sites-available/000-default.conf
<VirtualHost *:80>
    ServerName localhost
    DocumentRoot /var/www/html
    # 根目錄的 index.html 是舊的靜態快照，首頁要走 index.php
    DirectoryIndex index.php index.html

    <Directory /var/www/html>
        Options -Indexes +FollowSymLinks -MultiViews
        AllowOverride None
        Require all granted

        RewriteEngine On
        # 只執行 index.php / api.php / hwyayl.php，其他 .php（install.php、模板…）一律 403
        RewriteRule ^(?!(?:index|api|hwyayl)\.php(?:/|$)).*\.(?:php|phtml|phar)(?:/|$) - [F]
        RewriteCond %{REQUEST_FILENAME} !-f
        RewriteCond %{REQUEST_FILENAME} !-d
        RewriteRule ^(.*)$ index.php?s=/$1 [QSA,L]
    </Directory>

    # 隱藏檔與不該對外的目錄
    <FilesMatch "^\.">
        Require all denied
    </FilesMatch>
    <DirectoryMatch "^/var/www/html/(?:\.git|sh_work|runtime|application|thinkphp|extend|vendor|说明文档)(?:/|$)">
        Require all denied
    </DirectoryMatch>

    # 後台不能被別的網站用 iframe 嵌入（點擊劫持）；前台不加，播放頁 / 假搜尋頁可能被別站嵌入
    <LocationMatch "^/hwyayl\.php">
        Header always set X-Frame-Options "SAMEORIGIN"
        Header always set X-Content-Type-Options "nosniff"
    </LocationMatch>

    # 經 VPS 的 nginx 進來時，容器看到的連線來源都是 Docker 閘道，hwyayl.php 的 IP 白名單會一律 403（q23）
    # 1. 只有連線來源是閘道（主機上的 nginx 經 127.0.0.1:WEB_PORT）時才採用 X-Real-IP，REMOTE_ADDR 換成真實 IP
    # 2. 外部直接連 port 時來源是對方的真實 IP，不是閘道，帶 X-Real-IP 也不會被採用，不能偽造
    # 3. 本機 Docker 直接連沒有這個 header，REMOTE_ADDR 照舊
    RemoteIPHeader X-Real-IP
    RemoteIPInternalProxy ${APACHE_TRUSTED_PROXY}

    ErrorLog ${APACHE_LOG_DIR}/error.log
    # combined 的 %h 是連線來源（會一直是閘道），改用 %a 記 mod_remoteip 換過的真實 IP
    CustomLog ${APACHE_LOG_DIR}/access.log "%a %l %u %t \"%r\" %>s %O \"%{Referer}i\" \"%{User-Agent}i\""
</VirtualHost>
EOF

# 容器啟動：先跑排程設定 deploy/sh/cron.sh（SCHEDULER_ENABLED 的判斷、排程時間都在裡面），再啟動 Apache
# 排程設定寫錯也不能讓網站起不來，所以失敗只印警告
COPY --chmod=755 <<"EOF" /usr/local/bin/orangeh-start
#!/bin/bash
/usr/local/lib/orangeh-sh/cron.sh || echo "排程啟動失敗，請檢查 deploy/sh/cron.sh" >&2
exec apache2-foreground "$@"
EOF

WORKDIR /var/www/html
COPY --chown=www-data:www-data . /var/www/html/

RUN set -eux; \
    # 資料庫是匯入現成的備份，不跑安裝程式；沒有這個檔 index.php 會轉到 install.php
    touch application/data/install/install.lock; \
    # 清掉 repo 裡留下的模板編譯檔與快取
    mkdir -p runtime/cache runtime/temp runtime/log; \
    find runtime -mindepth 2 -delete; \
    # 排程腳本移出網站目錄（不然 /deploy/sh/*.sh 可以直接下載）；deploy/ 只有它會進映像檔（Dockerfile.dockerignore）
    mv deploy/sh /usr/local/lib/orangeh-sh; \
    rm -rf deploy; \
    chown -R root:root /usr/local/lib/orangeh-sh; \
    chmod 755 /usr/local/lib/orangeh-sh/*.sh; \
    chown -R www-data:www-data /var/www/html

EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD curl -fsS -o /dev/null http://127.0.0.1/robots.txt || exit 1
CMD ["orangeh-start"]
