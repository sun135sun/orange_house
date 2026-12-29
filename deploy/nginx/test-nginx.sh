#!/bin/bash
# 在 VPS 上檢查 orangeh.top 的 nginx 反向代理，由內往外一層一層測，第一個失敗的就是要處理的地方
# 用法：bash test-nginx.sh [網域]，預設 mnimninminmi.orangeh.top
#   1. 容器：127.0.0.1:9980 直接連 → 失敗代表容器沒起來或 WEB_PORT 不是 9980
#   2. nginx 設定語法：nginx -t
#   3. 本機經 nginx：連 127.0.0.1:80 帶 Host → 失敗代表 nginx 設定沒載入或 server_name 沒對到
#   4. DNS：網域是否解析到 208.98.53.36；開了 Cloudflare 代理時會解析到 Cloudflare 的 IP，回應有 cf-ray 就算正常
#   5. 經網域連 http（走外部網路）→ 失敗多半是防火牆沒開 80
#   6. 經網域連 https → 還沒跑 certbot 時會失敗，屬正常
set -u

domain=${1:-mnimninminmi.orangeh.top}
backend=127.0.0.1:9980
expect_ip=208.98.53.36
path=/mnimninminmi/
fails=0

ok()   { printf '  \033[32mOK\033[0m   %s\n' "$1"; }
ng()   { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fails=$((fails + 1)); }
info() { printf '       %s\n' "$1"; }

# 只取狀態碼；-m 10 避免卡住，連不上時 curl 印 000
code() { curl -s -o /dev/null -m 10 -w '%{http_code}' "$@" || true; }

echo "== 1. 容器 http://${backend}${path}"
c=$(code "http://${backend}${path}")
if [ "$c" = "200" ]; then ok "回 200"; else ng "回 ${c}"; info "檢查：docker ps | grep orangeh_web；ENV_APP 的 WEB_PORT"; fi

echo "== 2. nginx 設定語法"
if ! command -v nginx >/dev/null 2>&1; then
  ng "找不到 nginx，請先安裝：sudo apt install nginx"
elif out=$(sudo nginx -t 2>&1); then
  ok "nginx -t 通過"
else
  ng "nginx -t 失敗"; printf '%s\n' "$out" | sed 's/^/       /'
fi

echo "== 3. 本機經 nginx（Host: ${domain}）"
c=$(code -H "Host: ${domain}" "http://127.0.0.1${path}")
if [ "$c" = "200" ]; then ok "回 200"; else ng "回 ${c}"; info "檢查：設定檔有沒有放進 /etc/nginx/conf.d/、sudo systemctl reload nginx"; fi

echo "== 4. DNS ${domain}"
# getent ahostsv4 第一行是「IP STREAM 正式名稱」，網域有 CNAME 時正式名稱就是 CNAME 指向的主機
# 使用者會用 sh（dash）執行，不能用 bash 的 <(...)
first=$(getent ahostsv4 "$domain" 2>/dev/null | head -n 1)
ip=$(printf '%s\n' "$first" | awk '{print $1}')
cname=$(printf '%s\n' "$first" | awk '{print $3}')
if [ "$ip" = "$expect_ip" ]; then
  ok "解析到 ${ip}"
elif [ -n "$ip" ] && curl -sI -m 10 "http://${domain}/" | grep -qi '^cf-ray:'; then
  ok "解析到 ${ip}（Cloudflare 代理，nginx 會用 CF-Connecting-IP 取得真實 IP）"
elif [ -n "$cname" ] && [ "$cname" != "$domain" ]; then
  # 經其他 CDN 時網站能用，但 nginx 沒信任該 CDN 的話，後台白名單看到的是 CDN 節點 IP，會 403
  ok "解析到 ${ip}（CNAME ${cname}，經 CDN）"
  info "注意：nginx 要信任這個 CDN 的回源 IP 並讀它帶的真實 IP header，後台白名單才會正常"
else
  ng "解析到 '${ip:-無}'，應該是 ${expect_ip}"; info "DNS 剛改要等幾分鐘生效"
fi

echo "== 5. 經網域 http://${domain}${path}"
c=$(code "http://${domain}${path}")
case "$c" in
  200) ok "回 200" ;;
  301|302|308) ok "回 ${c}（已設定 https 轉址）" ;;
  *) ng "回 ${c}"; info "檢查防火牆有沒有開 80/443：sudo ufw status" ;;
esac

echo "== 6. 經網域 https://${domain}${path}"
c=$(code "https://${domain}${path}")
if [ "$c" = "200" ]; then ok "回 200"; else ng "回 ${c}"; info "還沒申請憑證時會失敗：sudo certbot --nginx -d ${domain}"; fi

echo
if [ "$fails" -eq 0 ]; then echo "全部通過"; else echo "${fails} 項失敗，從最上面失敗的那項開始處理"; fi
exit "$fails"
