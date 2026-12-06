# VPS 的 nginx 反向代理（orangeh.top）

DNS：`*.orangeh.top` → A `208.98.53.36`；容器對外 port：`WEB_PORT=9980`（ENV_APP）。

## 安裝

```bash
sudo apt install -y nginx
sudo cp orangeh.top.conf /etc/nginx/conf.d/orangeh.top.conf
sudo nginx -t && sudo systemctl reload nginx
bash test-nginx.sh                       # 預設測 ohohoh.orangeh.top
```

部署後這兩個檔在 `~/php/orange_house/source/deploy/nginx/`。`source/` 每次部署都會被換掉，所以 nginx 用的設定要複製到 `/etc/nginx/`，不要用連結。

## HTTPS

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d ohohoh.orangeh.top     # 有其他子網域就多加 -d
bash test-nginx.sh                             # 第 6 項應該變成 OK
```

- certbot 會直接改 `/etc/nginx/conf.d/orangeh.top.conf`，加上 443 和 http 轉 https，也會自動續約。
- `*.orangeh.top` 萬用憑證只能用 DNS 驗證（要 DNS 商的 API），這裡沒有用。

## 注意

- 防火牆要開 80、443（`sudo ufw allow 'Nginx Full'`）。
- 改完 nginx 設定都要 `sudo nginx -t && sudo systemctl reload nginx`。
