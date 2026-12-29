<script setup>
import { ref, computed } from 'vue'
import { withBase } from 'vitepress'

const props = defineProps({
  lang: {
    type: String,
    default: 'zh',
  },
})

const isEn = computed(() => props.lang === 'en')

const ramInput = ref('45')
const flashInput = ref('20')
const needMode = ref('basic')

const ramTouched = ref(false)
const flashTouched = ref(false)

function parseMb(val) {
  const trimmed = String(val ?? '').trim()
  if (trimmed === '') return null
  const num = Number(trimmed)
  if (!Number.isFinite(num) || num < 0 || num > 65536) return null
  return num
}

const ramValue = computed(() => parseMb(ramInput.value))
const flashValue = computed(() => parseMb(flashInput.value))
const ramInvalid = computed(() => ramTouched.value && ramValue.value === null)
const flashInvalid = computed(() => flashTouched.value && flashValue.value === null)

const ramPresets = [30, 45, 80, 256]
const flashPresets = [4, 10, 20, 64]

const recommendation = computed(() => {
  const ram = ramValue.value
  const flash = flashValue.value
  const wantFull = needMode.value === 'full'

  if (ram === null || flash === null) {
    return null
  }

  if (ram < 14) {
    return {
      variant: null,
      badge: isEn.value ? 'Insufficient Free RAM' : '空闲内存严重不足',
      title: isEn.value ? 'Insufficient Free RAM to Run Tailscale' : '空闲内存不足，无法稳定运行 Tailscale',
      tone: 'danger',
      feedUrl: null,
      footprint: null,
      installMode: isEn.value
        ? 'Free up RAM first (≥ 14 MiB needed even for uncompressed Full) or use a higher-RAM device'
        : '请先释放内存（未压缩 Full 至少需约 14 MiB 不可回收内存）或更换更大内存设备',
      reasons: isEn.value
        ? [
            `Only ${ram} MB free RAM is below the ~14 MiB non-reclaimable startup baseline of uncompressed Full (and far below UPX builds' ~27–41 MiB).`,
            'Tailscale is likely to fail to start or trigger immediate OOM kills at this memory level.',
          ]
        : [
            `当前空闲内存仅 ${ram} MB，已低于未压缩 Full 的约 14 MiB 不可回收启动基线（更远低于 UPX 版的 ~27–41 MiB）。`,
            '在此内存水平下强行启动极易触发 OOM 杀死或无法拉起服务。',
          ],
      tips: isEn.value
        ? [
            'Stop unused services/radios and enable zram-swap to free memory first; if flash ≥ 35 MB (or via USB overlay), re-evaluate Full once free RAM reaches ≥ 14 MiB.',
          ]
        : [
            '建议先停用非必要后台服务并开启 zram-swap 释放内存；在空闲内存达到 ≥ 14 MB 且闪存 ≥ 35 MB（或 U 盘扩容）后，再考虑安装 Full 变体。',
          ],
    }
  }

  const feeds = {
    standard: 'https://gunanovo.github.io/openwrt-tailscale/',
    tiny: 'https://gunanovo.github.io/openwrt-tailscale-tiny/',
    full: 'https://gunanovo.github.io/openwrt-tailscale-full/',
  }

  const footprints = {
    full: isEn.value
      ? '~14 MiB non-reclaimable RAM · ~27–30 MB installed (~11 MB download)'
      : '~14 MiB 不可回收内存 · 安装占用 ~27–30 MB（下载包 ~11 MB）',
    standard: isEn.value
      ? '~41 MiB non-reclaimable RAM · ~7.6 MB installed'
      : '~41 MiB 不可回收内存 · 安装占用 ~7.6 MB',
    standardTmp: isEn.value
      ? '~49 MiB total RAM + /tmp (~7.6 MB binary)'
      : '~49 MiB 运行与 /tmp 合计占用（~7.6 MB 二进制）',
    tiny: isEn.value
      ? '~27 MiB non-reclaimable RAM · ~4.7 MB installed'
      : '~27 MiB 不可回收内存 · 安装占用 ~4.7 MB',
    tinyTmp: isEn.value
      ? '~32 MiB total RAM + /tmp (~4.7 MB binary)'
      : '~32 MiB 运行与 /tmp 合计占用（~4.7 MB 二进制）',
  }

  // Flash >= 35 MB: ample flash for uncompressed Full (~11 MB package + ~27 MB unpacked)
  if (flash >= 35) {
    if (ram >= 50) {
      return {
        variant: 'full',
        badge: 'Full（No UPX）',
        title: isEn.value ? 'Recommended: Full (No UPX)' : '推荐方案：Full（无压缩完整版）',
        tone: 'good',
        feedUrl: feeds.full,
        footprint: footprints.full,
        installMode: isEn.value ? 'Persistent install (OPKG / APK on flash)' : '持久安装（OPKG / APK 装入闪存）',
        reasons: isEn.value
          ? [
              `You have ${flash} MB free flash and ${ram} MB free RAM.`,
              'Full has the lowest non-reclaimable startup RAM (~14 MiB) when installed on flash while keeping all OpenWrt features (SSH, Serve, Peer Relay, Taildrop).',
            ]
          : [
              `当前空闲闪存 ${flash} MB、空闲内存 ${ram} MB，空间非常充裕。`,
              '装在闪存上的 Full 变体启动不可回收内存最低（约 14 MiB），且保留全部 OpenWrt 可用功能（SSH、Serve、Peer Relay、Taildrop 等）。',
            ],
        tips: [],
      }
    }
    if (ram >= 35) {
      return {
        variant: 'full',
        badge: 'Full（No UPX）',
        title: isEn.value ? 'Recommended: Full (No UPX) on flash' : '推荐方案：Full（无压缩完整版 · 装入闪存）',
        tone: 'good',
        feedUrl: feeds.full,
        footprint: footprints.full,
        installMode: isEn.value ? 'Persistent install (OPKG / APK on flash — do NOT use /tmp)' : '持久安装（OPKG / APK 装入闪存，切勿用 /tmp）',
        reasons: isEn.value
          ? [
              `With ${ram} MB free RAM, UPX builds lock ~27–41 MiB in non-reclaimable RAM and risk OOM.`,
              `With ${flash} MB free flash, uncompressed Full maps code pages from flash (only ~14 MiB non-reclaimable RAM) and keeps full features.`,
            ]
          : [
              `空闲内存 ${ram} MB 偏紧，UPX 压缩版会锁死约 27–41 MiB 不可回收内存，容易 OOM。`,
              `你的闪存有 ${flash} MB，正好用空间换内存：未压缩 Full 仅占用约 14 MiB 不可回收内存，且无需阉割任何功能。`,
            ],
        tips: isEn.value
          ? ['For heavy Exit Node / Subnet traffic, consider enabling zram-swap or setting GOMEMLIMIT=24MiB.']
          : ['如果同时承担高吞吐 Exit Node / 子网路由，建议配合 zram-swap 或设置 GOMEMLIMIT=24MiB 限制峰值。'],
      }
    }
    return {
      variant: 'full',
      badge: 'Full + zram-swap',
      title: isEn.value ? 'Recommended: Full (on flash) + zram-swap' : '推荐方案：Full（装入闪存）+ 开启 zram-swap',
      tone: 'warn',
      feedUrl: feeds.full,
      footprint: footprints.full,
      installMode: isEn.value ? 'Persistent install (OPKG / APK on flash)' : '持久安装（OPKG / APK 装入闪存）',
      reasons: isEn.value
        ? [
            `${ram} MB free RAM is very tight even for uncompressed Tailscale (~14 MiB non-reclaimable + runtime heap).`,
            `Since flash is ample (${flash} MB), Full still uses ~13 MiB less non-reclaimable RAM than Tiny+UPX while keeping all features.`,
          ]
        : [
            `空闲内存仅 ${ram} MB 极度紧张，即使未压缩版（约 14 MiB 不可回收 + 运行时堆）也接近极限。`,
            `闪存有 ${flash} MB，仍优先选 Full 装入闪存（比 Tiny+UPX 少约 13 MiB 不可回收内存且功能完整），并务必配合 zram-swap。`,
          ],
      tips: isEn.value
        ? ['Install zram-swap and set GOMEMLIMIT=20MiB GOGC=10 in /etc/init.d/tailscale.']
        : ['请安装并启用 zram-swap，同时在 /etc/init.d/tailscale 中追加 GOMEMLIMIT=20MiB GOGC=10。'],
    }
  }

  // Flash 12–34 MB: fits Standard (~7.6M) or Tiny (~4.7M), too tight for Full (~11M + ~27M unpacked)
  if (flash >= 12) {
    if (wantFull) {
      if (ram >= 65) {
        return {
          variant: 'standard',
          badge: 'Standard（UPX）',
          title: isEn.value ? 'Recommended: Standard (UPX)' : '推荐方案：Standard（标准版 · UPX）',
          tone: 'good',
          feedUrl: feeds.standard,
          footprint: footprints.standard,
          installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
          reasons: isEn.value
            ? [
                `${flash} MB flash is too tight for uncompressed Full (~27–30 MB installed), while Standard (~7.6 MB) fits easily.`,
                `${ram} MB free RAM is sufficient for Standard's ~41 MiB UPX footprint with full OpenWrt features.`,
              ]
            : [
                `${flash} MB 闪存偏紧，放不下未压缩的 Full（安装占用约 27–30 MB），Standard（约 7.6 MB）刚好合适。`,
                `当前 ${ram} MB 空闲内存够用，可以满足 Standard 的约 41 MiB 占用，并保留完整 OpenWrt 功能。`,
              ],
          tips: [],
        }
      }
      if (ram >= 45) {
        return {
          variant: 'standard',
          badge: 'Standard + zram-swap',
          title: isEn.value ? 'Recommended: Standard (UPX) + zram-swap' : '推荐方案：Standard（标准版 · UPX）+ zram-swap',
          tone: 'warn',
          feedUrl: feeds.standard,
          footprint: footprints.standard,
          installMode: isEn.value ? 'Persistent install + zram-swap' : '持久安装（OPKG / APK）+ zram-swap',
          reasons: isEn.value
            ? [
                `Standard requires ~41 MiB non-reclaimable RAM, which sits very close to your ${ram} MB free RAM ceiling.`,
                'Because full features are required, Tiny is excluded; enable zram-swap + GOMEMLIMIT=24MiB for stability.',
              ]
            : [
                `Standard 不可回收内存约 41 MiB，很接近当前 ${ram} MB 空闲内存上限，峰值容易触发 OOM。`,
                '因选择了需要完整功能，不推荐裁切掉 SSH / Serve / Taildrop 的 Tiny；建议务必开启 zram-swap 并设置 GOMEMLIMIT=24MiB。',
              ],
          tips: isEn.value
            ? ['Alternatively, attach a USB drive as overlay/extroot (≥ 35 MB) to unlock uncompressed Full (~14 MiB non-reclaimable RAM).']
            : ['如有 USB 接口，也可以外接 U 盘做 overlay 扩容（≥ 35 MB），即可改用不可回收内存仅约 14 MiB 的 Full 变体。'],
        }
      }
      return {
        variant: null,
        badge: isEn.value ? 'Insufficient RAM for Full Features' : '当前配置无法满足完整功能',
        title: isEn.value ? 'Cannot Reliably Run Full Features with Current RAM' : '无法在当前内存下稳定运行完整功能',
        tone: 'danger',
        feedUrl: null,
        footprint: null,
        installMode: isEn.value
          ? 'Expand flash via USB overlay (≥ 35 MB) for Full, or switch to core routing only'
          : '建议外接 USB 扩容（≥ 35 MB）改用 Full，或将需求切换为仅基础路由',
        reasons: isEn.value
          ? [
              `Only ${ram} MB free RAM cannot hold Standard (~41 MiB non-reclaimable) without OOM, while ${flash} MB flash is too small for uncompressed Full (~27–30 MB installed).`,
              'Tiny (~27 MiB RAM) is not recommended here because it omits SSH, Serve/Funnel, Peer Relay, and Taildrop.',
            ]
          : [
              `当前仅 ${ram} MB 空闲内存，无法承载 Standard（约 41 MiB 不可回收内存）；而 ${flash} MB 闪存又放不下未压缩的 Full（安装占用约 27–30 MB）。`,
              '由于你选择了需要完整功能，系统不会推荐已裁除 SSH、Serve/Funnel、Peer Relay 与 Taildrop 的 Tiny 变体。',
            ],
        tips: isEn.value
          ? [
              'Option A: Mount a USB drive as overlay/extroot (≥ 35 MB) and install Full (~14 MiB non-reclaimable RAM + zram-swap).',
              'Option B: If SSH/Serve/Taildrop are optional, switch the requirement above to "Core routing only" to evaluate Tiny.',
            ]
          : [
              '方案 A：挂载 U 盘做 overlay 扩容（≥ 35 MB），改用不可回收内存仅约 14 MiB 的 Full（配合 zram-swap）。',
              '方案 B：如果不需要 SSH / Serve / Taildrop，可将上方功能需求切换为“仅基础路由能力”以使用 Tiny。',
            ],
      }
    }

    // !wantFull, Flash 12–34 MB
    if (ram >= 65) {
      return {
        variant: 'standard',
        badge: 'Standard（UPX）',
        title: isEn.value ? 'Recommended: Standard (UPX)' : '推荐方案：Standard（标准版 · UPX）',
        tone: 'good',
        feedUrl: feeds.standard,
        footprint: footprints.standard,
        installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
        reasons: isEn.value
          ? [
              `${flash} MB flash fits Standard (~7.6 MB) comfortably, and ${ram} MB free RAM can hold its ~41 MiB runtime footprint.`,
              'If you want extra RAM headroom and only need core routing, Tiny (~4.7 MB / ~27 MiB RAM) is also a great choice.',
            ]
          : [
              `${flash} MB 闪存适合安装 Standard（约 7.6 MB），且 ${ram} MB 空闲内存够用，可以跑起其约 41 MiB 占用。`,
              '如果只用基础路由功能并希望给路由器多留内存余量，也可选更轻的 Tiny（约 4.7 MB / 约 27 MiB 内存）。',
            ],
        tips: [],
      }
    }
    if (ram >= 45) {
      return {
        variant: 'tiny',
        badge: 'Tiny（UPX）',
        title: isEn.value ? 'Recommended: Tiny (Low Memory · UPX)' : '推荐方案：Tiny（极限精简版 · UPX）',
        tone: 'good',
        feedUrl: feeds.tiny,
        footprint: footprints.tiny,
        installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
        reasons: isEn.value
          ? [
              `Tiny cuts non-reclaimable RAM down to ~27 MiB (35% lower than Standard), leaving safe headroom within ${ram} MB free RAM.`,
              `Package size is only ~4.7 MB, fitting easily inside ${flash} MB flash while keeping Subnet Router, Exit Node, and MagicDNS.`,
            ]
          : [
              `Tiny 将不可回收内存降到约 27 MiB（比 Standard 低约 35%），在 ${ram} MB 空闲内存下还有余量。`,
              `包体仅约 4.7 MB，轻松装入 ${flash} MB 闪存，且完整保留子网路由、Exit Node 与 MagicDNS。`,
            ],
        tips: [],
      }
    }
    if (ram >= 30) {
      return {
        variant: 'tiny',
        badge: 'Tiny + zram-swap',
        title: isEn.value ? 'Recommended: Tiny (UPX) + zram-swap' : '推荐方案：Tiny（极限精简版）+ zram-swap',
        tone: 'warn',
        feedUrl: feeds.tiny,
        footprint: footprints.tiny,
        installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
        reasons: isEn.value
          ? [
              `At ${ram} MB free RAM, even Tiny (~27 MiB non-reclaimable) is tight and needs zram-swap + GOMEMLIMIT=24MiB to absorb runtime spikes.`,
              'Core routing (Subnet Router / Exit Node / MagicDNS) stays intact.',
            ]
          : [
              `空闲内存 ${ram} MB 下，Tiny（约 27 MiB 不可回收）也已接近边界，建议配合 zram-swap 与 GOMEMLIMIT=24MiB 防止运行时 OOM。`,
              '核心子网路由、Exit Node 与 MagicDNS 均可正常使用。',
            ],
        tips: isEn.value
          ? ['Enable zram-swap and set GOMEMLIMIT=24MiB GOGC=10 in /etc/init.d/tailscale.']
          : ['建议安装 zram-swap 并在 /etc/init.d/tailscale 中添加 GOMEMLIMIT=24MiB GOGC=10。'],
      }
    }
    return {
      variant: 'tiny',
      badge: 'Tiny + zram-swap',
      title: isEn.value ? 'High OOM Risk: Tiny + zram-swap (or expand storage for Full)' : '高 OOM 风险：尝试 Tiny + zram-swap（或扩容闪存用 Full）',
      tone: 'danger',
      feedUrl: feeds.tiny,
      footprint: footprints.tiny,
      installMode: isEn.value ? 'Persistent install + zram-swap required' : '持久安装 + 必须配合 zram-swap',
      reasons: isEn.value
        ? [
            `Only ${ram} MB free RAM is below the ~27 MiB non-reclaimable baseline of Tiny.`,
            'You must enable zram-swap and disable unused router services/radios, or use USB overlay + Full (~14 MiB non-reclaimable).',
          ]
        : [
            `仅剩 ${ram} MB 空闲内存，已低于 Tiny 约 27 MiB 的不可回收内存底线。`,
            '必须开启 zram-swap 并停用部分非必要服务释放内存；若有 USB 接口，建议扩容后改用 Full（约 14 MiB 不可回收）。',
          ],
      tips: isEn.value
        ? ['Try zram-swap + GOMEMLIMIT=16MiB GOGC=10, or consider running Tailscale on a node with ≥ 256 MB RAM.']
        : ['可尝试 zram-swap + GOMEMLIMIT=16MiB GOGC=10，或考虑在 ≥ 256 MB 内存设备运行 Tailscale。'],
    }
  }

  // Flash 6–11 MB: persistent Tiny (~4.7M) fits; Standard (~7.6M) is risky or doesn't fit persistently
  if (flash >= 6) {
    if (wantFull) {
      if (ram >= 80) {
        return {
          variant: 'standard',
          badge: 'Standard（/tmp 临时模式）',
          title: isEn.value ? 'Recommended: Standard via /tmp Temporary Mode' : '推荐方案：Standard（/tmp 临时安装模式）',
          tone: 'good',
          feedUrl: feeds.standard,
          footprint: footprints.standardTmp,
          installMode: isEn.value ? 'Temporary /tmp install (install.sh --temp-install)' : '临时安装到 /tmp（install.sh --temp-install）',
          reasons: isEn.value
            ? [
                `${flash} MB flash is too tight for persistent Standard (~7.6 MB + metadata) or Full (~27–30 MB installed).`,
                `With ${ram} MB free RAM, Standard fits cleanly in /tmp (~7.6 MB binary + ~41 MiB runtime RAM) while keeping full OpenWrt features.`,
              ]
            : [
                `${flash} MB 闪存难以持久装入 Standard（约 7.6 MB + 元数据）或 Full（安装占用约 27–30 MB）。`,
                `当前空闲内存 ${ram} MB 较宽裕，可通过 /tmp 临时安装模式运行 Standard（约 7.6 MB /tmp + 约 41 MiB 运行内存），保留完整功能。`,
              ],
          tips: isEn.value
            ? ['Temporary mode re-downloads the binary on reboot and requires network access at boot.']
            : ['临时模式重启后需联网自动重新拉取二进制；配置与密钥会保留在闪存。'],
        }
      }
      return {
        variant: null,
        badge: isEn.value ? 'Cannot Satisfy Full Features' : '当前配置无法满足完整功能',
        title: isEn.value ? 'Insufficient Flash & RAM for Full Features' : '闪存与内存均不足以运行完整功能',
        tone: 'danger',
        feedUrl: null,
        footprint: null,
        installMode: isEn.value
          ? 'Expand flash via USB overlay (≥ 35 MB) for Full, or switch to core routing only'
          : '建议外接 USB 扩容（≥ 35 MB）改用 Full，或将需求切换为仅基础路由',
        reasons: isEn.value
          ? [
              `${flash} MB flash is too tight for persistent Standard (~7.6 MB, recommend ≥ 12 MB) and uncompressed Full (~27–30 MB installed).`,
              `Meanwhile, ${ram} MB free RAM cannot safely run Standard in /tmp mode (~49+ MiB total, recommend ≥ 80 MB); Tiny is excluded because full features are required.`,
            ]
          : [
              `${flash} MB 闪存过紧，难以持久装入 Standard（约 7.6 MB，建议 ≥ 12 MB 闪存）或未压缩 Full（安装占用约 27–30 MB）。`,
              `同时 ${ram} MB 空闲内存不足以承载 Standard 的 /tmp 临时模式（合计需 49+ MiB，建议 ≥ 80 MB）；因选择了需要完整功能，系统不会推荐已裁除 SSH / Serve / Taildrop 的 Tiny。`,
            ],
        tips: isEn.value
          ? [
              ram < 35
                ? 'Option A: Mount USB storage (≥ 35 MB) and install Full (~14 MiB non-reclaimable RAM + zram-swap).'
                : 'Option A: Mount USB storage (≥ 35 MB) and install Full (~14 MiB non-reclaimable RAM).',
              'Option B: If SSH/Serve/Taildrop are not required, switch the requirement above to "Core routing only" to install Tiny (~4.7 MB) on flash.',
            ]
          : [
              ram < 35
                ? '方案 A：外接 U 盘扩容（≥ 35 MB）并安装 Full（仅约 14 MiB 不可回收内存，建议配合 zram-swap）。'
                : '方案 A：外接 U 盘扩容（≥ 35 MB）并安装 Full（仅约 14 MiB 不可回收内存）。',
              '方案 B：若不需要 SSH / Serve / Taildrop，可将上方功能需求切换为“仅基础路由能力”，即可直接将 Tiny（约 4.7 MB）装入当前闪存。',
            ],
      }
    }

    // !wantFull, Flash 6–11 MB
    if (ram >= 45) {
      return {
        variant: 'tiny',
        badge: 'Tiny（UPX）',
        title: isEn.value ? 'Recommended: Tiny (Low Memory · UPX)' : '推荐方案：Tiny（极限精简版 · UPX）',
        tone: 'good',
        feedUrl: feeds.tiny,
        footprint: footprints.tiny,
        installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
        reasons: isEn.value
          ? [
              `${flash} MB flash comfortably fits Tiny (~4.7 MB) while leaving room for opkg/apk metadata and state files.`,
              `${ram} MB free RAM handles Tiny's ~27 MiB footprint smoothly.`,
            ]
          : [
              `${flash} MB 闪存可以装下 Tiny（约 4.7 MB），并为包管理器索引与状态文件留出空间。`,
              `${ram} MB 空闲内存可稳定运行 Tiny（约 27 MiB 不可回收）。`,
            ],
        tips: [],
      }
    }
    if (ram >= 30) {
      return {
        variant: 'tiny',
        badge: 'Tiny + zram-swap',
        title: isEn.value ? 'Recommended: Tiny (UPX) + zram-swap' : '推荐方案：Tiny（极限精简版）+ zram-swap',
        tone: 'warn',
        feedUrl: feeds.tiny,
        footprint: footprints.tiny,
        installMode: isEn.value ? 'Persistent install (OPKG / APK)' : '持久安装（OPKG / APK）',
        reasons: isEn.value
          ? [
              `Tiny (~4.7 MB) fits inside ${flash} MB flash, and zram-swap + GOMEMLIMIT=24MiB helps keep ${ram} MB free RAM from OOM.`,
            ]
          : [
              `Tiny（约 4.7 MB）可装入 ${flash} MB 闪存，同时需要 zram-swap + GOMEMLIMIT=24MiB 配合以在 ${ram} MB 空闲内存下避免 OOM。`,
            ],
        tips: isEn.value
          ? ['Enable zram-swap and set GOMEMLIMIT=24MiB GOGC=10 in /etc/init.d/tailscale.']
          : ['请安装 zram-swap 并在 /etc/init.d/tailscale 中追加 GOMEMLIMIT=24MiB GOGC=10。'],
      }
    }
    return {
      variant: 'tiny',
      badge: 'Tiny + zram-swap',
      title: isEn.value ? 'High OOM Risk: Tiny + zram-swap (limited RAM & flash)' : '高 OOM 风险：Tiny + zram-swap（闪存与内存均极紧）',
      tone: 'danger',
      feedUrl: feeds.tiny,
      footprint: footprints.tiny,
      installMode: isEn.value ? 'Persistent install + zram-swap' : '持久安装 + 必须开启 zram-swap',
      reasons: isEn.value
        ? [
            `${flash} MB flash only fits Tiny (~4.7 MB), and ${ram} MB free RAM is below Tiny's ~27 MiB baseline.`,
          ]
        : [
            `${flash} MB 闪存仅够装入 Tiny（约 4.7 MB），且 ${ram} MB 空闲内存已低于约 27 MiB 基线。`,
          ],
      tips: isEn.value
        ? ['Enable zram-swap, stop unused services, and set GOMEMLIMIT=16MiB GOGC=10.']
        : ['务必启用 zram-swap、精简后台服务，并设置 GOMEMLIMIT=16MiB GOGC=10。'],
    }
  }

  // Flash < 6 MB: persistent install won't fit; must use /tmp temporary mode or external USB storage
  if (wantFull) {
    if (ram >= 80) {
      return {
        variant: 'standard',
        badge: 'Standard（/tmp 临时模式）',
        title: isEn.value ? 'Recommended: Standard via /tmp Temporary Mode' : '推荐方案：Standard（/tmp 临时安装模式）',
        tone: 'good',
        feedUrl: feeds.standard,
        footprint: footprints.standardTmp,
        installMode: isEn.value ? 'Temporary /tmp install (install.sh --temp-install)' : '临时安装到 /tmp（install.sh --temp-install）',
        reasons: isEn.value
          ? [
              `${flash} MB flash is too small for persistent installation, so the binary must live in /tmp (tmpfs).`,
              `With ${ram} MB free RAM, there is enough headroom for Standard (~7.6 MB in /tmp + ~41 MiB runtime RAM) while keeping full features.`,
            ]
          : [
              `空闲闪存仅 ${flash} MB 无法持久安装，需通过一键脚本装入 /tmp 内存盘。`,
              `当前空闲内存 ${ram} MB 较宽裕，可容纳 Standard（约 7.6 MB /tmp 占用 + 约 41 MiB 运行内存）并保留全功能。`,
            ],
        tips: isEn.value
          ? ['Temporary mode re-downloads the binary on reboot and requires network access at boot.']
          : ['临时模式重启后需联网自动重新拉取二进制；如有 USB 接口也可外接存储进行二进制安装。'],
      }
    }
    return {
      variant: null,
      badge: isEn.value ? 'Cannot Satisfy Full Features' : '当前配置无法满足完整功能',
      title: isEn.value ? 'Insufficient Flash & RAM for Full Features' : '闪存与内存均不足以运行完整功能',
      tone: 'danger',
      feedUrl: null,
      footprint: null,
      installMode: isEn.value
        ? 'Expand storage via USB overlay (extroot ≥ 35 MB) for Full, or switch to core routing only'
        : '建议通过 USB 扩容（extroot ≥ 35 MB）改用 Full，或将需求切换为仅基础路由',
      reasons: isEn.value
        ? [
            `${flash} MB flash cannot hold any persistent package, and ${ram} MB free RAM is below the ~80 MB headroom needed for Standard in /tmp mode.`,
            'Tiny is excluded because full features (SSH, Serve/Funnel, Peer Relay, Taildrop) are required.',
          ]
        : [
            `空闲闪存仅 ${flash} MB 无法持久安装，而 ${ram} MB 空闲内存也不足以承载 Standard 的 /tmp 临时模式（建议 ≥ 80 MB）。`,
            '因选择了需要完整功能，系统不会推荐已裁除 SSH、Serve/Funnel、Peer Relay 与 Taildrop 的 Tiny 变体。',
          ],
      tips: isEn.value
        ? [
            'Option A: Mount a USB drive as overlay/extroot (≥ 35 MB) and install Full (~14 MiB non-reclaimable RAM).',
            ram >= 50
              ? `Option B: Switch to "Core routing only" above — your ${ram} MB RAM can run Tiny in /tmp mode (~32 MiB total).`
              : 'Option B: Switch to "Core routing only" above with zram-swap or USB storage if optional features are not needed.',
          ]
        : [
            '方案 A：外接 U 盘做 overlay 扩容（≥ 35 MB），改用 Full（仅约 14 MiB 不可回收内存）。',
            ram >= 50
              ? `方案 B：如果不需要全功能，切换为“仅基础路由能力”后，当前 ${ram} MB 内存可通过 /tmp 临时模式运行 Tiny（合计约 32 MiB）。`
              : '方案 B：如果不需要全功能，可切换为“仅基础路由能力”并配合 USB 扩容或 zram-swap。',
          ],
    }
  }

  // !wantFull, Flash < 6 MB
  if (ram >= 50) {
    return {
      variant: 'tiny',
      badge: 'Tiny（/tmp 临时模式）',
      title: isEn.value ? 'Recommended: Tiny via /tmp Temporary Mode' : '推荐方案：Tiny（/tmp 临时安装模式）',
      tone: 'good',
      feedUrl: feeds.tiny,
      footprint: footprints.tinyTmp,
      installMode: isEn.value ? 'Temporary /tmp install' : '临时安装到 /tmp',
      reasons: isEn.value
        ? [
            `${flash} MB flash cannot fit persistent packages, so /tmp (tmpfs) is required.`,
            `Tiny takes only ~4.7 MB in /tmp plus ~27 MiB runtime RAM, fitting cleanly inside ${ram} MB free RAM.`,
          ]
        : [
            `空闲闪存仅 ${flash} MB 无法持久安装，适合使用 /tmp 临时模式。`,
            `Tiny 在 /tmp 中仅占约 4.7 MB，加上约 27 MiB 运行内存，可在 ${ram} MB 空闲内存内稳定运行。`,
          ],
      tips: isEn.value
        ? ['Temporary mode requires network access on reboot to restore /tmp/tailscaled.']
        : ['注意临时模式重启后需联网自动恢复二进制；配置（/etc/config/tailscale 与密钥）会保留在闪存。'],
    }
  }

  return {
    variant: null,
    badge: isEn.value ? 'Storage / RAM Insufficient' : '空间与内存均不足',
    title: isEn.value ? 'Insufficient Flash & RAM for Reliable Direct Install' : '闪存与空闲内存均不足，不建议直接安装',
    tone: 'danger',
    feedUrl: null,
    footprint: null,
    installMode: isEn.value ? 'Expand storage via USB overlay (extroot) or enable zram-swap' : '建议通过 USB 扩容（extroot）或更换更大内存节点',
    reasons: isEn.value
      ? [
          `${flash} MB flash cannot hold a persistent package (Tiny needs ~4.7 MB + metadata), and ${ram} MB free RAM is too low for /tmp mode (~32+ MB total).`,
        ]
      : [
          `${flash} MB 闪存无法持久安装（Tiny 至少需约 5–6 MB），而 ${ram} MB 空闲内存也无法承载 /tmp 模式（文件 + 运行合计需 32+ MiB）。`,
        ],
    tips: isEn.value
      ? ['If your router has a USB port, mount a USB drive as overlay/extroot and install Full (~14 MiB non-reclaimable RAM) or Tiny.']
      : ['若设备带 USB 接口，可挂载 U 盘作为 overlay 或二进制安装目录（推荐改用 Full 降内存）；否则建议更换内存更大的节点运行 Tailscale。'],
  }
})

const apkGuideLink = computed(() => withBase(isEn.value ? '/en/guide/apk-setup' : '/zh/guide/apk-setup'))
const opkgGuideLink = computed(() => withBase(isEn.value ? '/en/guide/opkg-setup' : '/zh/guide/opkg-setup'))
const oomGuideLink = computed(() => withBase(isEn.value ? '/en/guide/oom' : '/zh/guide/oom'))
</script>

<template>
<div class="recommender-card">
  <form class="recommender-form" @submit.prevent :aria-label="isEn ? 'Variant recommendation calculator' : '版本推荐计算器'">
    <div class="form-grid">
      <div class="field">
        <label for="rec-ram">
          {{ isEn ? 'Free RAM' : '设备当前空闲内存' }}
          <span aria-hidden="true" class="req-mark">*</span>
        </label>
        <span id="rec-ram-hint" class="hint">
          {{ isEn ? 'Check with free -m (available/free column)' : '可通过 SSH 执行 free -m 查看 available / free 列' }}
        </span>
        <div class="input-block">
          <div class="input-wrap">
            <input
              id="rec-ram"
              v-model="ramInput"
              type="text"
              inputmode="decimal"
              required
              aria-describedby="rec-ram-hint"
              :aria-invalid="ramInvalid ? 'true' : 'false'"
              :class="['num-input', { 'is-invalid': ramInvalid }]"
              @blur="ramTouched = true"
            />
            <span class="input-unit" aria-hidden="true">MB</span>
          </div>
          <div v-if="ramInvalid" class="error-msg">
            <span role="img" aria-label="Error">❌</span>
            {{ isEn ? 'Please enter a valid number between 0 and 65536 MB.' : '请输入 0 到 65536 之间的有效内存数值（MB）。' }}
          </div>
        </div>
        <div class="preset-row" role="group" :aria-label="isEn ? 'Common free RAM presets' : '常见空闲内存预设'">
          <button
            v-for="p in ramPresets"
            :key="p"
            type="button"
            :class="['preset-btn', { 'is-active': ramValue === p }]"
            :aria-pressed="ramValue === p ? 'true' : 'false'"
            @click="ramInput = String(p); ramTouched = true"
          >
            {{ p }} MB
          </button>
        </div>
      </div>

      <div class="field">
        <label for="rec-flash">
          {{ isEn ? 'Free Flash / Overlay Space' : '可用闪存 / Overlay 空间' }}
          <span aria-hidden="true" class="req-mark">*</span>
        </label>
        <span id="rec-flash-hint" class="hint">
          {{ isEn ? 'Check with df -h /overlay (or USB mountpoint)' : '可通过 df -h /overlay 查看（外接 U 盘填挂载点余量）' }}
        </span>
        <div class="input-block">
          <div class="input-wrap">
            <input
              id="rec-flash"
              v-model="flashInput"
              type="text"
              inputmode="decimal"
              required
              aria-describedby="rec-flash-hint"
              :aria-invalid="flashInvalid ? 'true' : 'false'"
              :class="['num-input', { 'is-invalid': flashInvalid }]"
              @blur="flashTouched = true"
            />
            <span class="input-unit" aria-hidden="true">MB</span>
          </div>
          <div v-if="flashInvalid" class="error-msg">
            <span role="img" aria-label="Error">❌</span>
            {{ isEn ? 'Please enter a valid number between 0 and 65536 MB.' : '请输入 0 到 65536 之间的有效空间数值（MB）。' }}
          </div>
        </div>
        <div class="preset-row" role="group" :aria-label="isEn ? 'Common free flash presets' : '常见可用闪存预设'">
          <button
            v-for="p in flashPresets"
            :key="p"
            type="button"
            :class="['preset-btn', { 'is-active': flashValue === p }]"
            :aria-pressed="flashValue === p ? 'true' : 'false'"
            @click="flashInput = String(p); flashTouched = true"
          >
            {{ p }} MB
          </button>
        </div>
      </div>
    </div>

    <fieldset class="need-fieldset">
      <legend>{{ isEn ? 'Required Tailscale Features' : '功能需求' }}</legend>
      <div class="radio-row">
        <div class="radio-item">
          <input id="need-basic" v-model="needMode" type="radio" name="needMode" value="basic" />
          <label for="need-basic">
            <span>{{ isEn ? 'Core routing only (Basic, Subnet Router, Exit Node, MagicDNS)' : '仅基础路由能力（基础连通、子网路由、Exit Node、MagicDNS）' }}</span>
            <span class="need-tag">{{ isEn ? 'Tiny / Standard / Full' : '可选 Tiny / Standard / Full' }}</span>
          </label>
        </div>
        <div class="radio-item">
          <input id="need-full" v-model="needMode" type="radio" name="needMode" value="full" />
          <label for="need-full">
            <span>{{ isEn ? 'Full OpenWrt features (adds SSH, Serve/Funnel, Peer Relay, Taildrop)' : '需要完整功能（含 Tailscale SSH、Serve/Funnel、Peer Relay、Taildrop）' }}</span>
            <span class="need-tag">{{ isEn ? 'Standard / Full only' : '仅限 Standard / Full' }}</span>
          </label>
        </div>
      </div>
    </fieldset>
  </form>

  <div role="status" aria-live="polite" class="result-region">
    <div v-if="recommendation" :class="['result-box', `tone-${recommendation.tone}`]">
      <div class="result-header">
        <span class="result-badge">{{ recommendation.badge }}</span>
        <strong class="result-title">{{ recommendation.title }}</strong>
      </div>

      <ul class="result-reasons">
        <li v-for="(r, i) in recommendation.reasons" :key="i">{{ r }}</li>
        <li v-for="(t, i) in recommendation.tips" :key="`t-${i}`" class="tip-line">{{ t }}</li>
      </ul>

      <div class="result-meta">
        <div v-if="recommendation.footprint">
          <span class="meta-label">{{ isEn ? 'Footprint:' : '资源占用：' }}</span>
          <code>{{ recommendation.footprint }}</code>
        </div>
        <div>
          <span class="meta-label">{{ isEn ? 'Install mode:' : '安装方式：' }}</span>
          <code>{{ recommendation.installMode }}</code>
        </div>
        <div v-if="recommendation.feedUrl">
          <span class="meta-label">{{ isEn ? 'Feed URL:' : '软件源地址：' }}</span>
          <code>{{ recommendation.feedUrl }}</code>
        </div>
      </div>

      <div class="result-links">
        <a :href="apkGuideLink">{{ isEn ? 'APK Setup (25.12+) →' : 'APK 安装指南 (25.12+) →' }}</a>
        <a :href="opkgGuideLink">{{ isEn ? 'OPKG Setup (24.10-) →' : 'OPKG 安装指南 (24.10-) →' }}</a>
        <a :href="oomGuideLink">{{ isEn ? 'Memory Optimization →' : '内存优化指南 →' }}</a>
      </div>
    </div>
    <div v-else class="result-placeholder">
      {{ isEn ? 'Enter valid Free RAM and Free Flash values above to see a recommendation.' : '请在上方输入有效的空闲内存与闪存数值，系统将自动计算推荐方案。' }}
    </div>
  </div>
</div>
</template>

<style scoped>
.recommender-card {
  container: recommender / inline-size;
  border: 1px solid var(--vp-c-divider);
  border-radius: 12px;
  padding: 1.25rem;
  background: var(--vp-c-bg-soft);
  margin: 1.25rem 0 1.75rem;
}
.form-grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1.25rem;
  margin-bottom: 1.25rem;
}
.field {
  display: flex;
  flex-direction: column;
  align-items: stretch;
  gap: 0.4rem;
}
@container recommender (inline-size >= 540px) {
  .form-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
    column-gap: 1.25rem;
    row-gap: 0.45rem;
  }
  .field {
    grid-row: span 4;
    display: grid;
    grid-template-rows: auto auto auto auto;
    grid-template-rows: subgrid;
    align-items: start;
  }
}
.field label {
  font-weight: 600;
  font-size: 0.95rem;
  color: var(--vp-c-text-1);
}
.req-mark {
  color: var(--vp-c-danger-1);
}
.hint {
  font-size: 0.82rem;
  color: var(--vp-c-text-2);
  line-height: 1.45;
}
.input-block {
  display: flex;
  flex-direction: column;
  gap: 0.3rem;
}
.input-wrap {
  position: relative;
  display: flex;
  align-items: center;
}
.num-input {
  width: 100%;
  font: inherit;
  font-size: max(1rem, 1em);
  min-height: 46px;
  padding: 0.5rem 2.75rem 0.5rem 0.75rem;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  background: var(--vp-c-bg);
  color: var(--vp-c-text-1);
  box-sizing: border-box;
}
.input-unit {
  position: absolute;
  inset-inline-end: 0.75rem;
  font-size: 0.82rem;
  font-weight: 600;
  color: var(--vp-c-text-3);
  pointer-events: none;
}
.num-input:focus-visible,
.preset-btn:focus-visible,
.radio-item input:focus-visible {
  outline: 3px solid var(--vp-c-brand-1);
  outline-offset: 2px;
}
.num-input.is-invalid,
.num-input:user-invalid {
  border-color: var(--vp-c-danger-1);
  background: var(--vp-c-danger-soft);
}
.error-msg {
  font-size: 0.85rem;
  color: var(--vp-c-danger-1);
}
.preset-row {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-top: 2px;
}
.preset-btn {
  padding: 4px 10px;
  min-height: 30px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 6px;
  background: var(--vp-c-bg);
  color: var(--vp-c-text-2);
  font-size: 0.8rem;
  cursor: pointer;
  transition: border-color 0.15s, color 0.15s, background-color 0.15s;
}
.preset-btn:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
}
.preset-btn.is-active {
  border-color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
  color: var(--vp-c-brand-1);
  font-weight: 600;
}
.need-fieldset {
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  padding: 0.75rem 1rem;
  margin: 0 0 1.25rem;
  background: var(--vp-c-bg);
}
.need-fieldset legend {
  font-weight: 600;
  font-size: 0.9rem;
  padding: 0 6px;
}
.radio-row {
  display: flex;
  flex-direction: column;
  gap: 0.6rem;
}
.radio-item {
  display: flex;
  align-items: flex-start;
  gap: 0.5rem;
}
.radio-item input {
  margin-top: 4px;
  accent-color: var(--vp-c-brand-1);
  width: 18px;
  height: 18px;
  flex-shrink: 0;
}
.radio-item label {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.45rem;
  font-size: 0.92rem;
  line-height: 1.45;
  cursor: pointer;
}
.need-tag {
  display: inline-block;
  padding: 1px 7px;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 500;
  background: var(--vp-c-bg-soft);
  border: 1px solid var(--vp-c-divider);
  color: var(--vp-c-text-2);
}
.result-box {
  border-radius: 10px;
  padding: 1rem 1.1rem;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg);
}
.result-box.tone-good {
  border-left: 4px solid var(--vp-c-tip-1);
}
.result-box.tone-warn {
  border-left: 4px solid var(--vp-c-warning-1);
}
.result-box.tone-danger {
  border-left: 4px solid var(--vp-c-danger-1);
}
.result-header {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 0.6rem;
  margin-bottom: 0.6rem;
}
.result-badge {
  display: inline-block;
  padding: 2px 10px;
  border-radius: 999px;
  font-size: 0.8rem;
  font-weight: 700;
  background: var(--vp-c-brand-soft);
  color: var(--vp-c-brand-1);
}
.tone-good .result-badge {
  background: var(--vp-c-tip-soft);
  color: var(--vp-c-tip-1);
}
.tone-warn .result-badge {
  background: var(--vp-c-warning-soft);
  color: var(--vp-c-warning-1);
}
.tone-danger .result-badge {
  background: var(--vp-c-danger-soft);
  color: var(--vp-c-danger-1);
}
.result-title {
  font-size: 1.02rem;
  color: var(--vp-c-text-1);
}
.result-reasons {
  margin: 0.4rem 0 0.75rem;
  padding-left: 1.2rem;
  font-size: 0.92rem;
  color: var(--vp-c-text-1);
}
.result-reasons li {
  margin: 0.25rem 0;
}
.tip-line {
  color: var(--vp-c-text-2);
}
.result-meta {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  font-size: 0.86rem;
  padding: 0.6rem 0.75rem;
  border-radius: 6px;
  background: var(--vp-c-bg-soft);
  margin-bottom: 0.75rem;
  word-break: break-all;
}
.meta-label {
  font-weight: 600;
  color: var(--vp-c-text-2);
  margin-right: 6px;
}
.result-links {
  display: flex;
  flex-wrap: wrap;
  gap: 1rem;
  font-size: 0.88rem;
  font-weight: 500;
}
.result-placeholder {
  padding: 1rem;
  text-align: center;
  font-size: 0.9rem;
  color: var(--vp-c-text-2);
  border: 1px dashed var(--vp-c-divider);
  border-radius: 8px;
}
</style>
