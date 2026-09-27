#!/bin/zsh
# 创建 Coc 专用的自签名代码签名证书（只需一次）。
# 使用固定证书签名后，签名要求变为「bundle id + 证书」，重新编译不会让
# 辅助功能 / 屏幕录制权限失效（临时签名每次编译都会变）。
# 证书放在独立的钥匙串文件中，不修改登录钥匙串，也不需要设为信任。
set -e
KEYCHAIN="$HOME/Library/Keychains/coc-signing.keychain-db"
KC_PASS="coc-local-signing"   # 仅保护这个本地自签名证书的钥匙串
NAME="Coc Local Code Signing"

if [[ -f "$KEYCHAIN" ]] && security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "▸ 签名证书已存在：$KEYCHAIN"
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/key.pem" -out "$TMP/cert.pem" \
  -days 7300 -config "$TMP/cert.cnf" 2>/dev/null
openssl pkcs12 -export -legacy -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout pass:coc

[[ -f "$KEYCHAIN" ]] || security create-keychain -p "$KC_PASS" "$KEYCHAIN"
security unlock-keychain -p "$KC_PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"          # 不自动锁定
security import "$TMP/id.p12" -k "$KEYCHAIN" -P coc -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KC_PASS" "$KEYCHAIN" >/dev/null
echo "▸ 已创建签名证书「$NAME」：$KEYCHAIN"
