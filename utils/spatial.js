// 桌面空间坐标模型、线稿边缘提取与 AR 轨迹几何计算（纯函数，不依赖 DOM 或框架）

export const ZONES = [
  { id: 'nw', row: 0, col: 0, label: '左上', code: 'NW' },
  { id: 'n',  row: 0, col: 1, label: '中上', code: 'N'  },
  { id: 'ne', row: 0, col: 2, label: '右上', code: 'NE' },
  { id: 'w',  row: 1, col: 0, label: '左中', code: 'W'  },
  { id: 'c',  row: 1, col: 1, label: '中央', code: 'C'  },
  { id: 'e',  row: 1, col: 2, label: '右中', code: 'E'  },
  { id: 'sw', row: 2, col: 0, label: '左下', code: 'SW' },
  { id: 's',  row: 2, col: 1, label: '中下', code: 'S'  },
  { id: 'se', row: 2, col: 2, label: '右下', code: 'SE' }
]

const ZONE_MAP = {}
for (let i = 0; i < ZONES.length; i++) {
  ZONE_MAP[ZONES[i].id] = ZONES[i]
}

const ZONE_ALIASES = {
  nw: 'nw',
  'top-left': 'nw',
  topleft: 'nw',
  'upper-left': 'nw',
  '左上': 'nw',
  '左上角': 'nw',
  '左上方': 'nw',
  '左里侧': 'nw',

  n: 'n',
  top: 'n',
  'top-center': 'n',
  topcenter: 'n',
  'upper-center': 'n',
  rear: 'n',
  back: 'n',
  '中上': 'n',
  '上方': 'n',
  '正上方': 'n',
  '里侧': 'n',
  '后侧': 'n',

  ne: 'ne',
  'top-right': 'ne',
  topright: 'ne',
  'upper-right': 'ne',
  '右上': 'ne',
  '右上角': 'ne',
  '右上方': 'ne',
  '右里侧': 'ne',

  w: 'w',
  left: 'w',
  'mid-left': 'w',
  'middle-left': 'w',
  'center-left': 'w',
  '左中': 'w',
  '左侧': 'w',
  '左边': 'w',
  '正左': 'w',

  c: 'c',
  center: 'c',
  centre: 'c',
  middle: 'c',
  mid: 'c',
  '中央': 'c',
  '中间': 'c',
  '正中': 'c',
  '桌面中央': 'c',

  e: 'e',
  right: 'e',
  'mid-right': 'e',
  'middle-right': 'e',
  'center-right': 'e',
  '右中': 'e',
  '右侧': 'e',
  '右边': 'e',
  '正右': 'e',

  sw: 'sw',
  'bottom-left': 'sw',
  bottomleft: 'sw',
  'lower-left': 'sw',
  '左下': 'sw',
  '左下角': 'sw',
  '左下方': 'sw',
  '左桌沿': 'sw',

  s: 's',
  bottom: 's',
  'bottom-center': 's',
  bottomcenter: 's',
  'lower-center': 's',
  front: 's',
  '中下': 's',
  '下方': 's',
  '正下方': 's',
  '桌沿': 's',
  '前侧': 's',

  se: 'se',
  'bottom-right': 'se',
  bottomright: 'se',
  'lower-right': 'se',
  '右下': 'se',
  '右下角': 'se',
  '右下方': 'se',
  '右桌沿': 'se'
}

const DIRECTION_ARROWS = {
  '-1,0': '↑',
  '-1,1': '↗',
  '0,1': '→',
  '1,1': '↘',
  '1,0': '↓',
  '1,-1': '↙',
  '0,-1': '←',
  '-1,-1': '↖'
}

// 透视桌面九宫格投影框（归一化 0..1），当模型只给方位词时自动映射到桌面对应区域
const PERSPECTIVE_ZONE_BOXES = {
  nw: { x1: 0.17, y1: 0.22, x2: 0.35, y2: 0.40 },
  n:  { x1: 0.41, y1: 0.22, x2: 0.59, y2: 0.40 },
  ne: { x1: 0.65, y1: 0.22, x2: 0.83, y2: 0.40 },
  w:  { x1: 0.13, y1: 0.44, x2: 0.33, y2: 0.64 },
  c:  { x1: 0.39, y1: 0.44, x2: 0.61, y2: 0.64 },
  e:  { x1: 0.67, y1: 0.44, x2: 0.87, y2: 0.64 },
  sw: { x1: 0.09, y1: 0.68, x2: 0.31, y2: 0.89 },
  s:  { x1: 0.38, y1: 0.68, x2: 0.62, y2: 0.89 },
  se: { x1: 0.69, y1: 0.68, x2: 0.91, y2: 0.89 }
}

export function normalizeZone(raw) {
  if (typeof raw !== 'string') return ''
  const key = raw.trim().toLowerCase().replace(/[\s_]+/g, '-')
  if (!key) return ''
  if (ZONE_ALIASES[key]) return ZONE_ALIASES[key]
  const compact = key.replace(/-/g, '')
  return ZONE_ALIASES[compact] || ''
}

export function zoneById(id) {
  const normalized = normalizeZone(id)
  return normalized ? ZONE_MAP[normalized] : null
}

function clamp01(v) {
  if (v < 0) return 0
  if (v > 1) return 1
  return v
}

// 归一化物体框：支持 [x1, y1, x2, y2]（0..1000 或 0..1）或 { x1, y1, x2, y2 }
export function normalizeBox(raw) {
  if (!raw) return null
  let coords = null
  if (Array.isArray(raw) && raw.length >= 4) {
    coords = [Number(raw[0]), Number(raw[1]), Number(raw[2]), Number(raw[3])]
  } else if (typeof raw === 'object') {
    if (
      raw.x1 !== undefined &&
      raw.y1 !== undefined &&
      raw.x2 !== undefined &&
      raw.y2 !== undefined
    ) {
      coords = [Number(raw.x1), Number(raw.y1), Number(raw.x2), Number(raw.y2)]
    } else if (
      raw.x !== undefined &&
      raw.y !== undefined &&
      raw.w !== undefined &&
      raw.h !== undefined
    ) {
      coords = [
        Number(raw.x),
        Number(raw.y),
        Number(raw.x) + Number(raw.w),
        Number(raw.y) + Number(raw.h)
      ]
    }
  }
  if (!coords) return null
  for (let i = 0; i < 4; i++) {
    if (!Number.isFinite(coords[i])) return null
  }

  const maxVal = Math.max(coords[0], coords[1], coords[2], coords[3])
  const scale = maxVal > 1.5 ? 1000 : 1
  const x1 = clamp01(coords[0] / scale)
  const y1 = clamp01(coords[1] / scale)
  const x2 = clamp01(coords[2] / scale)
  const y2 = clamp01(coords[3] / scale)

  if (x2 - x1 < 0.02 || y2 - y1 < 0.02) return null
  return {
    x1: Math.round(x1 * 1000) / 1000,
    y1: Math.round(y1 * 1000) / 1000,
    x2: Math.round(x2 * 1000) / 1000,
    y2: Math.round(y2 * 1000) / 1000
  }
}

export function zoneToBox(zoneId) {
  const norm = normalizeZone(zoneId)
  if (!norm || !PERSPECTIVE_ZONE_BOXES[norm]) return null
  const b = PERSPECTIVE_ZONE_BOXES[norm]
  return { x1: b.x1, y1: b.y1, x2: b.x2, y2: b.y2 }
}

export function boxCenter(box) {
  if (!box) return null
  return {
    x: (box.x1 + box.x2) / 2,
    y: (box.y1 + box.y2) / 2
  }
}

export function nearestZoneForPoint(pt) {
  if (!pt) return null
  let best = ZONES[4]
  let bestDist = Infinity
  for (let i = 0; i < ZONES.length; i++) {
    const z = ZONES[i]
    const zb = PERSPECTIVE_ZONE_BOXES[z.id]
    const cx = (zb.x1 + zb.x2) / 2
    const cy = (zb.y1 + zb.y2) / 2
    const d = (pt.x - cx) * (pt.x - cx) + (pt.y - cy) * (pt.y - cy)
    if (d < bestDist) {
      bestDist = d
      best = z
    }
  }
  return best
}

function signStep(delta) {
  if (delta > 0) return 1
  if (delta < 0) return -1
  return 0
}

export function arrowBetween(fromZone, toZone) {
  if (!fromZone || !toZone) return ''
  const sr = signStep(toZone.row - fromZone.row)
  const sc = signStep(toZone.col - fromZone.col)
  if (sr === 0 && sc === 0) return '◉'
  return DIRECTION_ARROWS[sr + ',' + sc] || '→'
}

// 为当前步骤解析实拍 AR 叠加层几何（物体框、目标落点框、弧形贝塞尔轨迹与方向标签）
export function resolveStepOverlay(step) {
  const actualSourceBox = step && normalizeBox(step.box)
  const actualTargetBox = step && normalizeBox(step.targetBox)
  const sourceBox = actualSourceBox || (step && zoneToBox(step.from)) || null
  const targetBox = actualTargetBox || (step && zoneToBox(step.to)) || null
  // 输入端点的来源；align 模式下 targetBox 会被隐藏，仍保留来源供页面说明。
  const sourceOrigin = actualSourceBox ? 'box' : sourceBox ? 'zone' : 'none'
  const targetOrigin = actualTargetBox ? 'box' : targetBox ? 'zone' : 'none'

  const fromZone = (step && zoneById(step.from)) || nearestZoneForPoint(boxCenter(sourceBox))
  const toZone = (step && zoneById(step.to)) || nearestZoneForPoint(boxCenter(targetBox))

  if (!sourceBox && !targetBox) {
    return {
      mode: 'overview',
      sourceOrigin: sourceOrigin,
      targetOrigin: targetOrigin,
      badge: '空间视图',
      vectorText: '全桌面扫描参考',
      sourceBox: null,
      targetBox: null,
      startPt: null,
      ctrlPt: null,
      endPt: null,
      arrow: ''
    }
  }

  const startPt = boxCenter(sourceBox || targetBox)
  const endPt = boxCenter(targetBox || sourceBox)
  const dx = endPt.x - startPt.x
  const dy = endPt.y - startPt.y
  const dist = Math.sqrt(dx * dx + dy * dy)

  if (!sourceBox || !targetBox || dist < 0.06) {
    const focusBox = sourceBox || targetBox
    const focusZone = fromZone || toZone
    return {
      mode: 'align',
      sourceOrigin: sourceOrigin,
      targetOrigin: targetOrigin,
      badge: '原位归拢',
      vectorText: (focusZone ? focusZone.label : '当前区域') + ' · 就地整理',
      sourceBox: focusBox,
      targetBox: null,
      startPt: boxCenter(focusBox),
      ctrlPt: null,
      endPt: null,
      arrow: '◉'
    }
  }

  // 计算向上拱起的自然搬运弧线控制点（模拟人手拿起物品越过桌面杂物的轨迹）
  const midX = (startPt.x + endPt.x) / 2
  const midY = (startPt.y + endPt.y) / 2
  const lift = Math.min(0.18, Math.max(0.06, dist * 0.28))
  const ctrlPt = {
    x: clamp01(midX - dy * 0.16),
    y: clamp01(midY - lift)
  }

  // 同一区域也可能发生实际位移，此时方向由中心点决定，而非原地符号。
  let arrow = arrowBetween(fromZone, toZone)
  if (!arrow || arrow === '◉') {
    const direction = Math.round(Math.atan2(dy, dx) / (Math.PI / 4))
    const arrows = ['→', '↘', '↓', '↙', '←', '↖', '↑', '↗']
    arrow = arrows[(direction + 8) % 8]
  }
  const fromLabel = fromZone ? fromZone.label : '起点'
  const toLabel = toZone ? toZone.label : '目标位'

  return {
    mode: 'move',
    sourceOrigin: sourceOrigin,
    targetOrigin: targetOrigin,
    badge: '轨迹指引',
    vectorText: fromLabel + ' ' + arrow + ' ' + toLabel,
    sourceBox: sourceBox,
    targetBox: targetBox,
    startPt: startPt,
    ctrlPt: ctrlPt,
    endPt: endPt,
    arrow: arrow
  }
}

// 保留 3×3 雷达状态函数（向后兼容及纯逻辑测试）
export function buildRadarState(step) {
  const fromZone = step ? zoneById(step.from) : null
  const toZone = step ? zoneById(step.to) : null

  let mode = 'overview'
  let activeFrom = null
  let activeTo = null
  let focusZone = null

  if (fromZone && toZone) {
    if (fromZone.id === toZone.id) {
      mode = 'focus'
      focusZone = fromZone
    } else {
      mode = 'move'
      activeFrom = fromZone
      activeTo = toZone
    }
  } else if (fromZone || toZone) {
    mode = 'focus'
    focusZone = fromZone || toZone
  }

  const arrow = mode === 'move' ? arrowBetween(activeFrom, activeTo) : ''
  let midRow = -1
  let midCol = -1
  if (mode === 'move') {
    const dr = activeTo.row - activeFrom.row
    const dc = activeTo.col - activeFrom.col
    if ((dr === 0 || Math.abs(dr) === 2) && (dc === 0 || Math.abs(dc) === 2)) {
      midRow = activeFrom.row + dr / 2
      midCol = activeFrom.col + dc / 2
    }
  }

  const cells = []
  for (let i = 0; i < ZONES.length; i++) {
    const z = ZONES[i]
    let role = 'idle'
    let roleClass = ''
    let tag = ''
    let glyph = ''

    if (mode === 'move' && z.id === activeFrom.id) {
      role = 'from'
      roleClass = 'radar-cell-from'
      tag = '起'
      glyph = arrow
    } else if (mode === 'move' && z.id === activeTo.id) {
      role = 'to'
      roleClass = 'radar-cell-to'
      tag = '落'
      glyph = '◈'
    } else if (mode === 'move' && z.row === midRow && z.col === midCol) {
      role = 'path'
      roleClass = 'radar-cell-path'
      tag = ''
      glyph = arrow
    } else if (mode === 'focus' && z.id === focusZone.id) {
      role = 'focus'
      roleClass = 'radar-cell-focus'
      tag = '聚'
      glyph = '◉'
    }

    cells.push({
      id: z.id,
      label: z.label,
      code: z.code,
      role: role,
      roleClass: roleClass,
      tag: tag,
      glyph: glyph,
      isActive: role !== 'idle'
    })
  }

  let badge = '空间视图'
  let vectorText = '全桌面参考'
  if (mode === 'move') {
    badge = '动线指引'
    vectorText = activeFrom.label + ' ' + arrow + ' ' + activeTo.label
  } else if (mode === 'focus') {
    badge = '局部整理'
    vectorText = focusZone.label + ' · 原地归拢'
  }

  return {
    mode: mode,
    badge: badge,
    vectorText: vectorText,
    fromId: activeFrom ? activeFrom.id : '',
    toId: activeTo ? activeTo.id : '',
    focusId: focusZone ? focusZone.id : '',
    arrow: arrow,
    cells: cells
  }
}

// Sobel 边缘检测：将实拍 RGBA 图像转为 Rokid 单色绿高对比线稿像素缓冲
export function computeSobelEdgeGreen(rgba, width, height) {
  const total = width * height
  const gray = new Uint8Array(total)
  for (let i = 0, p = 0; i < total; i++, p += 4) {
    gray[i] = (rgba[p] * 77 + rgba[p + 1] * 150 + rgba[p + 2] * 29) >> 8
  }

  const out = new Uint8ClampedArray(total * 4)
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const idx = y * width + x
      const p = idx * 4
      if (x === 0 || y === 0 || x === width - 1 || y === height - 1) {
        out[p] = 0
        out[p + 1] = 0
        out[p + 2] = 0
        out[p + 3] = 255
        continue
      }

      const tl = gray[idx - width - 1]
      const tc = gray[idx - width]
      const tr = gray[idx - width + 1]
      const ml = gray[idx - 1]
      const mr = gray[idx + 1]
      const bl = gray[idx + width - 1]
      const bc = gray[idx + width]
      const br = gray[idx + width + 1]

      const gx = -tl - 2 * ml - bl + tr + 2 * mr + br
      const gy = -tl - 2 * tc - tr + bl + 2 * bc + br
      const mag = (Math.abs(gx) + Math.abs(gy)) >> 2

      // 低阈值去噪，保留清晰物体轮廓线稿 + 极暗底层纹理
      const luma = gray[idx] >> 4
      let green = luma
      if (mag > 22) {
        const boosted = Math.min(230, mag * 2 + 24)
        if (boosted > green) green = boosted
      }

      out[p] = Math.round(green * 0.22)
      out[p + 1] = green
      out[p + 2] = Math.round(green * 0.34)
      out[p + 3] = 255
    }
  }
  return out
}
