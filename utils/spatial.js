// 桌面 3×3 九宫格空间模型与 HUD 动线计算（纯函数，不依赖 DOM 或框架）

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

// 为当前步骤生成 3×3 战术雷达面板所需的全部数据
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
