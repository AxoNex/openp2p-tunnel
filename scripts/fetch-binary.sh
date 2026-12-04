#!/bin/sh
# 构建期: 从 openp2p-cn/openp2p 的 GitHub Releases 下载 openp2p 核心二进制
# (默认 linux-arm64, 真 TUN 路径) 到仓库根目录, 并记录版本与 SHA-256。
#
# 供 build.sh --fetch-binary 在无二进制时调用 (GitHub Actions 等联网环境)。
#
# 用法: sh scripts/fetch-binary.sh [版本] [架构]
#   版本: Release tag 或版本号, 默认 latest (即 GitHub 最新 Release)
#   架构: 资产后缀, 默认 linux-arm64
#
# 输出环境变量 (同时写入 $GITHUB_ENV, 供后续构建步骤与 build summary 使用):
#   OPENP2P_VERSION  Release tag 去掉前缀 v 后的版本号
#   OPENP2P_SHA256   解包后 ./openp2p 二进制的 SHA-256 (即最终打包进 zip 的字节)
set -eu

REPO="openp2p-cn/openp2p"
cd "$(dirname "$0")/.." || exit 1

ver="${1:-${OPENP2P_VERSION:-latest}}"
arch="${2:-linux-arm64}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 1. 解析 Release (latest 或指定 tag/版本)
if [ "$ver" = "latest" ]; then
    release_api="https://api.github.com/repos/${REPO}/releases/latest"
else
    case "$ver" in
        v*) tag="$ver" ;;
        *) tag="v${ver}" ;;
    esac
    release_api="https://api.github.com/repos/${REPO}/releases/tags/${tag}"
fi

echo "==> 获取 openp2p Release: ${release_api}"
json="$(curl -fsSL --retry 3 --retry-delay 2 --max-time 60 \
    -H 'Accept: application/vnd.github+json' "$release_api")" \
    || { echo "!! 无法获取 openp2p Release 信息: ${release_api}" >&2; exit 1; }

tag="$(printf '%s' "$json" \
    | grep -o '"tag_name"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/')"
version="${tag#v}"
[ -n "$version" ] || { echo "!! 无法从 Release 信息中解析版本号" >&2; exit 1; }

# 2. 在 Release 资产中查找匹配架构的 tar.gz (以资产列表为准, 缺失时按命名规则回退)
asset_url="$(printf '%s' "$json" \
    | grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | sed 's/.*"\(https[^"]*\)"$/\1/' \
    | grep "\.${arch}\.tar\.gz$" | head -n 1 || true)"
if [ -z "$asset_url" ]; then
    asset_url="https://github.com/${REPO}/releases/download/${tag}/openp2p-${version}.${arch}.tar.gz"
fi

echo "==> 下载 openp2p ${version} (${arch})"
echo "    ${asset_url}"
curl -fsSL --retry 3 --retry-delay 2 --max-time 300 \
    -o "${tmp}/openp2p.tar.gz" "$asset_url" \
    || { echo "!! 下载失败: ${asset_url}" >&2; exit 1; }
[ -s "${tmp}/openp2p.tar.gz" ] || { echo "!! 下载文件为空" >&2; exit 1; }

# 3. 解包并取出二进制 (tarball 内可能带目录, 不依赖固定路径)
mkdir -p "${tmp}/extract"
tar -xzf "${tmp}/openp2p.tar.gz" -C "${tmp}/extract"

bin="$(find "${tmp}/extract" -type f -name 'openp2p' | head -n 1)"
if [ -z "$bin" ]; then
    bin="$(find "${tmp}/extract" -type f -size +1000k ! -name '*.tar.gz' | head -n 1)"
fi
[ -n "$bin" ] || { echo "!! 压缩包内未找到 openp2p 二进制" >&2; exit 1; }

chmod 755 "$bin"
mv -f "$bin" ./openp2p

# 4. 计算最终打包文件的 SHA-256 (在移动到位之后计算, 与 zip 内字节一致)
if command -v sha256sum >/dev/null 2>&1; then
    OPENP2P_SHA256="$(sha256sum ./openp2p | awk '{print $1}')"
else
    OPENP2P_SHA256="$(shasum -a 256 ./openp2p | awk '{print $1}')"
fi
OPENP2P_VERSION="$version"
export OPENP2P_VERSION OPENP2P_SHA256

# 同时写一份构建信息文件, 供 build.sh 在同一 shell 会话内读取并做打包校验
printf 'OPENP2P_VERSION=%s\nOPENP2P_SHA256=%s\n' \
    "$OPENP2P_VERSION" "$OPENP2P_SHA256" > .openp2p-build-info

if [ -n "${GITHUB_ENV:-}" ]; then
    {
        echo "OPENP2P_VERSION=${OPENP2P_VERSION}"
        echo "OPENP2P_SHA256=${OPENP2P_SHA256}"
    } >> "$GITHUB_ENV"
fi

echo "==> 完成: openp2p ${OPENP2P_VERSION} (${arch})"
echo "    SHA-256: ${OPENP2P_SHA256}"
