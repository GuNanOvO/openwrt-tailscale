---
title: 软件包
description: 浏览 Standard、Tiny 与 Full 三个变体的所有可用 Tailscale 软件包
---

# 软件包

浏览所有可用架构的 Tailscale 软件包。请先选择适合你设备的[版本](/zh/guide/variants)，再选择对应架构。

## 如何查看架构？

::: code-group
```sh [OpenWrt 25.12+ (APK)]
cat /etc/apk/arch
```

```sh [OpenWrt 24.10- (OPKG)]
opkg print-architecture | awk 'NF==3 && $3~/^[0-9]+$/ {print $2}' | tail -1
```
:::

::: warning 重要提示
- OpenWrt 24.10 或更早版本请使用 `.ipk` 包
- OpenWrt 25.12 或更高版本请使用 `.apk` 包
- **Full** 变体仅托管 `.ipk` 与 `.apk` 软件包，不单独提供裸 `tailscaled` 二进制
:::

---

<script setup>
import { ref, computed, onMounted } from 'vue'

const base = import.meta.env.BASE_URL || '/openwrt-tailscale/'

const variants = [
  {
    id: 'standard',
    label: 'Standard（标准版 · UPX）',
    summary: '默认标准版 · UPX 压缩（安装占用 ~7.6 MB）· 全功能 · 含裸二进制',
    feedBase: base,
    manifestUrl: `${base}package-manifest.json`,
  },
  {
    id: 'tiny',
    label: 'Tiny（极限精简 · UPX）',
    summary: '小内存精简版 · UPX 压缩（安装占用 ~4.7 MB / ~27 MiB 内存）· 仅核心路由 · 含裸二进制',
    feedBase: 'https://gunanovo.github.io/openwrt-tailscale-tiny/',
    manifestUrl: 'https://gunanovo.github.io/openwrt-tailscale-tiny/package-manifest.json',
  },
  {
    id: 'full',
    label: 'Full（无压缩 · No UPX）',
    summary: '无压缩完整版 · 原生 ELF（安装占用 ~27–30 MB，下载包 ~11 MB / ~14 MiB 不可回收内存）· 全功能 · 仅 .ipk/.apk',
    feedBase: 'https://gunanovo.github.io/openwrt-tailscale-full/',
    manifestUrl: 'https://gunanovo.github.io/openwrt-tailscale-full/package-manifest.json',
  },
]

const selectedVariant = ref('standard')
const manifests = ref({})
const loading = ref(true)
const error = ref(null)
const searchQuery = ref('')
const expandedAll = ref(false)
const tabRefs = ref([])
let requestSeq = 0

const currentVariantObj = computed(() => variants.find(v => v.id === selectedVariant.value) || variants[0])
const manifest = computed(() => manifests.value[selectedVariant.value] || null)

async function loadVariant(id) {
  selectedVariant.value = id
  expandedAll.value = false
  error.value = null
  const seq = ++requestSeq
  if (manifests.value[id]) {
    loading.value = false
    return
  }
  loading.value = true
  try {
    const v = variants.find(x => x.id === id)
    const resp = await fetch(v.manifestUrl)
    if (!resp.ok) throw new Error(`HTTP ${resp.status}`)
    const data = await resp.json()
    if (seq !== requestSeq) return
    manifests.value = { ...manifests.value, [id]: data }
  } catch (e) {
    if (seq !== requestSeq) return
    error.value = e.message
  } finally {
    if (seq === requestSeq) loading.value = false
  }
}

function onTabKeydown(e, idx) {
  const len = variants.length
  let nextIdx = -1
  if (e.key === 'ArrowRight') nextIdx = (idx + 1) % len
  else if (e.key === 'ArrowLeft') nextIdx = (idx - 1 + len) % len
  else if (e.key === 'Home') nextIdx = 0
  else if (e.key === 'End') nextIdx = len - 1
  if (nextIdx >= 0) {
    e.preventDefault()
    tabRefs.value[nextIdx]?.focus()
  }
}

onMounted(() => loadVariant('standard'))

function toggleAll() {
  expandedAll.value = !expandedAll.value
  document.querySelectorAll('.arch-section').forEach(el => {
    el.open = expandedAll.value
  })
}

function filteredArchitectures() {
  if (!manifest.value) return []
  const q = searchQuery.value.toLowerCase().trim()
  if (!q) return Object.entries(manifest.value.architectures)
  return Object.entries(manifest.value.architectures).filter(([arch, data]) => {
    if (arch.toLowerCase().includes(q)) return true
    return data.files.some(f => f.name.toLowerCase().includes(q))
  })
}
</script>

<div class="variant-tabs" role="tablist" aria-label="选择构建变体">
  <button
    v-for="(v, idx) in variants"
    :key="v.id"
    :id="`tab-${v.id}`"
    ref="tabRefs"
    type="button"
    role="tab"
    class="variant-tab"
    :aria-selected="selectedVariant === v.id ? 'true' : 'false'"
    :tabindex="selectedVariant === v.id ? 0 : -1"
    @click="loadVariant(v.id)"
    @keydown="onTabKeydown($event, idx)"
  >
    {{ v.label }}
  </button>
</div>

<div role="tabpanel" :aria-labelledby="`tab-${selectedVariant}`" class="variant-panel">
  <p class="variant-summary">{{ currentVariantObj.summary }}</p>

  <div v-if="loading" class="panel-state">
    <p>正在加载 {{ currentVariantObj.label }} 软件包列表...</p>
  </div>

  <div v-else-if="error" class="panel-error">
    <p class="panel-error-title">加载 {{ currentVariantObj.label }} 清单失败（{{ error }}）</p>
    <p class="panel-error-desc">
      该变体软件源可能尚未完成首次发布，你也可以直接前往
      <a href="https://github.com/GuNanOvO/openwrt-tailscale/releases" target="_blank" rel="noopener">GitHub Releases</a>
      下载对应变体安装包。
    </p>
  </div>

  <div v-else>
    <search>
      <div class="pkg-toolbar">
        <div class="pkg-search-wrap">
          <label for="pkg-search" class="sr-only">搜索架构或文件名</label>
          <input
            id="pkg-search"
            v-model="searchQuery"
            type="search"
            placeholder="搜索架构或文件名..."
            class="pkg-search-input"
          />
        </div>
        <button type="button" @click="toggleAll" class="pkg-toggle-btn">
          {{ expandedAll ? '全部折叠' : '全部展开' }}
        </button>
        <span class="version-badge">v{{ manifest.version }}</span>
        <span class="build-date">{{ manifest.buildDate }}</span>
      </div>
    </search>

    <div v-if="filteredArchitectures().length === 0" class="panel-empty">
      <p>没有匹配 "{{ searchQuery }}" 的架构</p>
    </div>

    <div v-for="[arch, data] in filteredArchitectures()" :key="`${selectedVariant}-${arch}`">
      <details class="arch-section">
        <summary>{{ arch }} <span class="arch-count">（{{ data.files.length }} 个文件）</span></summary>
        <div class="table-wrapper">
          <table>
            <thead>
              <tr>
                <th>文件</th>
                <th style="width:90px;">大小</th>
                <th>SHA256</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="file in data.files" :key="file.name">
                <td>
                  <a :href="`${currentVariantObj.feedBase}${arch}/${file.name}`" download class="file-link">{{ file.name }}</a>
                </td>
                <td class="size-cell">{{ file.size }}</td>
                <td class="sha-cell">{{ file.sha256 }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </details>
    </div>
  </div>
</div>

<style scoped>
.sr-only {
  position: absolute;
  clip-path: inset(50%);
  overflow: hidden;
  width: 1px;
  height: 1px;
  margin: -1px;
  padding: 0;
  border: 0;
  white-space: nowrap;
}
.variant-tabs {
  display: flex;
  flex-wrap: nowrap;
  overflow-x: auto;
  gap: 8px;
  margin-bottom: 1.25rem;
  border-bottom: 1px solid var(--vp-c-divider);
  padding-bottom: 2px;
}
.variant-tab {
  position: relative;
  flex: none;
  padding: 10px 16px;
  border: 1px solid transparent;
  border-radius: 8px 8px 0 0;
  background: transparent;
  color: var(--vp-c-text-2);
  cursor: pointer;
  font-size: 14px;
  font-weight: 500;
  white-space: nowrap;
  transition: color 0.15s, background-color 0.15s;
}
.variant-tab:hover {
  background: var(--vp-c-bg-soft);
  color: var(--vp-c-text-1);
}
.variant-tab:focus-visible {
  outline: 2px solid var(--vp-c-brand-1);
  outline-offset: -2px;
}
.variant-tab[aria-selected="true"] {
  background: var(--vp-c-brand-soft);
  color: var(--vp-c-brand-1);
}
.variant-tab[aria-selected="true"]::after {
  content: "";
  position: absolute;
  inset: auto 0 0;
  border-block-end: 3px solid var(--vp-c-brand-1);
}
.variant-summary {
  font-size: 0.85rem;
  color: var(--vp-c-text-2);
  margin: 0 0 0.9rem;
}
.panel-state,
.panel-empty {
  text-align: center;
  padding: 2.5rem 1rem;
  color: var(--vp-c-text-2);
}
.panel-error {
  text-align: center;
  padding: 2rem 1rem;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  background: var(--vp-c-bg-soft);
}
.panel-error-title {
  color: var(--vp-c-danger-1);
  font-weight: 600;
  margin-bottom: 0.5rem;
}
.panel-error-desc {
  font-size: 0.9rem;
  color: var(--vp-c-text-2);
  margin: 0;
}
.pkg-toolbar {
  display: flex;
  align-items: center;
  gap: 1rem;
  margin-bottom: 1.5rem;
  flex-wrap: wrap;
}
.pkg-search-wrap {
  flex: 1;
  min-width: 200px;
}
.pkg-search-input {
  width: 100%;
  padding: 8px 12px;
  min-height: 40px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 6px;
  background: var(--vp-c-bg-soft);
  color: var(--vp-c-text-1);
  font-size: 14px;
}
.pkg-toggle-btn {
  padding: 8px 16px;
  min-height: 40px;
  border: 1px solid var(--vp-c-brand-1);
  border-radius: 6px;
  background: transparent;
  color: var(--vp-c-brand-1);
  cursor: pointer;
  font-size: 14px;
  white-space: nowrap;
}
.build-date {
  font-size: 13px;
  color: var(--vp-c-text-2);
}
.arch-count {
  font-weight: 400;
  font-size: 0.85rem;
  color: var(--vp-c-text-2);
  margin-left: 8px;
}
.file-link {
  font-family: monospace;
  font-size: 0.9rem;
}
.size-cell {
  text-align: right;
  white-space: nowrap;
  font-family: monospace;
  font-size: 0.85rem;
}
.sha-cell {
  font-family: monospace;
  font-size: 0.78rem;
  word-break: break-all;
}
</style>

## 下一步

- [版本说明](/zh/guide/variants) — 对比 Standard、Tiny 与 Full 差异
- [快速开始](/zh/guide/quick-start) — 在设备上安装 Tailscale
- [APK 配置指南](/zh/guide/apk-setup) — 适用于 OpenWrt 25.12+
- [OPKG 配置指南](/zh/guide/opkg-setup) — 适用于 OpenWrt 24.10-
