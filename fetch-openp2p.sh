#!/system/bin/sh
# openp2p-tunnel: 从 GitHub Releases 下载并替换 openp2p 核心 (linux-arm64, 真 TUN 路径)
# 用法: fetch-openp2p.sh [--ver <版本>] [--check] [--no-restart]
#   --ver <版本>    指定版本 (可带/不带 v)，默认最新正式 release (自动排除 pre-release)
#   --check         只查询版本、资产与 sha256，不下载/替换 (供 WebUI 检查更新)
#   --no-restart    替换后不重启服务 (由调用方决定何时重启)
# 安全: 只从 github.com/openp2p-cn/openp2p 下载，并按 release asset 的 sha256 digest 校验；
#       校验失败立即中止，不替换现有二进制。
# 参考: https://github.com/openp2p-cn/openp2p/releases

REPO="openp2p-cn/openp2p"
API="https://api.github.com/repos/${REPO}"

ver=""
check=0
restart=1

usage() {
    echo "用法: $0 [--ver <版本>] [--check] [--no-restart]"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --ver)
            [ $# -ge 2 ] || { echo "错误: --ver 缺少版本号" >&2; exit 2; }
            ver="${2#v}"; shift 2 ;;
        --check)      check=1; shift ;;
        --no-restart) restart=0; shift ;;
        --help|-h)    usage; exit 0 ;;
        *)            echo "错误: 未知参数 $1" >&2; usage >&2; exit 2 ;;
    esac
done

# 兼容相对路径调用 (sh fetch-openp2p.sh): 用 dirname 解析脚本所在目录
MODDIR="$(cd "$(dirname "$0")" && pwd)"
OPENP2P="${MODDIR}/openp2p"

# 回退: 若从非模块目录相对调用, 改用标准模块安装路径
if [ ! -x "$OPENP2P" ] && [ -x "/data/adb/modules/openp2p-tunnel/openp2p" ]; then
    MODDIR="/data/adb/modules/openp2p-tunnel"
    OPENP2P="${MODDIR}/openp2p"
fi

die() {
    echo "更新失败: $*" >&2
    exit 1
}

# 确定架构 (GitHub release 资产后缀)
case "$(uname -m)" in
    aarch64|arm64)  sysType="linux-arm64" ;;
    armv8l|armv7*|arm*) sysType="linux-arm" ;;
    x86_64|amd64)   sysType="linux-amd64" ;;
    i?86)           sysType="linux-386" ;;
    riscv64)        sysType="linux-riscv64" ;;
    *)              die "不支持的架构: $(uname -m)" ;;
esac

have_curl=0
command -v curl >/dev/null 2>&1 && have_curl=1
command -v wget >/dev/null 2>&1 || [ "$have_curl" = 1 ] || die "设备缺少 curl/wget，无法下载"

# 下载/读取 GitHub API。始终校验 TLS 证书，不跳过证书校验。
http_get() {
    if [ "$have_curl" = 1 ]; then
        curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 60 \
            -H 'Accept: application/vnd.github+json' \
            -H 'User-Agent: openp2p-tunnel-updater' "$1"
    else
        wget -q -O - --timeout=60 "$1"
    fi
}

http_download() {
    if [ "$have_curl" = 1 ]; then
        curl -fL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 300 \
            -H 'User-Agent: openp2p-tunnel-updater' -o "$2" "$1"
    else
        wget -q -O "$2" --timeout=300 "$1"
    fi
}

# 从一个 asset 对象里取字段：按 asset URL 前缀切块，避免 JSON 解析器依赖
# (设备上通常没有 jq；release/asset 字段顺序固定，单块内只有一个 digest/URL)
extract_asset() {
    want="$1"
    awk -v want="$want" '
    BEGIN { marker = "\"url\": \"https://api.github.com/repos/openp2p-cn/openp2p/releases/assets/" }
    {
        s = $0
        while ((p = index(s, marker)) > 0) {
            rest = substr(s, p + length(marker))
            q = index(rest, marker)
            if (q > 0) { block = substr(rest, 1, q - 1); s = substr(rest, q) }
            else       { block = rest; s = "" }
            if (index(block, want) > 0) { print block; exit }
        }
    }'
}

if [ -n "$ver" ]; then
    rel_url="${API}/releases/tags/v${ver}"
else
    rel_url="${API}/releases/latest"
fi

json=$(http_get "$rel_url" 2>/dev/null) || die "查询 GitHub Releases 失败（网络或 API 限流）: ${rel_url}"
[ -n "$json" ] || die "GitHub Releases 返回为空: ${rel_url}"

# 明确排除 pre-release (latest 接口本身不会返回预发布，指定 tag 时必须检查)
if printf '%s' "$json" | grep -Eq '"prerelease"[[:space:]]*:[[:space:]]*true'; then
    die "版本 ${ver:-latest} 是 pre-release，已跳过"
fi

# 归一化 JSON: 去掉换行, 并统一字符串值前的 "key": "value" 间距
# (GitHub API 可能返回紧凑 JSON: "url":"..." / "name":"...", 也可能带空格)
compact=$(printf '%s' "$json" | tr -d '\r\n' | sed 's/"[[:space:]]*:[[:space:]]*"/": "/g')
tag=$(printf '%s' "$compact" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
[ -n "$tag" ] || die "无法从 GitHub API 响应中解析 tag_name"
relver="${tag#v}"
[ -n "$relver" ] || die "无法解析 release 版本号 (tag=${tag})"

# 新版本命名 openp2p-<ver>.<arch>.tar.gz；兼容旧版本无连字符命名
asset="openp2p-${relver}.${sysType}.tar.gz"
block=$(printf '%s' "$compact" | extract_asset "\"name\": \"${asset}\"")
if [ -z "$block" ]; then
    asset="openp2p${relver}.${sysType}.tar.gz"
    block=$(printf '%s' "$compact" | extract_asset "\"name\": \"${asset}\"")
fi
[ -n "$block" ] || die "Release ${tag} 中未找到 ${sysType} 资产"

digest=$(printf '%s' "$block" | sed -n 's/.*"digest"[[:space:]]*:[[:space:]]*"sha256:\([0-9a-fA-F]*\)".*/\1/p' | head -n1)
url=$(printf '%s' "$block" | sed -n 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
[ -n "$url" ] || die "Release ${tag} 的资产 ${asset} 缺少下载地址"
if ! printf '%s' "$digest" | grep -Eq '^[0-9a-fA-F]{64}$'; then
    die "Release ${tag} 未提供 ${asset} 的 sha256 digest，无法校验，已取消更新"
fi
digest=$(printf '%s' "$digest" | tr 'A-F' 'a-f')

current=""
[ -x "$OPENP2P" ] && current=$("$OPENP2P" -v 2>/dev/null | head -n1 | tr -d '\r')

# --check: 仅返回版本与校验信息，供 WebUI 判断是否需要更新
if [ "$check" = 1 ]; then
    echo "tag=${tag}"
    echo "latest=${relver}"
    echo "current=${current}"
    echo "asset=${asset}"
    echo "sha256=${digest}"
    exit 0
fi

if command -v sha256sum >/dev/null 2>&1; then
    sha_cmd="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
    sha_cmd="shasum -a 256"
elif command -v openssl >/dev/null 2>&1; then
    sha_cmd="openssl dgst -sha256"
else
    die "设备缺少 sha256sum/shasum/openssl，无法校验 SHA-256，已取消更新"
fi

# sha256sum/shasum 输出 "hash  filename" (hash 在首列)；
# openssl dgst 输出 "SHA2-256(file)= hash" (hash 在末列)。
sha256_of() {
    case "$sha_cmd" in
        sha256sum|"shasum -a 256") $sha_cmd "$1" 2>/dev/null | awk '{print $1}' ;;
        *)                         $sha_cmd "$1" 2>/dev/null | awk '{print $NF}' ;;
    esac
}

tmp="${TMPDIR:-/data/local/tmp}/openp2p-dl.$$"
rm -rf "$tmp" 2>/dev/null
mkdir -p "$tmp" || die "无法创建临时目录: ${tmp}"
trap 'cd /; rm -rf "$tmp"' EXIT HUP INT TERM
cd "$tmp" || die "无法进入临时目录: ${tmp}"

echo "下载: ${url}" >&2
http_download "$url" "$tmp/openp2p.tar.gz" || die "下载失败: ${url}"
[ -s "$tmp/openp2p.tar.gz" ] || die "下载文件为空: ${url}"

actual=$(sha256_of "$tmp/openp2p.tar.gz")
actual=$(printf '%s' "$actual" | tr 'A-F' 'a-f')
[ -n "$actual" ] || die "计算下载文件 SHA-256 失败"
echo "SHA-256 期望: ${digest}" >&2
echo "SHA-256 实际: ${actual}" >&2
if [ "$actual" != "$digest" ]; then
    die "SHA-256 校验失败（期望 ${digest}，实际 ${actual}），已取消更新"
fi
echo "SHA-256 校验通过" >&2

tar -xzf "$tmp/openp2p.tar.gz" 2>/dev/null || die "解压失败"
cand=$(find "$tmp" -type f -name openp2p 2>/dev/null | head -n1)
[ -n "$cand" ] || die "压缩包内未找到 openp2p 二进制"
chmod 755 "$cand" 2>/dev/null

newver=$("$cand" -v 2>/dev/null | head -n1 | tr -d '\r')
if [ -n "$newver" ] && [ "$newver" != "$relver" ]; then
    die "下载的二进制版本 (${newver}) 与 Release (${relver}) 不一致"
fi

# 停服务: 先杀守护循环再杀 openp2p，否则替换正在运行的二进制会报 Text file busy
pkill -9 -f "openp2p_core\.sh" 2>/dev/null
pkill -9 -x openp2p 2>/dev/null
sleep 1

cp "$OPENP2P" "${OPENP2P}.bak" 2>/dev/null
cp "$cand" "$OPENP2P" || die "替换 ${OPENP2P} 失败"
chmod 755 "$OPENP2P"

echo "已更新: ${OPENP2P} → ${relver:-unknown}" >&2

if [ "$restart" = 1 ]; then
    nohup "${MODDIR}/openp2p_core.sh" >/dev/null 2>&1 &
    echo "已重启服务" >&2
fi
exit 0
